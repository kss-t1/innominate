--[=[---------------------------------------------------------------------
  TabProfessions — the Professions tab (design/2.0.1.md §4, in the Guild
  group): the guild recipe directory, and craft requests.
  ForeverGuild 2.0.1.

  Everyone sees it. What it shows is Professions.lua's (every character's
  own scan of its profession windows, shared in Config's copy: see that
  file); this tab only reads it, and asks Professions for a change.

  TWO VIEWS

    Recipes   the recipes someone in the guild can craft, by name, with
              the profession and how many players can (those online
              first in the number). A search box (the recipe's name or
              what it makes), a profession menu, and Online only. The
              recipe picked, on the right: its profession and cooldown,
              its reagents, the open requests for it, and who can craft
              it: online first, a player's alts folded into the player
              (the row says which character knows it), with their skill
              and either "Ready" or "in 2 days" for a recipe that has a
              cooldown, else online or offline. A click on a crafter
              whispers them; a right click offers to invite them as
              well. "Request it" starts a craft request for the recipe.
              (1.3.6) A recipe row, a result in the request form and the
              recipe's name on the right show the crafted item's own
              tooltip (an enchant, which makes none, its name); a
              shift-click on the name links the item in chat.
    Requests  the craft requests: Open (everyone's), Mine (this
              account's characters', done or not), and I can make
              (open ones this character knows the recipe of). The one
              picked, on the right: what, how many, who asked, when,
              whether they need materials, the tip, the note, how long
              it has left (7 days), and who has said they will make it.
              The requester marks it Done or Cancels it; anyone who
              knows the recipe says "I'll make it" (and can take that
              back); "Whisper" reaches the requester. New request opens
              the form: a search over the whole catalogue (or shift-click
              an item), how many, I have the materials, a tip in gold,
              a note of up to 60 characters; five open at a time.

  THE HEADER PILL

  "N to make": open requests this character can make and has not said
  it will. Its tooltip lists them.

  THE OPTION

  The chat line a guildmate's request or claim brings (Professions.
  noticesOn) can be turned off here, at the foot of the Requests view.
  It is the Settings tab's setting settings.craftNotices (nil: on).

  THE PANE

  606 x 410 at the window's smallest. The list on the left is half the
  pane (280 to 340 px), the recipe or request on the right the rest.
  What is shown is worked out again when something changed (ns.onChange),
  when a filter or the pick changes, or after 30 seconds (a cooldown runs
  out, a request expires); the window's 5-second ticker otherwise redraws
  what it has. A long list shows its first 150 rows and says so.

  KEEPING IT CHEAP (1.4.0)

  The game loads an item's data when anything asks for it (a tooltip,
  the bags, loot, another addon) and says so (GET_ITEM_INFO_RECEIVED).
  Only the items Professions.itemName asked for change what this tab
  shows (Professions.arrived), and those arrive in bursts: they are
  gathered and worked out again once, ITEM_WAIT seconds after the first.
  A hovered recipe's tooltip loads its item without touching the tab:
  the game fills the tooltip in itself. Names found are kept for the
  session (Professions.itemName). One pass over the recipes checks the
  guild's copy once (Professions.index), not once per recipe; typing in
  a search box redraws once the typing pauses (TYPE_WAIT).
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local S = ns.Skin
local Professions = ns.Professions

local Tab = {}
ns.ProfessionsTab = Tab

local VIEW_W, VIEW_H, VIEW_GAP = 78, 22, 4
local BODY_Y         = -(VIEW_H + 6)
local FILTER_H       = 22
local LIST_Y         = -(FILTER_H + 6)
local LEFT_MIN, LEFT_MAX, LEFT_SHARE = 280, 340, 0.5
local GAP            = 10
local BUTTON_H       = 22
local ROWS_MAX       = 150
local CACHE_SECONDS  = 30
local FOOT_H         = 22
local SHOW_SAVED, SHOW_FAILED = 8, 30
local RESULTS_ROWS   = 5
local ITEM_WAIT      = 0.3    -- seconds: item arrivals gathered into one redraw
local TYPE_WAIT      = 0.15   -- seconds: a search box redraws once typing pauses

-- English keys (ns.Lkey), translated where they are shown: L[TEXT.ASKING].
-- A status line (say) keeps the key, and drawStatus translates it.
local TEXT = {
    NOT_IN_GUILD  = ns.Lkey("You're not in a guild."),
    ASKING        = ns.Lkey("Asking the guild…"),
    PICK_RECIPE   = ns.Lkey("Pick a recipe to see who can craft it."),
    PICK_REQUEST  = ns.Lkey("Pick a request to see it."),
    NO_RECIPES    = ns.Lkey("Nobody has shared a recipe yet. Click Refresh my professions and open your profession window."),
    NO_MATCH      = ns.Lkey("No shared recipe matches."),
    NO_CRAFTERS   = ns.Lkey("Nobody has shared that recipe."),
    NO_REQUESTS   = ns.Lkey("No craft requests."),
    NO_OPEN       = ns.Lkey("No craft requests are open."),
    NO_MINE       = ns.Lkey("You have no craft requests."),
    NO_MAKE       = ns.Lkey("No open request is one you can make."),
    NO_CLAIMS     = ns.Lkey("Nobody has said they will make it yet."),
    MORE          = ns.Lkey("%d more: type to narrow the list."),
    WHISPER_HINT  = ns.Lkey("Click a name to whisper. Right-click for more."),
    OFFLINE       = ns.Lkey("%s is offline."),
    NOTICES       = ns.Lkey("Tell me in chat when a guildmate asks for something I can make"),
    FORM_SEARCH   = ns.Lkey("Recipe name, or shift-click an item"),
    FORM_PICK     = ns.Lkey("Pick a recipe or an item from the list."),
    FORM_NONE     = ns.Lkey("No recipe matches. Shift-click an item to ask for it by item."),
    POSTED        = ns.Lkey("Posted. Guildmates who can make it have been told."),
    DONE_SAVED    = ns.Lkey("Marked done."),
    CANCEL_SAVED  = ns.Lkey("Cancelled."),
    CLAIM_SAVED   = ns.Lkey("Said. The requester can see you will make it."),
    WITHDRAWN     = ns.Lkey("Taken back."),
    TOO_MANY      = ns.Lkey("You have 5 craft requests open already. Mark one Done or Cancel it first."),
    ALL_PROFS     = ns.Lkey("All professions"),
}
Tab.TEXT = TEXT

local VIEWS = {
    { key = "recipes",  label = ns.Lkey("Recipes") },
    { key = "requests", label = ns.Lkey("Requests") },
}

local FILTERS = {
    { key = "open", label = ns.Lkey("Open"),        w = 56 },
    { key = "mine", label = ns.Lkey("Mine"),        w = 56 },
    { key = "make", label = ns.Lkey("I can make"),  w = 86 },
}

local STATE_TEXT = { o = ns.Lkey("Open"), d = ns.Lkey("Done"), c = ns.Lkey("Cancelled") }
local STATE_COLOUR = { o = "ok", d = "dim", c = "dim" }

