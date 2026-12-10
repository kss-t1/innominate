-- Bounded guild news. Read-only feed for guild members + separate
-- administrative publishing tab. No background timer, roster scan or
-- automatic bulk sync.
local _, ns = ...
local S, UI = ns.Skin, ns.UI
local TAG, KEEP, LIMIT = "F", 60*86400, 30
local categories = {"Ogolne", "Wazne", "Rajdy", "Eventy", "Addon"}

local revision = 0
local snapshot, reply
local MAX_DELETED, DELETE_BATCH, REPLY_DELETES = 1024, 8, 32
local replyCursor = 0
local tombTable, tombCount, tombCleanAt = nil, 0, 0
local lastAsk, lastAnswer, lastPost = -1000, -1000, -1000
local syncGuild, autoAsked, lastHeardAsk
local stats = {requests=0, heard=0, received=0, queued=0, duplicate=0, noRoster=0, denied=0, invalid=0, alias=0, failed=0}

local function syncContext()
    local key = ns.guildKey()
    if key ~= syncGuild then
        syncGuild, autoAsked, lastHeardAsk = key, false, -1000
        lastAsk, lastAnswer, lastPost, reply = -1000, -1000, -1000, nil
    end
    return key
end

local function db()
    local key = ns.guildKey()
    if not ns.db or not key then return end
    ns.db.guildNews = ns.db.guildNews or {}
    ns.db.guildNews[key] = ns.db.guildNews[key] or {}
    return ns.db.guildNews[key]
end

-- Deletion markers live separately from the original saved posts, so upgrading
-- does not alter the existing news schema or lose saved news.
local function deletedDB()
    local key = ns.guildKey()
    if not ns.db or not key then return end
    ns.db.guildNewsDeleted = ns.db.guildNewsDeleted or {}
    ns.db.guildNewsDeleted[key] = ns.db.guildNewsDeleted[key] or {}
    return ns.db.guildNewsDeleted[key]
end

local function officer(name)
    local m = name and ns.Store.member(name)
    if not m then return false end
    local r = tostring(m.rankName or ""):lower()
    return ns.Store.can(name, "manage") or r == "rada" or r == "opiekun"
end

