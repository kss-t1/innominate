--[=[---------------------------------------------------------------------
  Export — the guild's raid groups as JSON, for the website.

  Raid Builder's "Export to website", and /fg export. The format is
  docs/14-raid-groups-export-format.md. That document is the contract:
  this file and the site's import are written against it, not against
  each other, and a change here is a change there first.

  WHAT IT EXPORTS

  The SAVED data, as this client holds it right now: the raid groups
  from the guild's shared copy (Config, which every client running the
  addon keeps and syncs), each with when and by whom it was last
  changed, and every member's role and groups from the same copy. Never
  the Raid Builder's unsaved draft, which nobody else can see and which
  may never be saved.

  THREE RULES, the same ones SystematicExport keeps for the roster:

    1. TRANSLATE NOTHING. Class tokens, rank indexes and GUIDs go out as
       the client gave them; the server maps them into its own words.
       The one translation is role letters to words ("T" -> "tank"),
       because the letters are this addon's private storage code, not
       the game's.

    2. SAME DATA, SAME BYTES. Object keys are sorted and every list has
       a fixed order, so the same data gives the same bytes apart from
       generated_at, the moment of export. source.as_of is the newest
       change in the shared copy, so it moves only when something does.
       To tell "nothing changed", compare groups and roles, not the
       whole paste.

    3. UNKNOWN IS null. A value the client did not give is null, never
       "" or 0, so the server can tell "none" from "not known".

  FRESH DATA

  The roster a client holds is a copy that moves only when the server
  answers a roster request. A promotion, a level gained or a member who
  left is not in it until then, and the export would carry the old rank
  and level. So Export.show asks the server first and builds on its
  answer, as SystematicExport does: the next
  GUILD_ROSTER_UPDATE, or after ANSWER_WAIT if none comes. Within
  REQUEST_THROTTLE of our last request the client would drop another
  unanswered, and its copy is as fresh as asking could make it, so then
  the export is built at once. Only our own requests are counted (Store
  does not say when anything else asked): one the client drops for
  being too soon after another costs at most ANSWER_WAIT. Export.fresh
  (1.1.0) waits the same way, on the same throttle, for the Export tab's
  forevercommunity.org export (CommunityExport.lua).

  An addon cannot make HTTP requests (WoW has no network API), hence the
  copy box.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Export = {}
ns.Export = Export

local FORMAT         = "systematic.raidgroups"
local SCHEMA_VERSION = 1

-- What the copy box tells the player to do with it. Change this when the
-- site's import is switched on.
local HINT = ns.Lkey("Ctrl+C copies all of it. The website import is not switched on yet.")

--- JSON null. A Lua table cannot hold nil, so a field that must be
--- written as null (an unknown GUID, a member with no role) holds this.
local NULL = setmetatable({}, { __tostring = function() return "null" end })
Export.NULL = NULL

local ROLE_WORD = { T = "tank", H = "healer", D = "dps" }
-- Group members are listed tanks, healers, DPS, then no role, as in game.
local ROLE_RANK = { T = 1, H = 2, D = 3 }

local NOT_LOADED = ns.Lkey("the guild roster has not loaded yet. Try again in a few seconds.")

-- The client answers one roster request per this many seconds and drops
-- the rest without a word (see FRESH DATA).
local REQUEST_THROTTLE = 10
-- How long to wait for the server's answer before exporting what we have.
local ANSWER_WAIT = 3

local window   -- built on first show; most sessions never export

local askedAt          -- GetTime() of our last roster request
local waiting          -- the export waiting for the server's answer: { note = ... }
local asking = false   -- inside our own request: an answer then is Export.show's to take up

-- ---------------------------------------------------------------------
-- JSON
--
-- Hand-rolled (an addon cannot load a library), and strict about the
-- things that make a paste fail on the server: control characters,
-- broken UTF-8, NaN, and the empty table that could be a list or an
-- object.
-- ---------------------------------------------------------------------

local REPLACEMENT = "\239\191\189"   -- U+FFFD, in place of a byte that is not UTF-8

--- The string with every byte that is not part of valid UTF-8 replaced.
-- PHP's json_decode refuses a whole document over one bad byte, and a
-- name cut to a byte count rather than a character count ends in one.
local function cleanUTF8(s)
    if not s:find("[\128-\255]") then
        return s
    end

    local out, i, n = {}, 1, #s
    while i <= n do
        local c   = s:byte(i)
        local len = 0
        if c < 0x80 then
            len = 1
        elseif c >= 0xC2 and c <= 0xDF then
            len = 2
        elseif c >= 0xE0 and c <= 0xEF then
            len = 3
        elseif c >= 0xF0 and c <= 0xF4 then
            len = 4
        end

        local ok = len > 0 and i + len - 1 <= n
        if ok and len > 1 then
            for j = i + 1, i + len - 1 do
                local cc = s:byte(j)
                if cc < 0x80 or cc > 0xBF then
                    ok = false
                    break
                end
            end

            -- Well-formed bytes that are still not UTF-8: overlong forms,
            -- UTF-16 surrogates, and code points past U+10FFFF.
            local c2 = s:byte(i + 1)
            if ok and ((c == 0xE0 and c2 < 0xA0) or (c == 0xED and c2 > 0x9F)
                or (c == 0xF0 and c2 < 0x90) or (c == 0xF4 and c2 > 0x8F)) then
                ok = false
            end
        end

        if ok then
            out[#out + 1] = s:sub(i, i + len - 1)
            i = i + len
        else
            out[#out + 1] = REPLACEMENT
            i = i + 1
        end
    end

    return table.concat(out)
end

local function escapeChar(c)
    if c == '"' then
        return '\\"'
    elseif c == "\\" then
        return "\\\\"
    end

    return string.format("\\u%04X", c:byte())
end

local function encodeString(s)
    -- %c is the control characters (0-31 and 127), a raw one of which
    -- makes the whole document invalid. "|" goes too: the copy box is a
    -- WoW edit box, where "|" starts an escape ("|n" a new line, "|c" a
    -- colour), so a raw one could change what gets copied.
    return '"' .. (cleanUTF8(s):gsub('[%c"\\|]', escapeChar)) .. '"'
end

local function encodeNumber(v)
    -- NaN and infinity are not JSON; null is better than a token that
    -- makes the whole paste unparseable.
    if v ~= v or v == math.huge or v == -math.huge then
        return "null"
    end

    -- -0 is the same data as 0, so it must be the same bytes.
    if v == 0 then
        return "0"
    end

    -- Whole numbers without a decimal point, the same on every Lua: 5.3
    -- would write tostring(60.0) as "60.0".
    if v == math.floor(v) and v > -1e15 and v < 1e15 then
        return string.format("%.0f", v)
    end

    return string.format("%.14g", v)
end

--- n if the table is a list (keys exactly 1..n), else nil. Counted by
--- pairs rather than #, which is undefined on a table with holes. An
--- empty table is a list of 0: every empty thing this file writes is one.
local function listLength(t)
    local count, max = 0, 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
            return nil
        end
        count = count + 1
        if k > max then
            max = k
        end
    end

    return max == count and count or nil
end

local encodeValue   -- tables recurse into it

local function encodeTable(t, active)
    if active[t] then
        error("Export.encode: a table contains itself", 0)
    end
    active[t] = true

    local result
    local n = listLength(t)
    if n then
        local parts = {}
        for i = 1, n do
            parts[i] = encodeValue(t[i], active)
        end
        result = "[" .. table.concat(parts, ",") .. "]"
    else
        -- Keys are written as strings and sorted, so the same data gives
        -- the same bytes whatever order the table was filled in. Keys that
        -- are neither strings nor numbers have no JSON form and are left
        -- out (this file never makes one).
        local keys = {}
        for k in pairs(t) do
            local kind = type(k)
            if kind == "string" then
                keys[#keys + 1] = { text = k, key = k, kind = kind }
            elseif kind == "number" then
                keys[#keys + 1] = { text = encodeNumber(k), key = k, kind = kind }
            end
        end
        table.sort(keys, function(a, b)
            if a.text ~= b.text then
                return a.text < b.text
            end
            return a.kind < b.kind
        end)

        local parts = {}
        for i, entry in ipairs(keys) do
            parts[i] = encodeString(entry.text) .. ":" .. encodeValue(t[entry.key], active)
        end
        result = "{" .. table.concat(parts, ",") .. "}"
    end

    active[t] = nil

    return result
end

encodeValue = function(v, active)
    -- Usable first: comparing a secret value, even to NULL, is an error.
    if not ns.usable(v) or v == NULL then
        return "null"
    end

    local kind = type(v)
    if kind == "string" then
        return encodeString(v)
    elseif kind == "number" then
        return encodeNumber(v)
    elseif kind == "boolean" then
        return v and "true" or "false"
    elseif kind == "table" then
        return encodeTable(v, active)
    end

    return "null"   -- functions and userdata: nothing JSON can say
end

--- JSON for a Lua value: keys sorted, lists as arrays, {} as [], nil and
--- Export.NULL as null. Compact, on one line.
function Export.encode(value)
    return encodeValue(value, {})
end

-- ---------------------------------------------------------------------
-- The document
-- ---------------------------------------------------------------------

--- A value the client gave, or NULL: nil, a secret value and "" all mean
--- "not known" in the document.
local function known(v)
    if not ns.usable(v) or v == "" then
        return NULL
    end

    return v
end

--- "Name Surname-Realm" -> "Name Surname", "Realm". Split at the LAST
--- hyphen and never at a space: Forever names are two words.
local function splitName(full)
    if not ns.usable(full) or type(full) ~= "string" or full == "" then
        return NULL, NULL
    end

    local name, realm = full:match("^(.+)%-([^%-]+)$")
    if not name then
        -- The roster leaves the realm off for our own.
        return full, known(ns.realm())
    end

    return name, realm
end

local function roleOf(m)
    local tag = m.tag or (m.name and ns.Store.tagOf(m.name))

    return tag and tag.role
end

local function memberDoc(m)
    local name, realm = splitName(m.name)

    return {
        name       = name,
        realm      = realm,
        class      = known(m.class),
        role       = ROLE_WORD[roleOf(m)] or NULL,
        rank_index = known(m.rankIndex),
        level      = known(m.level),
        guid       = known(m.guid),
    }
end

-- Sorted here, not trusted from Store: the order is part of rule 2, so
-- it should not depend on how another file happens to sort.
local function byName(a, b)
    return tostring(a.name) < tostring(b.name)
end

local function byRoleThenName(a, b)
    local ra, rb = ROLE_RANK[roleOf(a)] or 4, ROLE_RANK[roleOf(b)] or 4
    if ra ~= rb then
        return ra < rb
    end

    return byName(a, b)
end

local function copyOf(list)
    local out = {}
    for i, v in ipairs(list or {}) do
        out[i] = v
    end

    return out
end

--- When and by whom each group's definition was last changed:
--- [id] = { t, by }. Empty where Config is not loaded.
local function groupStamps()
    local stamps = ns.Config and ns.Config.stamps and ns.Config.stamps()

    return (stamps and stamps.groups) or {}
end

local function faction()
    -- Guilds are one faction, so the exporter's is the guild's.
    local group = UnitFactionGroup("player")
    if ns.usable(group) then
        if group == "Horde" then
            return "horde"
        elseif group == "Alliance" then
            return "alliance"
        end
    end

    return "neutral"
end

--- The export document (docs/14), from the stored data as of now.
function Export.build()
    local Store = ns.Store

    local defs = copyOf(Store.groups(true))
    table.sort(defs, function(a, b) return a.id < b.id end)

    local stamps = groupStamps()
    local groups = {}
    for _, def in ipairs(defs) do
        local list = copyOf(Store.groupMembers(def.id))
        table.sort(list, byRoleThenName)

        local members = {}
        for i, m in ipairs(list) do
            members[i] = memberDoc(m)
        end

        local stamp = stamps[def.id] or {}
        groups[#groups + 1] = {
            id         = def.id,
            name       = known(def.name),
            size       = known(def.size),
            visible    = def.visible and true or false,
            members    = members,
            -- The definition's own clock (realm time) and author, as the
            -- full "Name-Realm", like source.from. They say how old the
            -- name, size and visibility are; source.as_of says how old
            -- the memberships are.
            updated_at = known(stamp.t),
            updated_by = known(stamp.by),
        }
    end

    local roster = copyOf(Store.members())
    table.sort(roster, byName)

    local roles = {}
    for _, m in ipairs(roster) do
        if ROLE_WORD[roleOf(m)] then
            roles[#roles + 1] = memberDoc(m)
        end
    end

    local kind, asOf, from = Store.source()
    local meName, meRealm  = splitName(ns.me())
    -- version ("1.60.1"), build, date, interface (16001): the first is the
    -- one a person recognises, the last the one the TOC is keyed on.
    local version, _, _, interface = GetBuildInfo()

    return {
        format         = FORMAT,
        schema_version = SCHEMA_VERSION,
        -- Realm time, comparable across clients. The server refuses stale
        -- and out-of-order exports on it.
        generated_at   = ns.now(),
        addon          = { name = ns.ADDON_NAME, version = ns.VERSION },
        game           = {
            -- The raw number: the named WOW_PROJECT_* constants have
            -- changed between clients, and the server should see an
            -- unknown one rather than have it guessed at here.
            project_id = WOW_PROJECT_ID or 0,
            build      = known(version),
            interface  = known(interface),
            locale     = known(GetLocale and GetLocale()),
        },
        guild          = {
            name             = known(ns.myGuild()),
            realm            = known(GetRealmName and GetRealmName()),
            realm_normalized = known(ns.realm()),
            faction          = faction(),
        },
        exporter       = {
            name  = meName,
            realm = meRealm,
        },
        source         = {
            kind  = kind or "none",
            as_of = known(asOf),
            from  = known(from),
        },
        groups         = groups,
        roles          = roles,
        counts         = {
            groups            = #groups,
            members_with_role = #roles,
            roster_total      = #roster,
        },
    }
end

--- The export document as JSON: what the copy box holds.
function Export.json()
    return Export.encode(Export.build())
end

-- ---------------------------------------------------------------------
-- The copy box
-- ---------------------------------------------------------------------

--- n with the word for one or for many: one and many are format keys
--- ("%d raid group", "%d raid groups"), looked up here.
local function plural(n, one, many)
    return (n == 1 and L[one] or L[many]):format(n)
end

local function ago(seconds)
    seconds = math.max(0, seconds)
    if seconds < 90 then
        return L["just now"]
    elseif seconds < 5400 then
        return string.format(L["%d min ago"], math.floor(seconds / 60 + 0.5))
    elseif seconds < 172800 then
        return string.format(L["%d h ago"], math.floor(seconds / 3600 + 0.5))
    end

    return string.format(L["%d days ago"], math.floor(seconds / 86400 + 0.5))
end

--- How current the shared copy in this export is, in a sentence.
local function sourceLine(doc)
    local source = doc.source

    if source.kind == "shared" then
        if source.as_of == NULL then
            return L["Nothing has been saved yet."]
        end

        local who = source.from ~= NULL and ns.shortName(source.from) or L["someone"]

        return L["As of the last change, by %s, %s."]:format(who, ago(ns.now() - source.as_of))
    end

    -- The guild hasn't answered our first compare yet, so every group
    -- may look empty. The site refuses this; saying so here saves a trip
    -- through the browser.
    return ns.C.warn
        .. L["Still asking the guild for its raid groups, so this export may be missing members and the site will refuse it. Export again in a few seconds."]
        .. "|r"
end

local function selectAll()
    -- Focus and select, so the whole thing is one Ctrl+C. A partial
    -- selection is the other way to paste a truncated document.
    window.edit:SetFocus()
    window.edit:HighlightText()
end

-- The header bar, as the main window has it (2.0).
local HEADER_H = 40

local function buildWindow()
    if window then
        return window
    end

    local S = ns.Skin

    window = CreateFrame("Frame", "InnominateExportFrame", UIParent, "BackdropTemplate")
    S.panel(window)
    window:SetSize(640, 460)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    -- The main window shares the strata; opened from Raid Builder, this
    -- one has to come up on top of it.
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    table.insert(UISpecialFrames, "InnominateExportFrame")   -- Escape closes it

    local band = window:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -1)
    band:SetHeight(HEADER_H - 1)
    S.gradient(band, S.colour.gold, 0.14, 0.02)
    window.headerBand = band

    local close = S.closeButton(window)
    close:ClearAllPoints()
    close:SetPoint("RIGHT", window, "TOPRIGHT", -10, -HEADER_H / 2)

    local title = S.heading(window, L["Export to website"], 18)
    title:SetPoint("LEFT", window, "TOPLEFT", 16, -HEADER_H / 2)
    window.title = title

    local rule = S.rule(window)
    rule:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -HEADER_H)
    rule:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -HEADER_H)

    window.summary = S.text(window, "", false, "GameFontHighlight")
    window.summary:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -(HEADER_H + 10))
    window.summary:SetPoint("TOPRIGHT", window, "TOPRIGHT", -14, -(HEADER_H + 10))

    window.source = S.text(window, "", true)
    window.source:SetPoint("TOPLEFT", window.summary, "BOTTOMLEFT", 0, -4)
    window.source:SetPoint("TOPRIGHT", window.summary, "BOTTOMRIGHT", 0, -4)

    -- The caller's word on it, e.g. Raid Builder's "this is the saved
    -- data, not your unsaved changes".
    window.note = S.text(window, "", true)
    window.note:SetPoint("TOPLEFT", window.source, "BOTTOMLEFT", 0, -4)
    window.note:SetPoint("TOPRIGHT", window.source, "BOTTOMRIGHT", 0, -4)

    local box = CreateFrame("Frame", nil, window, "BackdropTemplate")
    S.panel(box, true)
    -- Room above for the summary, a two-line source warning and a note.
    box:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -(HEADER_H + 78))
    box:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -12, 44)

    -- No template: the skin's flat bar on the right of the box. (Still
    -- named, as it was for the template; nothing looks it up now.)
    local scroll = CreateFrame("ScrollFrame", "InnominateExportFrameScroll", window)
    scroll:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -(S.SCROLL_BAR_W + 12), 6)
    -- Siblings of one level draw in no fixed order; keep the text above
    -- the panel behind it.
    scroll:SetFrameLevel(box:GetFrameLevel() + 1)
    scroll.offset = 0

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(580)
    edit:SetScript("OnEscapePressed", function() window:Hide() end)
    -- The text is ours: put it back if edited, so a stray keystroke
    -- cannot produce a half-valid paste.
    edit:SetScript("OnTextChanged", function(self, byUser)
        if byUser and self.payload then
            self:SetText(self.payload)
            self:HighlightText()
        end
    end)
    scroll:SetScrollChild(edit)
    scroll.child = edit
    window.edit = edit

    local bar = S.scrollBar(box, scroll)
    bar:SetPoint("TOPRIGHT", box, "TOPRIGHT", -4, -6)
    bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, 6)
    window.scroll, window.bar = scroll, bar

    -- A scroll child has no width of its own; the text wraps at the
    -- scroll frame's. The bar follows the text's height.
    scroll:SetScript("OnSizeChanged", function(_, width)
        edit:SetWidth(math.max(1, width))
        bar:Sync()
    end)
    scroll:SetScript("OnScrollRangeChanged", function()
        bar:Sync()
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    -- The view doesn't follow the caret (OnCursorChanged), as 1.x's
    -- template didn't either: SetText leaves the caret at the end of the
    -- text, so following it would open every long export at its last
    -- line. The text is selected whole and copied; the wheel and the bar
    -- move the view.

    local close = S.button(window, L["Close"], 80, 22)
    close:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -12, 12)
    close:SetScript("OnClick", function() window:Hide() end)

    -- Clicking into the box drops the selection; this brings it back.
    -- What the window is for, so the primary button.
    local again = S.button(window, L["Select all"], 90, 22, "primary")
    again:SetPoint("RIGHT", close, "LEFT", -8, 0)
    again:SetScript("OnClick", selectAll)

    -- Both anchors on the same baseline (the buttons sit at 12, the text
    -- 6 above): mixing a bottom and a centre anchor would squeeze it.
    local hint = S.text(window, L[HINT], true)
    hint:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 14, 18)
    hint:SetPoint("BOTTOMRIGHT", again, "BOTTOMLEFT", -10, 6)

    return window