local SHORT = {
    [171] = ns.Lkey("Alchemy"), [164] = ns.Lkey("Smithing"), [333] = ns.Lkey("Enchant"), [202] = ns.Lkey("Engineer"),
    [165] = ns.Lkey("Leather"), [197] = ns.Lkey("Tailoring"), [185] = ns.Lkey("Cooking"), [129] = ns.Lkey("First Aid"),
    [186] = ns.Lkey("Smelting"),
}

-- A cooldown group's "(every ... shares it)", by the group's key.
local SHARED = { [17187] = ns.Lkey("every transmute shares it") }

Tab.COLUMNS = {
    recipes  = { { fill = true }, { width = 60 }, { width = 54, justify = "RIGHT" } },
    crafters = { { fill = true }, { width = 40, justify = "RIGHT" }, { width = 76 } },
    requests = { { fill = true }, { width = 92 }, { width = 40, justify = "RIGHT" } },
    claims   = { { fill = true }, { width = 92, justify = "RIGHT" } },
    results  = { { fill = true }, { width = 60 }, { width = 30, justify = "RIGHT" } },
}

local state = {
    view      = "recipes",
    search    = "",
    prof      = nil,
    online    = false,
    spell     = nil,       -- the recipe picked in Recipes
    filter    = "open",
    rid       = nil,       -- the request picked
    form      = false,     -- the New request form is open
    choice    = nil,       -- the form's pick: { spell, item, prof, name }
    mats      = false,     -- the form's I have the materials
    status    = nil,       -- { text, ok, until }
}

local shown                -- the pane on screen
local cache = {}           -- name -> { at, value }
local refresh

-- ---------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------

local function bare(name)
    return ns.Store.bare(name)
end

local function dim(textIn)
    return S.hex.dim .. textIn .. "|r"
end

local function short(full)
    return ns.shortName(full) or full
end

--- A player as the roster shows them: in their class colour, by name.
local function playerName(full)
    local m = ns.Store.member(full)

    return ns.UI.classColoured(m and m.name or full, m and m.class)
end

local function protected(fn, pane)
    local handler = geterrorhandler and geterrorhandler()
    if not handler then
        -- Outside the client (tests): unprotected, so it fails loudly.
        return fn(pane)
    end

    xpcall(function() fn(pane) end, handler)
end

local function redraw()
    if shown and shown:IsVisible() then
        protected(refresh, shown)
    end
end

local function forget()
    cache = {}
end

local function cached(name, key, fn)
    local c = cache[name]
    if c and c.key == key and ns.now() - c.at < CACHE_SECONDS then
        return c.value
    end

    local value = fn()
    cache[name] = { key = key, at = ns.now(), value = value }

    return value
end

local function whisper(name)
    local target = ns.addressName(name)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. target .. " ")
    end
end