-- A sender is already canonicalized by Comms, but a post's author is the
-- spelling on the publishing client's roster. Resolve both to the same
-- current member without changing the persistent wire ID (deletion key).
local function sameAuthor(a,b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    if a == b then return true end
    local ma, mb = ns.Store.member(a), ns.Store.member(b)
    return ma ~= nil and mb ~= nil and (ma == mb or (ma.guid and ma.guid == mb.guid))
end

local function plain(s, limit)
    return type(s) == "string" and #s <= limit and not s:find("|", 1, true)
        and not s:find("[%z\1-\8\11\12\14-\31]")
end

local function postTime(id)
    if type(id) ~= "string" or #id > 180 then return end
    local author, t = id:match("^([^:|%c]+):(%d+)$")
    t = tonumber(t)
    if not author or not t or t < ns.now() - KEEP or t > ns.now() + 60 then return end
    return t
end

local function prune(d)
    local ids, changed = {}, false
    for id, p in pairs(d) do
        if type(p) ~= "table" or type(p.at) ~= "number" or p.at < ns.now() - KEEP then
            d[id] = nil; changed = true
        else
            ids[#ids + 1] = id
        end
    end
    if #ids > LIMIT then
        table.sort(ids, function(a, b)
            if d[a].at == d[b].at then return a < b end
            return d[a].at > d[b].at
        end)
        for i = LIMIT + 1, #ids do d[ids[i]] = nil; changed = true end
    end
    if changed then revision = revision + 1 end
end

local function pruneDeleted(tombs)
    local ids = {}
    for id in pairs(tombs) do
        local t = postTime(id)
        if not t then tombs[id] = nil
        else ids[#ids + 1] = id end
    end
    if #ids > MAX_DELETED then
        table.sort(ids, function(a,b)
            if tombs[a] == tombs[b] then return a < b end
            return tombs[a] > tombs[b]
        end)
        for i = MAX_DELETED + 1, #ids do tombs[ids[i]] = nil end
    end
    tombTable, tombCount, tombCleanAt = tombs, math.min(#ids, MAX_DELETED), ns.now()
end

local function markDeleted(d, tombs, id)
    local t = postTime(id)
    if not t then return false end
    if tombTable ~= tombs then pruneDeleted(tombs) end
    if not tombs[id] then tombCount = tombCount + 1 end
    tombs[id] = t
    if d[id] then d[id] = nil; revision = revision + 1 end
    return true
end

local function transmit(p)
    local payload = ns.Json.encode(p)
    if not payload or #payload > 1800 then stats.failed=stats.failed+1; return end
    local item = ns.Comms.sendLarge(TAG, payload, "GUILD", nil, true)
    if item then stats.queued=stats.queued+1 else stats.failed=stats.failed+1 end
    return item
end

-- Reply only on request. One small packet per step, with jitter across
-- officers; tombstones may be relayed by any currently authorized officer.
-- New clients suppress duplicate deletion relays heard while waiting.
local function scheduleReply(d, tombs)
    local guild, me = ns.guildKey(), ns.Store.canonical(ns.me())
    local state = {guild=guild, me=me, seen={}, di=1, pi=1, deadline=GetTime()+240}
    reply = state
    local function prepare()
    if reply ~= state then return end
    if ns.guildKey() ~= guild or ns.Store.canonical(ns.me()) ~= me or not officer(me) then reply=nil; return end
    local own, ids = {}, {}
    prune(d); pruneDeleted(tombs)
    for _, p in pairs(d) do if sameAuthor(p.author, me) and not tombs[p.id] then own[#own+1] = p end end
    table.sort(own, function(a,b) if a.at == b.at then return a.id > b.id end return a.at > b.at end)
    for id in pairs(tombs) do ids[#ids+1] = id end
    table.sort(ids, function(a,b) if tombs[a] == tombs[b] then return a > b end return tombs[a] > tombs[b] end)
    local selected = {}
    if #ids > 0 then
        local start = replyCursor % #ids
        for i=1, math.min(REPLY_DELETES,#ids) do selected[i] = ids[(start+i-1)%#ids+1] end
        replyCursor = (start + #selected) % #ids
    end
    if #own == 0 and #selected == 0 then reply=nil; return end
    local function step()
        if reply ~= state then return end
        if ns.guildKey() ~= guild or ns.Store.canonical(ns.me()) ~= me or not officer(me) then reply=nil; return end
        -- Let the existing shared queue drain before enqueueing another post.
        -- This is a bounded, on-demand job, not a recurring background ticker.
        if GetTime() >= state.deadline then reply=nil; return end
        if ns.NetworkControl and not ns.NetworkControl.canSend() then reply=nil; return end
        if state.item then
            local g = state.item.newsTransfer
            if not state.item.done or (g and not g.done) then
                ns.Performance.after("Timer news reply", 2, step)
                return
            end
            if not state.item.sentAt or (g and g.failed) then
                stats.failed=stats.failed+1
                -- Retry this logical post once, not an entire sync batch.
                -- Deleted/expired posts may not be resurrected by a retry.
                local p=state.payload
                if not state.retried and p and (p.op == "delete" or (d[p.id] == p and not tombs[p.id])) then
                    state.retried=true
                    state.item=transmit(p)
                    if not state.item then reply=nil; return end
                    ns.Performance.after("Timer news reply", 2, step)
                    return
                end
            end
            state.item, state.payload, state.retried = nil, nil, nil
        end
        local batch = {}
        while state.di <= #selected and #batch < DELETE_BATCH do
            local id = selected[state.di]; state.di = state.di + 1
            if tombs[id] and postTime(id) and not state.seen[id] then batch[#batch+1] = id end
        end
        if #batch > 0 then
            state.payload = {op="delete", ids=batch}
            state.item = transmit(state.payload); if not state.item then reply=nil; return end
        else
            while state.pi <= #own do
                local p = own[state.pi]; state.pi = state.pi + 1
                if d[p.id] == p and not tombs[p.id] then
                    state.payload = p
                    state.item = transmit(p); if not state.item then reply=nil; return end
                    break
                end
            end
        end
        if state.item or state.di <= #selected or state.pi <= #own then
            ns.Performance.after("Timer news reply", 1.5 + math.random()*0.8, step)
        else reply = nil end
    end
    step()
    end
    ns.Performance.after("Timer news reply", 0.6 + math.random()*3.4, prepare)
end

local function receive(payload, sender)
    if not syncContext() then return end
    stats.heard=stats.heard+1
    if not ns.Store.member(sender) then stats.noRoster=stats.noRoster+1; return end
    if payload == "?" then
        lastHeardAsk = GetTime()
        if reply or GetTime() - lastAnswer < 60 or not officer(ns.me()) then return end
        local d, tombs = db(), deletedDB(); if not d or not tombs then return end
        lastAnswer = GetTime()
        scheduleReply(d, tombs)
        return
    end
    if #payload > 1800 then stats.invalid=stats.invalid+1; return end
    if not officer(sender) then stats.denied=stats.denied+1; return end
    local p = ns.Json.decode(payload, { maxBytes = 1800, maxDepth = 3 })
    if type(p) ~= "table" then stats.invalid=stats.invalid+1; return end
    local d, tombs = db(), deletedDB(); if not d or not tombs then return end
    if p.op == "delete" then
        if not ns.Json.isArray(p.ids) or #p.ids < 1 or #p.ids > DELETE_BATCH then return end
        for _,id in ipairs(p.ids) do if not postTime(id) then return end end
        for _,id in ipairs(p.ids) do
            markDeleted(d, tombs, id)
            if reply and reply.guild == ns.guildKey() then reply.seen[id] = true end
        end
        -- Limit maintenance is bounded and only done on deletion traffic.
        if tombCount > MAX_DELETED or ns.now() - tombCleanAt >= 60 then pruneDeleted(tombs) end
        return
    end
    if not sameAuthor(p.author, sender) then stats.denied=stats.denied+1; return end
    if type(p.at) ~= "number" or p.at % 1 ~= 0
        or p.at > ns.now() + 60 or p.at < ns.now() - KEEP then stats.invalid=stats.invalid+1; return end
    if not postTime(p.id) or p.id ~= p.author .. ":" .. p.at or not plain(p.title, 80)
        or not plain(p.body, 700) or not categories[p.cat] then stats.invalid=stats.invalid+1; return end
    if d[p.id] or tombs[p.id] then stats.duplicate=stats.duplicate+1; return end
    if p.author ~= sender then stats.alias=stats.alias+1 end
    d[p.id] = { id=p.id, author=p.author, at=p.at, title=p.title, body=p.body, cat=p.cat }
    prune(d)
    revision = revision + 1
    stats.received=stats.received+1
end
ns.Comms.on(TAG, receive)

-- One automatic request per guild/session, only when the reader is
-- actually opened and our own roster entry is available. Nearby requests
-- from other members are coalesced: replies go to the entire guild.
local function askNews(manual)
    if not syncContext() then return false end
    if not ns.Store.member(ns.me()) then
        if manual then ns.print("Aktualnosci: poczekaj na wczytanie listy gildii.") end
        return false
    end
    if ns.NetworkControl and not ns.NetworkControl.canSend() then
        if manual then ns.print("Aktualnosci: synchronizacja wylaczona w Optymalizacji.") end
        return false
    end
    if not manual and (autoAsked or GetTime()-lastHeardAsk < 25) then
        autoAsked = true; return false
    end
    if GetTime()-lastAsk < 60 then
        -- An automatic request may have been sent on first opening the
        -- reader. An officer can still resend their posts immediately once.
        if manual and officer(ns.me()) and not reply and GetTime()-lastAnswer >= 60 then
            local d,tombs = db(),deletedDB()
            if d and tombs then
                lastAnswer=GetTime(); scheduleReply(d,tombs)
                ns.print("Aktualnosci: ponowne wysylanie wlasnych wpisow.")
                return true
            end
        end
        if manual then ns.print("Synchronizacja: odczekaj 60 sekund.") end
        return false
    end
    if not ns.Comms.sendLarge(TAG, "?", "GUILD", nil, true) then
        if manual then ns.print("Aktualnosci: nie udalo sie zakolejkowac prosby.") end
        stats.failed=stats.failed+1; return false
    end
    lastAsk, autoAsked = GetTime(), true
    stats.requests=stats.requests+1
    -- An officer's manual Sync also republishes their own saved posts,
    -- since Comms intentionally ignores our own broadcast query.
    if manual and officer(ns.me()) and not reply then
        local d,tombs = db(),deletedDB()
        if d and tombs then lastAnswer=GetTime(); scheduleReply(d,tombs) end
    end
    if manual then ns.print("Aktualnosci: prosba w kolejce; odpowiedzi moga przychodzic stopniowo. /inno newsdiag") end
    return true
end

function ns.newsDiagnostics()
    local d = db(); local n=0
    for _ in pairs(d or {}) do n=n+1 end
    ns.print(string.format("Newsy: lokalne %d | prosby %d | odebrane pakiety %d | nowe wpisy %d | zakolejkowane wpisy %d", n, stats.requests, stats.heard, stats.received, stats.queued))
    ns.print(string.format("Newsy: brak rosteru %d | odrzucone uprawnienia/autor %d | niepoprawne %d | aliasy %d | duplikaty/usuniete %d | bledy wysylki %d",stats.noRoster,stats.denied,stats.invalid,stats.alias,stats.duplicate,stats.failed))
    local wire = ns.Comms.newsWire
    if wire then
        ns.print(string.format("Newsy TRANSPORT: fragmenty w kolejce %d | wyslane %d | nieudane %d | pelne wysylki %d | przerwane %d",wire.queued,wire.sent,wire.failed,wire.complete,wire.incomplete))
        ns.print(string.format("Newsy TRANSPORT: prosby odebrane %d | fragmenty odebrane %d | pelne pakiety odebrane %d | wygasle %d",wire.requestsIn,wire.chunksIn,wire.wholeIn,wire.expired))
    end
    if ns.NetworkControl then ns.print("Newsy: wysylanie/odbior "..(ns.NetworkControl.canSend() and "WL" or "WYL")) end
end

local function bucketOf(cat)
    return (cat == 1 or cat == 2) and 1 or 2
end

local function currentSnapshot()
    local d = db(); if not d then return end
    local now = ns.now()
    if snapshot and snapshot.db == d and snapshot.revision == revision and now < snapshot.expires then
        return snapshot
    end
    prune(d)
    local all = {}
    local expires = now + KEEP
    for _,p in pairs(d) do
        all[#all+1] = p
        expires = math.min(expires, p.at + KEEP + 1)
    end
    table.sort(all, function(a,b) if a.at == b.at then return a.id > b.id end return a.at > b.at end)
    snapshot = {db=d, revision=revision, expires=expires, all=all}
    return snapshot
end

local function ensureMeasure(w)
    if w.measureTitle and w.measureBody then return end
    w.measureTitle = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local font, _, flags = w.measureTitle:GetFont()
    w.measureTitle:SetFont(font, 15, flags)
    w.measureTitle:SetWordWrap(true)
    w.measureTitle:SetJustifyH("LEFT")
    w.measureBody = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    w.measureBody:SetWordWrap(true)
    w.measureBody:SetJustifyH("LEFT")
    w.measureTitle:Hide(); w.measureBody:Hide()
end

local function acquireEntry(w, idx)
    w.entryPool = w.entryPool or {}
    local card = w.entryPool[idx]
    if card then return card end

    card = CreateFrame("Frame", nil, w.feedChild, "BackdropTemplate")
    S.panel(card, true)
    local e = S.colour.edge
    card:SetBackdropBorderColor(e[1], e[2], e[3], 0.42)

    card.title = S.heading(card, "", 15)
    card.title:SetPoint("TOPLEFT", 12, -10)
    card.title:SetJustifyH("LEFT")
    card.title:SetTextColor(0.73, 0.88, 0.66, 1)

    card.meta = S.text(card, "", true)
    card.meta:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
    card.meta:SetJustifyH("LEFT")

    card.body = S.text(card, "", false)
    card.body:SetPoint("TOPLEFT", card.meta, "BOTTOMLEFT", 0, -8)
    card.body:SetJustifyH("LEFT")
    card.body:SetJustifyV("TOP")
    card.body:SetWordWrap(true)

    card.shade = card:CreateTexture(nil, "BACKGROUND")
    card.shade:SetPoint("TOPLEFT", 1, -1)
    card.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    card.shade:SetColorTexture(S.colour.bgRaised[1], S.colour.bgRaised[2], S.colour.bgRaised[3], 0.18)

    w.entryPool[idx] = card
    return card
end

local function ensureSection(w, idx)
    w.sectionPool = w.sectionPool or {}
    local sec = w.sectionPool[idx]
    if sec then return sec end

    sec = CreateFrame("Frame", nil, w.feedChild)
    sec.title = S.heading(sec, "", 16)
    sec.title:SetPoint("TOPLEFT", 0, 0)
    sec.title:SetJustifyH("LEFT")
    sec.empty = S.text(sec, "", true)
    sec.empty:SetPoint("TOPLEFT", sec.title, "BOTTOMLEFT", 0, -8)
    sec.empty:SetJustifyH("LEFT")
    w.sectionPool[idx] = sec
    return sec
end

local function hidePool(pool)
    if not pool then return end
    for _, frame in ipairs(pool) do frame:Hide() end
end

local function renderFeed(w, data, width, checkpoint)
    if not w or not w.feedChild then return end
    ensureMeasure(w)
    hidePool(w.entryPool)
    hidePool(w.sectionPool)

    w.feedChild:SetWidth(width + 4)
    local y = -4
    local entryIndex = 0

    local function titleH(text)
        w.measureTitle:SetWidth(width - 24)
        w.measureTitle:SetText(text or "")
        return math.max(20, math.ceil((w.measureTitle:GetStringHeight() or 20)))
    end
    local function bodyH(text)
        w.measureBody:SetWidth(width - 24)
        w.measureBody:SetText(text or "")
        return math.max(16, math.ceil((w.measureBody:GetStringHeight() or 16)))
    end

    if #data.all == 0 then
        local sec = ensureSection(w, 1)
        sec:Show()
        sec:ClearAllPoints()
        sec:SetPoint("TOPLEFT", w.feedChild, "TOPLEFT", 2, y)
        sec:SetWidth(width)
        sec:SetHeight(32)
        sec.title:SetText("")
        sec.empty:SetText("Brak aktualnosci.")
        sec.empty:Show()
        sec.empty:ClearAllPoints()
        sec.empty:SetPoint("TOPLEFT", sec, "TOPLEFT", 0, 0)
        y = y - 32
    else
        for _, p in ipairs(data.all) do
            checkpoint()
            entryIndex = entryIndex + 1
            local card = acquireEntry(w, entryIndex)
            local tH = titleH(p.title)
            local bH = bodyH(p.body)
            local cH = 16 + tH + 4 + 14 + 8 + bH + 12
            card:Show()
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", w.feedChild, "TOPLEFT", 2, y)
            card:SetWidth(width)
            card:SetHeight(cH)
            card.title:ClearAllPoints()
            card.title:SetPoint("TOPLEFT", 12, -10)
            card.title:SetWidth(width - 24)
            card.title:SetWordWrap(true)
            card.title:SetText(p.title or "")
            card.title:SetHeight(tH)
            card.meta:ClearAllPoints()
            card.meta:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
            card.meta:SetWidth(width - 24)
            card.meta:SetWordWrap(false)
            card.meta:SetHeight(14)
            card.meta:SetText((ns.shortName(p.author) or "?") .. "  ·  " .. (date("%d.%m.%Y %H:%M", p.at) or ""))
            card.body:ClearAllPoints()
            card.body:SetPoint("TOPLEFT", card.meta, "BOTTOMLEFT", 0, -8)
            card.body:SetWidth(width - 24)
            card.body:SetText(p.body or "")
            card.body:SetHeight(bH)
            y = y - cH - 10
        end
    end

    w.feedChild:SetHeight(math.max(1, -y + 6))
    if w.feedBar then w.feedBar:Sync() end
end

local function refreshReader(w)
    if w.feed and syncContext() and not autoAsked then askNews(false) end
    local data = currentSnapshot(); if not w.feed then return end
    if not data then
        hidePool(w.entryPool); hidePool(w.sectionPool); w.rendered = nil
        w.feedChild:SetHeight(1); w.feedBar:Sync(); return
    end
    local width = math.floor((w.feed:GetWidth() or 0) - 6)
    if width < 100 then return end
    if w.rendered == data and w.renderWidth == width then return end
    local key = tostring(data)..":"..width
    if ns.UIWork.pending("news", key) then return end
    w.rendered = nil
    ns.UIWork.start("news", key, function()
        return data.db == db() and data.revision == revision and ns.now() < data.expires
            and math.floor((w.feed:GetWidth() or 0)-6) == width
    end, function()
        renderFeed(w, data, width, ns.UIWork.checkpoint)
    end, function()
        w.rendered, w.renderWidth = data, width
    end)
end

local function buildReader(w)
    local heading = S.heading(w, "AKTUALNOSCI ZAKONU", 16)
    heading:SetPoint("TOPLEFT", 2, -3)
    local sync = S.button(w, "Synchronizuj", 145, 24)
    sync:SetPoint("TOPRIGHT", -2, 0)
    sync:SetScript("OnClick", function() askNews(true) end)

    local feed = CreateFrame("ScrollFrame", nil, w)
    feed:SetPoint("TOPLEFT", 2, -34)
    feed:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -14, 2)
    feed.offset = 0
    feed:EnableMouseWheel(true)
    w.feed = feed

    local child = CreateFrame("Frame", nil, feed)
    child:SetSize(1, 1)
    feed:SetScrollChild(child)
    feed.child = child
    w.feedChild = child

    local bar = S.scrollBar(w, feed)
    bar:SetPoint("TOPRIGHT", w, "TOPRIGHT", -2, -34)
    bar:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -2, 2)
    w.feedBar = bar

    feed:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    feed:SetScript("OnSizeChanged", function(self, width)
        if w.feedBar then w.feedBar:Sync() end
    end)
    w:HookScript("OnShow", function() if w.feedBar then w.feedBar:Sync() end end)
end

local function publishPost(title, body, cat)
    syncContext()
    local d = db()
    local me = ns.Store.canonical(ns.me())
    if not d or not officer(me) or GetTime() - lastPost < 30 then return false end
    if title == "" or body == "" or not plain(title, 80) or not plain(body, 700) then
        ns.print("Wpisz tytul i tresc bez kodow formatowania.")
        return false
    end
    local at = ns.now()
    local tombs = deletedDB()
    if tombs and tombs[me .. ":" .. at] then return false end
    local p = { id = me .. ":" .. at, at = at, author = me, title = title, body = body, cat = cat }
    if not transmit(p) then
        ns.print("Nie mozna wyslac ogloszenia (sprawdz synchronizacje).")
        return false
    end
    lastPost = GetTime()
    d[p.id] = p
    prune(d)
    revision = revision + 1
    return true
end

local function deletePost(id, expectedDB)
    local d, tombs = db(), deletedDB()
    local me = ns.Store.canonical(ns.me())
    if not d or d ~= expectedDB or not tombs or not officer(me) or not d[id] or not postTime(id) then return false end
    if not transmit({op="delete", ids={id}}) then
        ns.print("Nie mozna wyslac usuniecia. Sprawdz synchronizacje.")
        return false
    end
    markDeleted(d, tombs, id)
    if tombCount > MAX_DELETED or ns.now() - tombCleanAt >= 60 then pruneDeleted(tombs) end
    ns.print("Usunieto wpis z aktualnosci.")
    return true
end

local function refreshPublisher(w)
    if not w.list then return end
    local data = currentSnapshot()
    local can = officer(ns.me())
    if can ~= w.canPublish then
        w.canPublish = can
        w.publish:SetEnabled(can)
        w.titleBox:SetEnabled(can); w.bodyBox:SetEnabled(can); w.category:SetEnabled(can)
    end
    if w.selected and (not data or data.db ~= w.selectedDB or not data.db[w.selected]) then
        w.selected, w.selectedDB = nil, nil
    end
    if w.listData == data and w.listSelected == w.selected and w.listCan == can then return end
    w.listData, w.listSelected, w.listCan = data, w.selected, can
    local rows = {{header=true, cells={"TYTUL", "DATA", "AUTOR"}}}
    if data then
        for _,p in ipairs(data.all) do
            local id = p.id
            rows[#rows+1] = {selected=id==w.selected, cells={p.title, date("%d.%m.%Y %H:%M",p.at),ns.shortName(p.author)},
                onClick=function() w.selected, w.selectedDB = id, data.db; refreshPublisher(w) end}
        end
    end
    if #rows == 1 then rows[#rows+1] = {cells={"Brak opublikowanych wpisow."}} end
    w.list:SetRows(rows)
    w.remove:SetEnabled(can and w.selected ~= nil)
end

local function buildPublisher(w)
    local heading = S.heading(w, "NEWSY ZAKONU", 16)
    heading:SetPoint("TOPLEFT", 2, -3)
    local intro = S.text(w, "Panel administracyjny do publikowania wiadomosci i newsow dla Zakonu.", true)
    intro:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
    intro:SetPoint("RIGHT", w, "RIGHT", -12, 0)

    local form = CreateFrame("Frame", nil, w, "BackdropTemplate")
    S.panel(form, true)
    form:SetPoint("TOPLEFT", 0, -52)
    form:SetPoint("TOPRIGHT", 0, -52)
    form:SetHeight(290)

    local label1 = S.heading(form, "TYTUL", 14)
    label1:SetPoint("TOPLEFT", 12, -14)
    w.titleBox = S.editBox(form, 420, 24, "Tytul ogloszenia")
    w.titleBox:SetPoint("TOPLEFT", 12, -38)
    w.titleBox:SetPoint("RIGHT", form, "RIGHT", -160, 0)
    if w.titleBox.SetMaxBytes then w.titleBox:SetMaxBytes(80) end

    local label2 = S.heading(form, "TYP WPISU", 14)
    label2:SetPoint("TOPLEFT", w.titleBox, "TOPRIGHT", 14, 24)
    local cat = 1
    w.category = S.button(form, categories[cat], 135, 24)
    w.category:SetPoint("TOPRIGHT", -12, -38)
    w.category:SetScript("OnClick", function(self)
        local items = {}
        for i, label in ipairs(categories) do
            local k = i
            items[#items + 1] = { label = label, onClick = function() cat = k; self:SetText(categories[k]) end }
        end
        UI.actionMenu(self, "Kategoria", items)
    end)

    local label3 = S.heading(form, "TRESC", 14)
    label3:SetPoint("TOPLEFT", 12, -76)
    w.bodyBox = S.editBox(form, 420, 138, "Tresc ogloszenia")
    w.bodyBox:SetPoint("TOPLEFT", 12, -100)
    w.bodyBox:SetPoint("RIGHT", form, "RIGHT", -12, 0)
    w.bodyBox:SetMultiLine(true)
    w.bodyBox:SetHeight(138)
    w.bodyBox:SetTextInsets(6, 6, 6, 6)
    w.bodyBox:SetScript("OnEnterPressed", function(self) self:Insert("\n") end)
    if w.bodyBox.SetMaxBytes then w.bodyBox:SetMaxBytes(700) end

    w.publish = S.button(form, "Opublikuj", 135, 25)
    w.publish:SetPoint("BOTTOMRIGHT", -12, 12)
    w.publish:SetScript("OnClick", function()
        if publishPost(w.titleBox:GetText(), w.bodyBox:GetText(), cat) then
            w.titleBox:SetText("")
            w.bodyBox:SetText("")
            refreshPublisher(w)
        end
    end)

    local listHeading = S.heading(w, "OPUBLIKOWANE WIADOMOSCI", 14)
    listHeading:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 2, -14)
    w.remove = S.button(w, "Usun wybrany wpis", 160, 24, "danger")
    w.remove:SetPoint("TOPRIGHT", form, "BOTTOMRIGHT", 0, -8)
    w.remove:SetEnabled(false)
    w.remove:SetScript("OnClick", function()
        local id, d = w.selected, w.selectedDB
        local p = id and d and d[id]
        if not p or not officer(ns.me()) then return end
        UI.confirm("Usunac wpis dla Zakonu?\n\n"..p.title.."\n"..date("%d.%m.%Y %H:%M",p.at), function()
            if deletePost(id, d) then w.selected, w.selectedDB = nil,nil end
            refreshPublisher(w)
        end)
    end)
    w.list = UI.newList(w)
    w.list.frame:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -38)
    w.list.frame:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 0, 2)
    w.list:SetColumns({{fill=true},{width=155},{width=155}})
    w.list:SetVirtualized(true)
    refreshPublisher(w)
end

UI.registerTab({
    id = "news", label = "Aktualnosci", group = "guild",
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    build = buildReader, refresh = refreshReader,
})

UI.registerTab({
    id = "news_publish", label = "Newsy Zakonu", short = "Newsy", group = "admin",
    icon = "Interface\\Icons\\INV_Letter_15",
    shown = function() return officer(ns.me()) end,
    noAccess = function() return "Panel Newsy Zakonu jest dostepny dla Rady i Opiekunow." end,
    build = buildPublisher, refresh = refreshPublisher,
})