end

-- ---------------------------------------------------------------------
-- Asking the server (see FRESH DATA)
-- ---------------------------------------------------------------------

local function recentlyAsked()
    return askedAt ~= nil and GetTime() - askedAt < REQUEST_THROTTLE
end

local function ask()
    askedAt = GetTime()

    -- A client may answer inside the call. Under pcall so that an error
    -- cannot leave asking set, which would swallow every later answer.
    asking = true
    local ok, err = pcall(ns.Store.requestRoster)
    asking = false

    if not ok then
        error(err, 0)
    end
end

--- Fill the copy box from the roster as Store last read it.
local function present(note)
    local doc = Export.build()

    if doc.counts.roster_total == 0 then
        ns.print(L[NOT_LOADED], ns.C.warn)

        return
    end

    local hidden = 0
    for _, group in ipairs(doc.groups) do
        if not group.visible then
            hidden = hidden + 1
        end
    end

    local summary = plural(doc.counts.groups, ns.Lkey("%d raid group"), ns.Lkey("%d raid groups"))
    if hidden > 0 then
        summary = summary .. L[" (%d hidden)"]:format(hidden)
    end
    summary = summary .. " · " .. plural(doc.counts.members_with_role,
            ns.Lkey("%d member with a role"), ns.Lkey("%d members with a role"))
        .. " · " .. L["%d in the roster"]:format(doc.counts.roster_total)

    local json = Export.encode(doc)
    local f    = buildWindow()

    f.summary:SetText(summary)
    f.source:SetText(sourceLine(doc))
    f.note:SetText(note or "")
    f.edit.payload = json
    f.edit:SetText(json)
    -- From the top, the bar for the new text.
    ns.Skin.scrollTo(f.scroll, 0)
    f:Show()
    f:Raise()
    selectAll()