local function invite(name)
    local target = ns.addressName(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(target)
    elseif InviteUnit then
        InviteUnit(target)
    end
end

--- The line beside the buttons: text, and whether it is a success.
local function say(textIn, ok)
    state.status = { text = textIn, ok = ok, at = GetTime() }
    redraw()
end

local function addLine(tip, textIn, colour, wrap)
    local c = colour or S.colour.text
    tip:AddLine(textIn, c[1], c[2], c[3], wrap ~= false)
end

--- The crafted item's own tooltip (1.3.6), as the game shows it: by id,
--- else by its link. False when the recipe makes no item (an enchant)
--- or the client can show neither; the caller then writes its own title.
local function itemTooltip(tip, item)
    if not item then
        return false
    end

    local shown = tip.SetItemByID and pcall(tip.SetItemByID, tip, item)
    if not shown then
        shown = tip.SetHyperlink and pcall(tip.SetHyperlink, tip, "item:" .. item)
    end

    return shown and true or false
end
Tab.itemTooltip = itemTooltip

-- Enchants without a crafted item were previously shown as a bare recipe
-- name. Read the actual effect from the local WoW client only on hover;
-- never invent bonuses or precompute tooltips for the full recipe list.
local function enchantDescription(spell)
    if not spell then return nil end
    local getter = C_Spell and C_Spell.GetSpellDescription
    if type(getter) ~= "function" and type(GetSpellDescription) == "function" then
        getter = GetSpellDescription
    end
    if type(getter) ~= "function" then return nil end
    local ok, value = pcall(getter, spell)
    if ok and type(value) == "string" and value:match("%S") then
        return value
    end
    return nil
end

-- Show an enchant's bonus in highlighted green text, using client-provided
-- spell descriptions. If the description API has no data, show the game's
-- own spell tooltip instead (works for some Forever recipes).
local function enchantTooltip(tip, spell, name)
    if not spell then return false end
    local desc = enchantDescription(spell)
    if desc then
        tip:ClearLines()
        tip:AddLine(name or (GetSpellInfo and GetSpellInfo(spell)) or ("Spell " .. spell), 1, 1, 1)
        tip:AddLine("Efekt zaklecia:", 1, 0.82, 0.3)
        tip:AddLine(desc, 0.40, 1, 0.58, true)
        return true
    end

    if type(tip.SetSpellByID) == "function" then
        tip:ClearLines()
        local ok = pcall(tip.SetSpellByID, tip, spell)
        if ok and type(tip.NumLines) == "function" and tip:NumLines() > 0 then
            return true
        end
    end
    if type(tip.SetHyperlink) == "function" then
        tip:ClearLines()
        local ok = pcall(tip.SetHyperlink, tip, "spell:" .. spell)
        if ok and type(tip.NumLines) == "function" and tip:NumLines() > 0 then
            return true
        end
    end
    tip:ClearLines()
    return false
end

local function recipeTooltip(tip, recipe)
    if not recipe then return false end
    if itemTooltip(tip, recipe.item) then return true end
    if recipe.prof == 333 then
        return enchantTooltip(tip, recipe.spell, recipe.name)
    end
    return false
end

-- Exposed for isolated compatibility tests; does not start any background work.
Tab.recipeTooltip = recipeTooltip

--- A skinned button whose tip (b.tip) shows on hover, also while it is
--- disabled (why it is).
local function tipButton(parent, label, w, variant)
    local b = S.button(parent, label, w, BUTTON_H, variant)
    if b.SetMotionScriptsWhileDisabled then
        b:SetMotionScriptsWhileDisabled(true)
    end
    b:HookScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(L[self.tip], 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return b
end

local function leftWidth(w)
    w = tonumber(w) or 0

    return math.floor(math.min(LEFT_MAX, math.max(LEFT_MIN, w * LEFT_SHARE)))
end
Tab.leftWidth = leftWidth

-- ---------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------

local function profLabel(prof)
    return L[SHORT[prof] or Professions.name(prof) or "?"]
end

--- Everything the Recipes view needs, worked out again only when it may
--- have changed: the rows, the recipe picked, its crafters.
local function recipesModel()
    local key = table.concat({ state.search, tostring(state.prof), tostring(state.online) }, "|")

    return cached("recipes", key, function()
        local all = Professions.directory({ text = state.search, prof = state.prof, onlineOnly = state.online })
        local ix = Professions.index()
        local rows, here, pass = {}, {}, Professions.newPass()
        for i, r in ipairs(all) do
            -- Counted, not listed (1.4.1): a list per recipe was most of
            -- the tab's garbage.
            local players, on = Professions.counts(r.spell, ix, pass, here)
            if i <= ROWS_MAX then
                rows[i] = { spell = r.spell, prof = r.prof, name = r.name, item = r.item, players = players, online = on }
            end
        end

        local n = 0
        for _ in pairs(here) do
            n = n + 1
        end

        return { rows = rows, total = #all, online = n }
    end)
end

local function crafterTooltip(c, spell)
    return function(tip)
        tip:AddLine(playerName(c.player), 1, 1, 1)
        if bare(c.via) ~= bare(c.player) then
            addLine(tip, L["Knows it on %s."]:format(short(c.via)), S.colour.dim)
        end
        if #c.chars > 1 then
            local names = {}
            for i, n in ipairs(c.chars) do
                names[i] = short(n)
            end
            addLine(tip, L["Also: %s."]:format(table.concat(names, ", ")), S.colour.dim)
        end
        if c.skill then
            addLine(tip, L["Skill %d of %d."]:format(c.skill, c.max or c.skill), S.colour.text)
        end
        if c.cooldown then
            addLine(tip, L["Cooldown: %s."]:format(Professions.cooldownText(c.readyAt)), S.colour.text)
        end
        addLine(tip, c.online and L["Click to whisper. Right-click for more."] or L["Offline."], S.colour.dim)
    end
end

local function crafterMenu(row, c, spell)
    local anchor = row.frame
    local why = (not c.whisper) and L[TEXT.OFFLINE]:format(short(c.player)) or nil
    ns.UI.actionMenu(anchor, short(c.player), {
        { label = L["Whisper"], disabled = why ~= nil, tip = why, onClick = function() whisper(c.whisper) end },
        { label = L["Invite to group"], disabled = why ~= nil, tip = why, onClick = function() invite(c.whisper) end },
        { label = L["Request it…"], onClick = function() Tab.request(spell) end },
    })
end

local function crafterRow(c, spell)
    local status
    if c.cooldown then
        status = Professions.cooldownText(c.readyAt)
        if status == L[Professions.TEXT.READY] then
            status = S.hex.ok .. status .. "|r"
        end
    else
        status = c.online and (S.hex.ok .. L["online"] .. "|r") or dim(L["offline"])
    end

    local name = playerName(c.player)
    if bare(c.via) ~= bare(c.player) then
        name = name .. dim(" · " .. short(c.via))
    end

    local row
    row = {
        cells = { name, c.skill and tostring(c.skill) or "", status },
        tooltip = crafterTooltip(c, spell),
        onClick = function(_, button)
            if button == "RightButton" then
                crafterMenu(row, c, spell)
            elseif c.whisper then
                whisper(c.whisper)
            else
                say(L[TEXT.OFFLINE]:format(short(c.player)), false)
            end
        end,
    }

    return row
end

--- A cooldown's length: Blizzard states them in hours up to four days
--- (23, 47, 71, 95), so those are kept as hours.
local function lengthText(seconds)
    if seconds % 3600 == 0 and seconds <= 100 * 3600 then
        local n = math.floor(seconds / 3600)
        return n == 1 and L["1 hour"] or L["%d hours"]:format(n)
    end

    return ns.Time.span(seconds)
end

local function drawRecipeDetail(rv, model)
    local d = rv.detail
    local spell = state.spell
    local info = spell and Professions.recipe(spell)

    if not spell then
        d.empty:SetText(L[#model.rows == 0 and (state.search ~= "" or state.prof or state.online) and TEXT.NO_MATCH
            or (model.total == 0 and TEXT.NO_RECIPES or TEXT.PICK_RECIPE)])
        d.empty:Show()
        d.body:Hide()

        return
    end

    d.empty:Hide()
    d.body:Show()

    local name = info and info.name or L["Recipe %s"]:format(tostring(spell))
    d.title:SetText(name)

    local prof = info and info.prof
    local line = prof and L[Professions.name(prof) or "?"] or ""
    if info and info.cooldown then
        line = line .. dim("  ·  ") .. L["%s cooldown"]:format(lengthText(info.cooldown))
        if Professions.sharesCooldown(spell) then
            local every = SHARED[info.group] and L[SHARED[info.group]]
                or L["every %s shares it"]:format((L[Professions.cooldownLabel(info.group)]:lower():gsub("s$", "")))
            line = line .. dim(" (" .. every .. ")")
        end
    end
    d.line:SetText(line)

    local reagents = Professions.reagents(spell)
    local parts = {}
    for i, r in ipairs(reagents) do
        parts[i] = ("%d x %s"):format(r.qty, r.name or ("item " .. r.item))
    end
    d.reagents:SetText(#parts > 0 and L["Reagents: %s"]:format(table.concat(parts, ", "))
        or dim(L["Reagents: not seen yet. Press Refresh my professions, then open the profession window."]))

    -- The open requests for it.
    local asking = {}
    for _, v in ipairs(Professions.requests()) do
        if v.open and (v.recipe == spell or (info and info.item and v.item == info.item)) then
            asking[#asking + 1] = v
        end
    end
    d.asking = asking
    if #asking > 0 then
        local first = asking[1]
        d.askingText:SetText((#asking == 1 and L["%d open request for it, the newest from %s"]
            or L["%d open requests for it, the newest from %s"]):format(#asking, short(first.requester)))
        d.askingLine:Show()
    else
        d.askingText:SetText("")
        d.askingLine:Hide()
    end

    local rows = {}
    local people = Professions.crafters(spell)
    if #people == 0 then
        rows[1] = { cells = { dim(L[TEXT.NO_CRAFTERS]) } }
    end
    for _, c in ipairs(people) do
        rows[#rows + 1] = crafterRow(c, spell)
    end
    d.list:SetRows(rows)
end

local function drawRecipes(pane)
    local rv = pane.recipes
    local model = recipesModel()

    local rows = {}
    for _, r in ipairs(model.rows) do
        local people = r.online > 0 and (S.hex.ok .. r.online .. "|r" .. dim("/" .. r.players)) or dim("0/" .. r.players)
        rows[#rows + 1] = {
            cells = { r.name, profLabel(r.prof), people },
            selected = r.spell == state.spell,
            onClick = function()
                state.spell = r.spell
                redraw()
            end,
            tooltip = function(tip)
                -- What it makes, as the game shows it; the recipe's name
                -- for one that makes no item.
                if recipeTooltip(tip, r) then
                    addLine(tip, " ")
                else
                    tip:AddLine(r.name, 1, 1, 1)
                end
                addLine(tip, (r.players == 1 and L["%s. %d player can craft it, %d online."]
                    or L["%s. %d players can craft it, %d online."]):format(L[Professions.name(r.prof) or "?"], r.players,
                    r.online), S.colour.dim)
            end,
        }
    end
    if model.total > #model.rows then
        rows[#rows + 1] = { cells = { dim(L[TEXT.MORE]:format(model.total - #model.rows)) } }
    end
    rv.list:SetRows(rows)

    local s = state.status
    if s and GetTime() - s.at > (s.ok and SHOW_SAVED or SHOW_FAILED) then
        state.status = nil
        s = nil
    end
    if s and state.view == "recipes" then
        rv.count:SetText((s.ok and S.hex.ok or S.hex.olympus) .. L[s.text] .. "|r")
    elseif model.total == 0 then
        rv.count:SetText(L[state.search ~= "" and TEXT.NO_MATCH or TEXT.NO_RECIPES])
    else
        rv.count:SetText((model.total == 1 and L["%d recipe"] or L["%d recipes"]):format(model.total) .. " · "
            .. (model.online == 1 and L["%d crafter online"] or L["%d crafters online"]):format(model.online))
    end

    drawRecipeDetail(rv, model)
end

-- ---------------------------------------------------------------------
-- Requests
-- ---------------------------------------------------------------------

local function describe(v)
    return (v.qty > 1 and (v.qty .. "x ") or "") .. v.name
end

local function matchesFilter(v)
    if state.filter == "mine" then
        return v.account
    elseif state.filter == "make" then
        return v.open and v.canMake and not v.account
    end

    return v.open
end

local function requestTooltip(v)
    return function(tip)
        tip:AddLine(describe(v), 1, 1, 1)
        addLine(tip, L["Asked by %s · %s"]:format(short(v.requester), ns.UI.ago(v.created)), S.colour.dim)
        addLine(tip, (v.mats == "h" and L["Has the materials"] or L["Needs the materials"])
            .. (v.tip > 0 and (" · " .. L["tip %sg"]:format(tostring(v.tip))) or ""), S.colour.text)
        if v.note ~= "" then
            addLine(tip, v.note, S.colour.text)
        end
        if #v.claims > 0 then
            local names = {}
            for i, c in ipairs(v.claims) do
                names[i] = short(c.crafter)
            end
            addLine(tip, L["Will make it: %s."]:format(table.concat(names, ", ")), S.colour.ok)
        end
    end
end

local function requestModel()
    local key = state.filter

    return cached("requests", key, function()
        local all = Professions.requests()
        local rows = {}
        for _, v in ipairs(all) do
            if matchesFilter(v) then
                rows[#rows + 1] = v
            end
        end

        return { rows = rows, all = all, open = Professions.openCount(), toMake = Professions.forMe() }
    end)
end

local function claimRow(c, v)
    local who = playerName(c.crafter) .. (c.mine and dim(" " .. L["(you)"]) or "")
    local row = {
        cells = { who, ns.Time.fromNow(c.t) },
        onClick = function()
            if c.mine then
                return
            end
            local reach = Tab.reach(c.crafter)
            if reach then
                whisper(reach)
            else
                say(L[TEXT.OFFLINE]:format(short(c.crafter)), false)
            end
        end,
        tooltip = function(tip)
            tip:AddLine(playerName(c.crafter), 1, 1, 1)
            addLine(tip, c.mine and L["That's you."] or L["Click to whisper."], S.colour.dim)
        end,
    }

    return row
end

--- An online character to whisper for `name`'s player: the name itself
--- when online, else another character of the same player; nil when none
--- is.
function Tab.reach(name)
    local m = ns.Store.member(name)
    if m and m.online then
        return m.name
    end
    for _, c in ipairs(ns.Alts.charactersOf(name)) do
        local cm = ns.Store.member(c)
        if cm and cm.online then
            return cm.name
        end
    end

    return nil
end

local function actionState(v, ready)
    local a = {}
    if v.own then
        a.done = v.open and ready
        a.cancel = v.open and ready
    end
    if not v.own then
        a.claim = Professions.claimBlock(v)
        a.claimOk = a.claim == nil and ready
        a.withdraw = v.claimed and v.open
    end

    return a
end

local function drawRequestDetail(qv, model, ready, whyNot)
    local d = qv.detail
    local v
    for _, r in ipairs(model.all) do
        if r.rid == state.rid then
            v = r
        end
    end

    if not v then
        d.empty:SetText(L[TEXT.PICK_REQUEST])
        d.empty:Show()
        d.body:Hide()

        return
    end

    d.empty:Hide()
    d.body:Show()

    d.title:SetText(describe(v))
    d.pill:SetText(L[STATE_TEXT[v.state] or "?"])
    d.pill:SetColour(STATE_COLOUR[v.state] or "dim")

    d.line1:SetText(L["Asked by %s · %s"]:format(playerName(v.requester), ns.UI.ago(v.created)))
    d.line2:SetText((v.mats == "h" and L["Has the materials"] or L["Needs the materials"]) .. " · "
        .. (v.tip > 0 and L["tip %sg"]:format(tostring(v.tip)) or L["no tip"]))
    if v.open then
        d.line3:SetText(dim(L["Expires %s"]:format(ns.Time.fromNow(v.expires))))
    else
        d.line3:SetText(dim(L[STATE_TEXT[v.state] or "?"]))
    end
    d.note:SetText(v.note ~= "" and ('"' .. v.note .. '"') or "")

    local rows = {}
    if #v.claims == 0 then
        rows[1] = { cells = { dim(L[TEXT.NO_CLAIMS]) } }
    end
    for _, c in ipairs(v.claims) do
        rows[#rows + 1] = claimRow(c, v)
    end
    d.list:SetRows(rows)

    local a = actionState(v, ready)
    local function setup(b, shownIt, enabled, why)
        b:SetShown(shownIt)
        b:SetEnabled(enabled and true or false)
        b.tip = (not enabled) and (why or whyNot) or nil
    end

    setup(d.done, v.own, a.done, v.open and whyNot or Professions.TEXT.NOT_OPEN)
    setup(d.cancel, v.own, a.cancel, v.open and whyNot or Professions.TEXT.NOT_OPEN)
    local canWithdraw = (not v.own) and v.claimed and v.open
    setup(d.claim, (not v.own) and not v.claimed, a.claimOk, a.claim or whyNot)
    setup(d.withdraw, canWithdraw, canWithdraw and ready, whyNot)

    -- An alt of ours asked: only that character changes it.
    if v.account and not v.own then
        d.owner:SetText(dim(L["Asked by your %s. Only that character changes it."]:format(short(v.requester))))
        d.owner:Show()
    else
        d.owner:Hide()
    end

    d.whisper:SetShown(not v.own and not v.account)
    d.whisper.rid = v.rid
    d.whisper.requester = v.requester
end

local function drawStatus(label)
    local s = state.status
    if s and GetTime() - s.at > (s.ok and SHOW_SAVED or SHOW_FAILED) then
        state.status = nil
        s = nil
    end
    label:SetText(s and ((s.ok and S.hex.ok or S.hex.olympus) .. L[s.text] .. "|r") or "")
end

local function drawRequests(pane)
    local qv = pane.requests
    local model = requestModel()
    local ready, whyNot
    local readiness, why = Professions.readiness()
    ready = readiness == "ready"
    whyNot = ready and nil or why

    for _, b in ipairs(qv.filters) do
        S.setSelected(b, b.key == state.filter)
    end

    local rows = {}
    for _, v in ipairs(model.rows) do
        local colour = v.open and "" or S.hex.dim
        rows[#rows + 1] = {
            cells = {
                colour .. describe(v) .. (colour ~= "" and "|r" or ""),
                playerName(v.requester),
                v.tip > 0 and L["%sg"]:format(tostring(v.tip)) or dim("—"),
            },
            selected = v.rid == state.rid,
            onClick = function()
                state.rid = v.rid
                state.form = false
                redraw()
            end,
            tooltip = requestTooltip(v),
        }
    end
    if #rows == 0 then
        local text = TEXT.NO_OPEN
        if #model.all == 0 then
            text = TEXT.NO_REQUESTS
        elseif state.filter == "mine" then
            text = TEXT.NO_MINE
        elseif state.filter == "make" then
            text = TEXT.NO_MAKE
        end
        rows[1] = { cells = { dim(L[text]) } }
    end
    qv.list:SetRows(rows)

    -- New request: the five open at a time.
    local block = whyNot
    if not block and model.open >= ns.Config.limits.openRequests then
        block = TEXT.TOO_MANY
    end
    qv.new:SetEnabled(block == nil)
    qv.new.tip = block
    qv.new.block = block

    qv.notices:Sync()

    if state.form then
        qv.detail:Hide()
        qv.form:Show()
    else
        qv.form:Hide()
        qv.detail:Show()
        drawRequestDetail(qv, model, ready, whyNot)
        drawStatus(qv.detail.status)
    end

end

-- ---------------------------------------------------------------------
-- The New request form
-- ---------------------------------------------------------------------

local function formModel()
    local f = shown and shown.requests.form
    if not f then
        return { rows = {} }
    end

    local textIn = f.search:GetText() or ""
    local item = textIn:match("|Hitem:(%d+)")
    if item then
        item = tonumber(item)
        local rows = {}
        for _, spell in ipairs(Professions.recipesFor(item)) do
            local r = Professions.recipe(spell)
            rows[#rows + 1] = { spell = spell, item = item, prof = r.prof, name = r.name, crafters = #Professions.crafters(spell) }
        end
        if #rows == 0 then
            rows[1] = { item = item, name = Professions.itemName(item) or textIn:match("%[(.-)%]") or L["item %s"]:format(tostring(item)),
                crafters = 0 }
        end

        return { rows = rows }
    end

    if textIn == "" then
        return { rows = {} }
    end

    -- The whole catalogue searched once per text typed, not per redraw.
    return cached("form", textIn, function()
        local found = Professions.search(textIn, nil, RESULTS_ROWS)
        local ix = Professions.index()
        local rows = {}
        for _, r in ipairs(found) do
            rows[#rows + 1] = { spell = r.spell, item = r.item, prof = r.prof, name = r.name,
                crafters = #Professions.crafters(r.spell, ix) }
        end

        return { rows = rows, typed = true }
    end)
end

local function chosenText()
    local c = state.choice
    if not c then
        return L[TEXT.FORM_PICK]
    end

    return c.name .. (c.prof and dim(" · " .. L[Professions.name(c.prof) or ""]) or "")
end

local function drawForm(pane)
    local f = pane.requests.form
    local model = formModel()

    local rows = {}
    for _, r in ipairs(model.rows) do
        rows[#rows + 1] = {
            cells = { r.name, r.prof and profLabel(r.prof) or "", r.crafters > 0 and tostring(r.crafters) or dim("0") },
            selected = state.choice ~= nil and state.choice.spell == r.spell and state.choice.item == r.item,
            onClick = function()
                state.choice = { spell = r.spell, item = r.item, prof = r.prof, name = r.name }
                redraw()
            end,
            tooltip = function(tip)
                if not recipeTooltip(tip, r) then
                    tip:AddLine(r.name, 1, 1, 1)
                end
            end,
        }
    end
    if #rows == 0 then
        rows[1] = { cells = { dim(L[model.typed and TEXT.FORM_NONE or TEXT.FORM_PICK]) } }
    end
    f.results:SetRows(rows)

    f.chosen:SetText(chosenText())

    local block = pane.requests.new.block
    local choice = state.choice
    f.post:SetEnabled(choice ~= nil and block == nil)
    f.post.tip = block or (choice == nil and TEXT.FORM_PICK) or nil
    drawStatus(f.status)
end

local function parseWhole(textIn, default, min, max)
    textIn = (textIn or ""):match("^%s*(.-)%s*$")
    if textIn == "" then
        return default
    end
    local n = tonumber(textIn)
    if not n or n ~= math.floor(n) or n < min or n > max then
        return nil
    end

    return n
end

local function closeForm()
    state.form = false
    local f = shown and shown.requests.form
    if f then
        f.search:SetText("")
        f.qty:SetText("")
        f.tip:SetText("")
        f.note:SetText("")
    end
    state.mats, state.choice = false, nil
    if f then
        f.mats:Sync()
    end
end

local function post()
    local f = shown and shown.requests.form
    if not f then
        return
    end

    local c = state.choice
    if not c then
        return say(TEXT.FORM_PICK, false)
    end
    local qty = parseWhole(f.qty:GetText(), 1, 1, ns.Config.limits.qty)
    if not qty then
        return say(Professions.TEXT.BAD_QTY, false)
    end
    local tip = parseWhole(f.tip:GetText(), 0, 0, ns.Config.limits.tip)
    if not tip then
        return say(Professions.TEXT.BAD_TIP, false)
    end

    local ok, why, rid = Professions.post({
        recipe = c.spell, item = c.item, prof = c.prof, qty = qty, tip = tip,
        mats = state.mats and "h" or "n", note = f.note:GetText() or "",
    })
    forget()
    if not ok then
        return say(why or L["That couldn't be posted."], false)
    end

    closeForm()
    state.view, state.filter, state.rid = "requests", "mine", rid
    say(TEXT.POSTED, true)
end

--- Open the form (Requests view), with a recipe picked if given.
function Tab.request(spell)
    local info = spell and Professions.recipe(spell)
    state.view = "requests"
    state.form = true
    state.choice = info and { spell = spell, item = info.item, prof = info.prof, name = info.name } or nil
    local f = shown and shown.requests.form
    if f then
        f.search:SetText("")
    end
    forget()
    redraw()
end

-- ---------------------------------------------------------------------
-- The pill, the foot
-- ---------------------------------------------------------------------

local function pillTooltip(self)
    local tip = self.tip
    if not tip then
        return
    end

    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    for i, line in ipairs(tip) do
        if i == 1 then
            GameTooltip:AddLine(line, 1, 1, 1, true)
        else
            addLine(GameTooltip, line, S.colour.dim, true)
        end
    end
    GameTooltip:Show()
end

local function drawPill(pane)
    local pill = pane.pill
    local mine = Professions.forMe()
    if #mine == 0 then
        pill:Hide()
        pill.tip = nil

        return
    end

    pill.label:SetWidth(0)
    pill:SetText(L["%d to make"]:format(#mine))
    pill:SetColour("gold")
    local tip = { (#mine == 1 and L["%d open request you can make"] or L["%d open requests you can make"]):format(#mine) }
    for i, v in ipairs(mine) do
        if i > 6 then
            tip[#tip + 1] = L["and %d more"]:format(#mine - 6)
            break
        end
        tip[#tip + 1] = L["%s, from %s"]:format(describe(v), short(v.requester))
    end
    pill.tip = tip
    pill:Show()
end

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

local function layout(pane)
    local leftW = leftWidth(pane:GetWidth())
    for _, v in ipairs({ pane.recipes, pane.requests }) do
        if v.leftW ~= leftW then
            v.leftW = leftW
            v.list.frame:SetWidth(leftW)
            v.detail:ClearAllPoints()
            v.detail:SetPoint("TOPLEFT", v, "TOPLEFT", leftW + GAP, LIST_Y)
            v.detail:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, v.footer)
            if v.form then
                v.form:ClearAllPoints()
                v.form:SetPoint("TOPLEFT", v, "TOPLEFT", leftW + GAP, LIST_Y)
                v.form:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, v.footer)
            end
        end
    end
end

local function showMessage(pane, textIn)
    for _, b in ipairs(pane.views) do
        b:Hide()
    end
    pane.recipes:Hide()
    pane.requests:Hide()
    if pane.refreshMine then pane.refreshMine:Hide() end
    pane.message:SetText(textIn)
    pane.message:Show()
end

refresh = function(pane)
    shown = pane
    layout(pane)

    if not ns.myGuild() then
        pane.pill:Hide()

        return showMessage(pane, L[TEXT.NOT_IN_GUILD])
    end

    pane.message:Hide()
    if pane.refreshMine then pane.refreshMine:Show() end
    for _, b in ipairs(pane.views) do
        S.setSelected(b, b.key == state.view)
        b:Show()
    end
    drawPill(pane)

    if state.view == "requests" then
        pane.recipes:Hide()
        pane.requests:Show()
        drawRequests(pane)
        if state.form then
            drawForm(pane)
        end
    else
        pane.requests:Hide()
        pane.recipes:Show()
        drawRecipes(pane)
    end

    local readiness = Professions.readiness()
    pane.recipes.asking:SetShown(readiness == "asking")
end

local function buildProfMenu()
    return function(anchor)
        local items = { { label = L[TEXT.ALL_PROFS], onClick = function() Tab.setProf(nil) end } }
        for _, p in ipairs(Professions.list()) do
            items[#items + 1] = { label = L[p.name], onClick = function() Tab.setProf(p.prof) end }
        end
        ns.UI.actionMenu(anchor, L["Profession"], items)
    end
end

local function newDetail(parent)
    local d = S.card(parent, nil)
    d.empty = S.text(d, "", true, "GameFontHighlight")
    d.empty:SetPoint("LEFT", d, "LEFT", 16, 20)
    d.empty:SetPoint("RIGHT", d, "RIGHT", -16, 20)
    d.empty:SetJustifyH("CENTER")
    d.body = CreateFrame("Frame", nil, d)
    d.body:SetAllPoints(d)

    return d
end

local function buildRecipes(pane)
    local rv = CreateFrame("Frame", nil, pane)
    rv:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, BODY_Y)
    rv:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.recipes = rv
    rv.footer = 0

    rv.search = S.editBox(rv, 160, FILTER_H, L["Recipe or item"])
    rv.search:SetPoint("TOPLEFT", rv, "TOPLEFT", 0, 0)
    -- The filter takes the text at once; the list follows once typing
    -- pauses (an emptied box at once). Its key is part of the model's
    -- cache key, so nothing else needs forgetting.
    rv.search:SetScript("OnTextChanged", function(self)
        state.search = self:GetText() or ""
        Tab.typed(state.search == "")
    end)

    rv.profButton = S.button(rv, L[TEXT.ALL_PROFS], 150, FILTER_H)
    rv.profButton:SetPoint("TOPLEFT", rv, "TOPLEFT", 166, 0)
    rv.profButton:SetScript("OnClick", function(self)
        buildProfMenu()(self)
    end)

    rv.onlineBox = S.checkbox(rv, L["Online only"],
        function() return state.online end,
        function(v) state.online = v end,
        function()
            forget()
            redraw()
        end)
    rv.onlineBox:SetPoint("TOPLEFT", rv, "TOPLEFT", 322, 1)

    rv.list = ns.UI.newList(rv)
    rv.list.frame:SetPoint("TOPLEFT", rv, "TOPLEFT", 0, LIST_Y)
    rv.list.frame:SetPoint("BOTTOMLEFT", rv, "BOTTOMLEFT", 0, FOOT_H)
    rv.list.frame:SetWidth(LEFT_MIN)
    rv.list:SetColumns(Tab.COLUMNS.recipes)

    rv.count = S.text(rv, "", true)
    rv.count:SetPoint("BOTTOMLEFT", rv, "BOTTOMLEFT", 2, 4)
    rv.count:SetWordWrap(false)
    rv.count:SetWidth(LEFT_MIN)

    rv.asking = S.text(rv, L[TEXT.ASKING], true)
    rv.asking:SetPoint("BOTTOMRIGHT", rv, "BOTTOMRIGHT", -2, 4)
    rv.asking:Hide()

    local d = newDetail(rv)
    rv.detail = d
    local b = d.body

    d.title = S.text(b, "", false, "GameFontNormal")
    d.title:SetTextColor(unpack(S.colour.gold))
    d.title:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -12)
    d.title:SetPoint("TOPRIGHT", b, "TOPRIGHT", -104, -12)
    d.title:SetWordWrap(false)

    -- Over the title: the crafted item's tooltip on hover, and a
    -- shift-click puts its link in the chat line (1.3.6).
    -- (A plain frame taking the mouse, not a button: nothing to press.)
    d.titleHover = CreateFrame("Frame", nil, b)
    d.titleHover:EnableMouse(true)
    d.titleHover:SetPoint("TOPLEFT", d.title, "TOPLEFT", 0, 2)
    d.titleHover:SetPoint("BOTTOMRIGHT", d.title, "BOTTOMRIGHT", 0, -2)
    d.titleHover:SetScript("OnEnter", function(self)
        local info = state.spell and Professions.recipe(state.spell)
        if not info then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        if recipeTooltip(GameTooltip, info) then
            GameTooltip:Show()
        else
            GameTooltip:Hide()
        end
    end)
    d.titleHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    d.titleHover:SetScript("OnMouseUp", function()
        local info = state.spell and Professions.recipe(state.spell)
        if not (info and info.item and IsShiftKeyDown and IsShiftKeyDown()) then
            return
        end
        local link = GetItemInfo and select(2, GetItemInfo(info.item))
        if link and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
        end
    end)

    d.request = tipButton(b, L["Request it"], 88, "primary")
    d.request:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -8)
    d.request:SetScript("OnClick", function()
        Tab.request(state.spell)
    end)

    d.line = S.text(b, "", true)
    d.line:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -34)
    d.line:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -34)
    d.line:SetWordWrap(false)

    d.reagents = S.text(b, "", false)
    d.reagents:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -52)
    d.reagents:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -52)
    d.reagents:SetHeight(26)
    d.reagents:SetWordWrap(true)
    d.reagents:SetJustifyV("TOP")
    if d.reagents.SetMaxLines then
        d.reagents:SetMaxLines(2)
    end

    d.askingLine = CreateFrame("Button", nil, b)
    d.askingLine:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -82)
    d.askingLine:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -82)
    d.askingLine:SetHeight(16)
    d.askingText = S.text(d.askingLine, "", false)
    d.askingText:SetPoint("LEFT", d.askingLine, "LEFT", 0, 0)
    d.askingText:SetPoint("RIGHT", d.askingLine, "RIGHT", 0, 0)
    d.askingText:SetWordWrap(false)
    d.askingText:SetTextColor(unpack(S.colour.gold))
    d.askingLine:SetScript("OnClick", function()
        local first = d.asking and d.asking[1]
        if first then
            state.view, state.filter, state.rid, state.form = "requests", "open", first.rid, false
            redraw()
        end
    end)
    d.askingLine:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Show the requests"], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d.askingLine:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.askingLine:Hide()

    d.header = S.text(b, S.caps(L["Who can craft it"]), false, "GameFontNormalSmall")
    d.header:SetTextColor(unpack(S.colour.gold))
    d.header:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -104)

    d.list = ns.UI.newList(b)
    d.list.frame:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -120)
    d.list.frame:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 26)
    d.list:SetColumns(Tab.COLUMNS.crafters)

    d.hint = S.text(b, L[TEXT.WHISPER_HINT], true)
    d.hint:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 8)
    d.hint:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 8)
    d.hint:SetWordWrap(false)
end

local function buildRequests(pane)
    local qv = CreateFrame("Frame", nil, pane)
    qv:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, BODY_Y)
    qv:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.requests = qv
    -- The option's row runs the pane's width under the list and the detail.
    qv.footer = FOOT_H + 6

    qv.filters = {}
    local x = 0
    for i, f in ipairs(FILTERS) do
        local b = S.button(qv, L[f.label], f.w, FILTER_H)
        b:SetPoint("TOPLEFT", qv, "TOPLEFT", x, 0)
        b.key = f.key
        b:SetScript("OnClick", function(self)
            state.filter = self.key
            forget()
            redraw()
        end)
        qv.filters[i] = b
        x = x + f.w + VIEW_GAP
    end

    qv.new = tipButton(qv, L["New request"], 104, "primary")
    qv.new:SetPoint("TOPRIGHT", qv, "TOPRIGHT", 0, 0)
    qv.new:SetScript("OnClick", function(self)
        if self.block then
            return say(self.block, false)
        end
        Tab.request(nil)
    end)

    qv.list = ns.UI.newList(qv)
    qv.list.frame:SetPoint("TOPLEFT", qv, "TOPLEFT", 0, LIST_Y)
    qv.list.frame:SetPoint("BOTTOMLEFT", qv, "BOTTOMLEFT", 0, FOOT_H + 6)
    qv.list.frame:SetWidth(LEFT_MIN)
    qv.list:SetColumns(Tab.COLUMNS.requests)

    qv.notices = S.checkbox(qv, L[TEXT.NOTICES],
        function() return Professions.noticesOn() end,
        function(v)
            if v then
                ns.settings.craftNotices = nil
            else
                ns.settings.craftNotices = false
            end
        end)
    qv.notices:SetPoint("BOTTOMLEFT", qv, "BOTTOMLEFT", 0, 0)

    local d = newDetail(qv)
    qv.detail = d
    local b = d.body

    d.title = S.text(b, "", false, "GameFontNormal")
    d.title:SetTextColor(unpack(S.colour.gold))
    d.title:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -12)
    d.title:SetPoint("TOPRIGHT", b, "TOPRIGHT", -88, -12)
    d.title:SetWordWrap(false)

    d.pill = S.pill(b, L["Open"], "ok")
    d.pill:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -12)

    d.line1 = S.text(b, "", false)
    d.line1:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -34)
    d.line1:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -34)
    d.line1:SetWordWrap(false)

    d.line2 = S.text(b, "", false)
    d.line2:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -50)
    d.line2:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -50)
    d.line2:SetWordWrap(false)

    d.line3 = S.text(b, "", true)
    d.line3:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -66)
    d.line3:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -66)
    d.line3:SetWordWrap(false)

    d.note = S.text(b, "", false)
    d.note:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -84)
    d.note:SetPoint("TOPRIGHT", b, "TOPRIGHT", -10, -84)
    d.note:SetHeight(28)
    d.note:SetWordWrap(true)
    d.note:SetJustifyV("TOP")
    if d.note.SetMaxLines then
        d.note:SetMaxLines(2)
    end

    d.header = S.text(b, S.caps(L["Will make it"]), false, "GameFontNormalSmall")
    d.header:SetTextColor(unpack(S.colour.gold))
    d.header:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -118)

    d.list = ns.UI.newList(b)
    d.list.frame:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -134)
    d.list.frame:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 78)
    d.list:SetColumns(Tab.COLUMNS.claims)

    d.status = S.text(b, "", true)
    d.status:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 58)
    d.status:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 58)
    d.status:SetWordWrap(false)

    d.owner = S.text(b, "", true)
    d.owner:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 12)
    d.owner:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 12)
    d.owner:SetWordWrap(false)

    d.done = tipButton(b, L["Done"], 70, "primary")
    d.done:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 30)
    d.done:SetScript("OnClick", function()
        local ok, why = Professions.setState(state.rid, "d")
        forget()
        say(ok and TEXT.DONE_SAVED or why, ok)
    end)
    d.cancel = tipButton(b, L["Cancel request"], 110, "danger")
    d.cancel:SetPoint("LEFT", d.done, "RIGHT", 6, 0)
    d.cancel:SetScript("OnClick", function()
        local ok, why = Professions.setState(state.rid, "c")
        forget()
        say(ok and TEXT.CANCEL_SAVED or why, ok)
    end)

    d.claim = tipButton(b, L["I'll make it"], 96, "primary")
    d.claim:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 30)
    d.claim:SetScript("OnClick", function()
        local ok, why = Professions.claim(state.rid)
        forget()
        say(ok and TEXT.CLAIM_SAVED or why, ok)
    end)
    d.withdraw = tipButton(b, L["Take it back"], 96)
    d.withdraw:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 30)
    d.withdraw:SetScript("OnClick", function()
        local ok, why = Professions.withdraw(state.rid)
        forget()
        say(ok and TEXT.WITHDRAWN or why, ok)
    end)

    d.whisper = tipButton(b, L["Whisper"], 76)
    d.whisper:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 30)
    d.whisper:SetScript("OnClick", function(self)
        local reach = self.requester and Tab.reach(self.requester)
        if reach then
            whisper(reach)
        else
            say(L[TEXT.OFFLINE]:format(short(self.requester or "?")), false)
        end
    end)

    -- The form takes the detail's place.
    local f = S.card(qv, nil)
    qv.form = f
    f.heading = S.text(f, S.caps(L["New request"]), false, "GameFontNormalSmall")
    f.heading:SetTextColor(unpack(S.colour.gold))
    f.heading:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -12)

    f.search = S.editBox(f, 100, FILTER_H, L[TEXT.FORM_SEARCH])
    f.search:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -30)
    f.search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -30)
    -- A shift-clicked item (Insert, not typed) or an emptied box shows at
    -- once; typing once it pauses.
    f.search:SetScript("OnTextChanged", function(self, userInput)
        Tab.typed(not userInput or (self:GetText() or "") == "")
    end)

    f.results = ns.UI.newList(f)
    f.results.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -58)
    f.results.frame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -58)
    f.results.frame:SetHeight(RESULTS_ROWS * S.ROW_HEIGHT + S.LIST_INSET)
    f.results:SetColumns(Tab.COLUMNS.results)

    f.chosen = S.text(f, "", false)
    f.chosen:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -58 - RESULTS_ROWS * S.ROW_HEIGHT - S.LIST_INSET - 8)
    f.chosen:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -58 - RESULTS_ROWS * S.ROW_HEIGHT - S.LIST_INSET - 8)
    f.chosen:SetWordWrap(false)

    local rowY = -58 - RESULTS_ROWS * S.ROW_HEIGHT - S.LIST_INSET - 30
    f.qtyLabel = S.text(f, L["How many"], false)
    f.qtyLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 10, rowY - 5)
    f.qty = S.editBox(f, 44, FILTER_H, "1")
    f.qty:SetPoint("TOPLEFT", f, "TOPLEFT", 66, rowY)
    f.qty:SetMaxLetters(3)

    f.tipLabel = S.text(f, L["Tip, gold"], false)
    f.tipLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 124, rowY - 5)
    f.tip = S.editBox(f, 64, FILTER_H, "0")
    f.tip:SetPoint("TOPLEFT", f, "TOPLEFT", 184, rowY)
    f.tip:SetMaxLetters(6)

    f.mats = S.checkbox(f, L["I have the materials"], function() return state.mats end, function(v) state.mats = v end)
    f.mats:SetPoint("TOPLEFT", f, "TOPLEFT", 6, rowY - 26)

    f.note = S.editBox(f, 100, FILTER_H, L["A note, up to 60 characters"])
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 10, rowY - 54)
    f.note:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, rowY - 54)
    f.note:SetMaxLetters(60)

    f.status = S.text(f, "", true)
    f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 38)
    f.status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 38)
    f.status:SetWordWrap(false)

    f.post = tipButton(f, L["Post request"], 104, "primary")
    f.post:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
    f.post:SetScript("OnClick", post)

    f.close = tipButton(f, L["Close"], 70)
    f.close:SetPoint("LEFT", f.post, "RIGHT", 6, 0)
    f.close:SetScript("OnClick", function()
        closeForm()
        redraw()
    end)

    f:Hide()
end

-- Shift-click on an item while the form's search box has the focus puts
-- its link in the box. Hooked once, when the tab is built (the client's
-- own function is there by then).
local hooked = false
local function installHook()
    if hooked or not hooksecurefunc then
        return
    end
    hooked = true

    local function insert(link)
        local f = shown and shown.requests and shown.requests.form
        if f and f.search:IsVisible() and f.search:HasFocus() and type(link) == "string" then
            f.search:Insert(link)
        end
    end
    if ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", insert)
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", insert)
    end
end

local function build(pane)
    shown = pane
    installHook()

    pane.views = {}
    for i, v in ipairs(VIEWS) do
        local b = S.button(pane, L[v.label], VIEW_W, VIEW_H)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", (i - 1) * (VIEW_W + VIEW_GAP), 0)
        b.key = v.key
        b:SetScript("OnClick", function(self)
            Tab.setView(self.key)
        end)
        pane.views[i] = b
    end

    -- Explicit, opt-in recipe snapshot: no background scan of tradeskills.
    pane.refreshMine = tipButton(pane, L["Refresh my professions"], 183, "primary")
    pane.refreshMine:SetPoint("TOPLEFT", pane, "TOPLEFT", 169, 0)
    pane.refreshMine.tip = ns.Lkey("Starts a 4-minute manual refresh. Open each of your own profession windows. Already shared recipes stay searchable while their crafters are offline.")
    pane.refreshMine:SetScript("OnClick", function()
        Professions.refreshMine()
    end)

    pane.pill = S.pill(pane, "", "gold")
    pane.pill:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -3)
    pane.pill:EnableMouse(true)
    pane.pill:SetScript("OnEnter", pillTooltip)
    pane.pill:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pane.pill:Hide()

    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()

    buildRecipes(pane)
    buildRequests(pane)
    pane.requests:Hide()

    pane:SetScript("OnSizeChanged", function(self)
        layout(self)
    end)