end

--- The server has answered, or has had its chance to: the copy box for
--- Export.show, and every Export.fresh waiting (1.1.0), told whether the
--- roster has loaded at all.
local function deliver(ticket)
    ns.Store.refresh(true)
    if ticket.show then
        present(ticket.note)
    end
    for _, fn in ipairs(ticket.fns) do
        fn(#ns.Store.members() > 0)
    end
end

--- Open the copy box with a fresh export: at once, or once the server
--- has sent the roster. note: an optional line for the caller to add
--- (Raid Builder uses it to say unsaved changes are not in it).
function Export.show(note)
    if not ns.myGuild() then
        ns.print(L["you are not in a guild."], ns.C.warn)

        return
    end

    -- Already waiting: that answer opens this one. Asking again inside
    -- the throttle would get nothing, and exporting now would not wait.
    if waiting then
        waiting.note, waiting.show = note, true

        return
    end

    local Store = ns.Store

    -- What this client holds, for the empty-roster check and for an
    -- export inside the throttle.
    Store.refresh(true)

    if #Store.members() == 0 then
        if not recentlyAsked() then
            ask()
        end
        ns.print(L[NOT_LOADED], ns.C.warn)

        return
    end

    if recentlyAsked() then
        present(note)

        return
    end

    local ticket = { note = note, show = true, fns = {} }
    waiting = ticket

    -- Safety net for an answer that never comes (a request the client
    -- dropped, say): export what we have. Set before asking, so not even
    -- an error in the request can leave this export waiting for good.
    C_Timer.After(ANSWER_WAIT, function()
        if waiting == ticket then
            waiting = nil
            deliver(ticket)
        end
    end)

    ask()

    -- Answered inside the call: the event handler left it to us.
    if waiting ~= ticket then
        deliver(ticket)

        return
    end

    ns.print(L["asking the server for the guild roster…"])
end

--- (1.1.0) Run fn once this client's roster is as fresh as asking the
--- server can make it, by Export.show's rules and on its throttle (one
--- request serves both): at once within REQUEST_THROTTLE of our last
--- request, else on the server's answer or after ANSWER_WAIT. fn(loaded):
--- false when the roster still has not loaded at all (then asked for, as
--- Export.show does). Returns "now" when fn has run, "asking" while it
--- waits. The forevercommunity.org export (CommunityExport.lua).
function Export.fresh(fn)
    if waiting then
        waiting.fns[#waiting.fns + 1] = fn

        return "asking"
    end

    local Store = ns.Store
    Store.refresh(true)

    if #Store.members() == 0 then
        if not recentlyAsked() then
            ask()
        end
        fn(false)

        return "now"
    end

    if recentlyAsked() then
        fn(true)

        return "now"
    end

    local ticket = { fns = { fn } }
    waiting = ticket

    C_Timer.After(ANSWER_WAIT, function()
        if waiting == ticket then
            waiting = nil
            deliver(ticket)
        end
    end)

    ask()

    if waiting ~= ticket then
        deliver(ticket)

        return "now"
    end

    return "asking"
end

-- The server's answer. Any roster update while waiting counts: the
-- client gives no way to tell an answer from other news.
ns.on("GUILD_ROSTER_UPDATE", function()
    local ticket = waiting
    if not ticket then
        return
    end

    waiting = nil
    if asking then
        return
    end

    -- Not from inside the event, which may have come from the middle of
    -- Store's own read of the roster.
    C_Timer.After(0, function()
        deliver(ticket)
    end)
end)