end

-- Something changed: worked out again, and drawn again if on screen.
ns.onChange(function()
    forget()
    if ns.UI.currentTab() == "professions" then
        redraw()
    end
end)

-- The item names the client was asked for come later, often hundreds at
-- once after a search: only those (any other item load changes nothing
-- here), gathered into one pass (KEEPING IT CHEAP). Without a way to ask
-- (Professions.asks), no arrival can be told apart, so all count.
local itemQueued = false
local function itemArrived(id)
    if Professions.asks() and not Professions.arrived(id) then
        return
    end
    if ns.UI.currentTab() ~= "professions" then
        if next(cache) then forget() end
        return
    end
    if itemQueued then
        return
    end

    itemQueued = true
    ns.Performance.after("Timer TabProfessions:1543", ITEM_WAIT, function()
        itemQueued = false
        forget()
        if ns.UI.currentTab() == "professions" then
            redraw()
        end
    end)
end
ns.onIfExists("GET_ITEM_INFO_RECEIVED", itemArrived)
ns.onIfExists("ITEM_DATA_LOAD_RESULT", itemArrived)

-- A search box's redraw, once typing pauses (now: at once).
local typedStamp = 0
function Tab.typed(now)
    typedStamp = typedStamp + 1
    if now then
        redraw()

        return
    end

    local mine = typedStamp
    ns.Performance.after("Timer TabProfessions:1565", TYPE_WAIT, function()
        if mine == typedStamp then
            redraw()
        end
    end)
end

-- ---------------------------------------------------------------------
-- For the slash commands, other tabs and the tests
-- ---------------------------------------------------------------------

function Tab.view()
    return state.view
end

--- "recipes" or "requests".
function Tab.setView(key)
    if key ~= "recipes" and key ~= "requests" then
        return
    end

    state.view = key
    state.form = false
    redraw()
end

function Tab.setProf(prof)
    state.prof = prof
    forget()
    if shown then
        shown.recipes.profButton:SetText(L[prof and (Professions.name(prof) or "?") or TEXT.ALL_PROFS])
    end
    redraw()
end

function Tab.prof()
    return state.prof
end

--- Pick a recipe in Recipes (nil: none).
function Tab.select(spell)
    state.spell = spell
    redraw()
end

function Tab.selected()
    return state.spell
end

--- Pick a request in Requests (nil: none).
function Tab.selectRequest(rid)
    state.rid = rid
    state.form = false
    redraw()
end

function Tab.pickedRequest()
    return state.rid
end

function Tab.filter()
    return state.filter
end

function Tab.setFilter(key)
    for _, f in ipairs(FILTERS) do
        if f.key == key then
            state.filter = key
            forget()
            redraw()
        end
    end
end

function Tab.formOpen()
    return state.form
end

function Tab.status()
    return state.status
end

function Tab.clearStatus()
    state.status = nil
end

Tab.build, Tab.refresh = build, function(pane) return refresh(pane) end
Tab.forget = forget

-- Everyone's tab: no shown(). Kept in Tab.tab for the tests.
Tab.tab = {
    id      = "professions",
    label   = ns.Lkey("Professions"),
    short   = "prof",
    group   = "guild",
    icon    = "Interface\\Icons\\Trade_Engineering",
    order   = 5,
    build   = build,
    refresh = refresh,
}
ns.UI.registerTab(Tab.tab)
