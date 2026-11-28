--[=[---------------------------------------------------------------------
  TabSettings — the Settings tab (design/2.0.1.md §10): every option
  that belongs to this computer, in one place, open to every member
  (in a guild or not). It is the last entry in the sidebar, on its own
  below the groups. /fg settings (or options) opens it.

  WHAT IS HERE

    Language         shown only once LANGUAGES below has more than one
                     entry (Locales/Locale.lua, ADDING A LANGUAGE). Tabs
                     drawn after a change follow it; a /reload applies
                     it everywhere.
    Raid alerts      Full, Chat only or Off, and how many minutes
                     before the start the first one comes.
    Call to Arms     the button, the alerts, the automatic map pin.
    Chat lines       craft requests, the Group Finder and the BG Finder
                     (the Professions, Group Finder and BG Finder tabs
                     have a copy of each box: the same setting).
    Excommunication  hiding the guild's excommunicated players.
    Minimap          the minimap button.

  Guild Manager keeps the guild-wide settings only, the officers'. What
  is here changes nothing for anyone else. Headings group the options
  and the page scrolls when they outgrow the pane (the skin's flat bar).

  ADDING A SECTION (Layers, Guild Bank)

    ns.Settings.section(id, title, order, build)

  adds a section under its own heading. id is its key (a second call
  with the same id is ignored and returns false); sections go by order,
  then id (the built-in ones are 1 to 50: later ones take 60 and up).
  The title is drawn as L[title]: register it as ns.Lkey("Title") and
  give it a Polish entry (Locales/pl/Polski.lua).
  build(sec) runs the first time the tab is built (at once if it has
  been), and again on new widgets when the language changes, so keep
  only references to what it makes, nothing it adds up. A section that fails is reported the way the client reports
  any error, and the others carry on. sec is made of:

    sec.content                       the parent for anything you create
    sec.checkbox(label, get, set, onChange, tip)
                                      a skinned checkbox, one row; get()
                                      says if it is ticked, set(bool) is
                                      called on a click, then onChange();
                                      tip: { title = ..., lines = { ... } },
                                      the tooltip (optional)
    sec.hint(text, tip)               a dim line under the row above,
                                      indented to its label; text may be a
                                      function, read on every refresh; tip,
                                      as for a checkbox (lines may be a
                                      function), makes it a tooltip.
                                      Returns a frame, .text its fontstring
    sec.choice(label, hint, options, get, set, enabled)
                                      a row of buttons for one of several
                                      values: options = { { key, label,
                                      width, title, lines } ... }, get()
                                      the chosen key, set(key) on a click,
                                      enabled() (optional) false greys
                                      the buttons. Returns { row, buttons,
                                      label, hint }
    sec.place(region, height, x, wide, sync)
                                      anything else you made on
                                      sec.content: put on the next line at
                                      x (default 0), height tall; wide
                                      runs it to the right edge; sync() is
                                      called on every refresh

  Items go down the page in the order they are added. Read your setting
  where you act on it, so a click has nobody to tell; the page redraws
  on every UI.refresh while it is on screen (ns.notify).

  The widgets are pane.widgets, for the tests (the built-in sections'
  by name; W.sections[id] is each section's heading and items).
-----------------------------------------------------------------------]=]

local _, ns = ...

local L  = ns.L
local S  = ns.Skin
local UI = ns.UI

local Settings = {}
ns.Settings = Settings

local ROW_H  = 24      -- a checkbox's frame is 24 high
local LINE_H = 15      -- one line of small text
local HEAD_H = 24      -- a heading and its rule
local GAP    = 12      -- above each section
local BTN_H  = 22      -- a button row's buttons
local LABEL_W = 150    -- a button row's label, before its buttons

local ALERT_MODES = {
    { key = "full", label = ns.Lkey("Full"),      width = 52,
      tip = ns.Lkey("A line in chat, a raid warning with its sound, the game's icon flashing, and a popup (after the fight, if you're in one) that opens Raid Signups.") },
    { key = "chat", label = ns.Lkey("Chat only"), width = 76, tip = ns.Lkey("The line in chat, and nothing else.") },
    { key = "off",  label = ns.Lkey("Off"),       width = 52, tip = ns.Lkey("No raid alerts on this computer.") },
}
local ALERT_LEADS  = { 30, 15, 10, 5 }
local DEFAULT_LEAD = 15
local LEAD_W       = 36
local ALERTS_FOR   = ns.Lkey("For raids you're signed up for (coming, tentative or late) or in the lineup of, on whichever of your characters you're on, and once for all of them. This computer only.")


-- The languages to choose from (Locales/Locale.lua, settings.language).
-- With only one, the Language section is not shown.
local LANGUAGES = {
    { key = "pl", label = "Polski (bez polskich liter)", width = 190,
      tip = ns.Lkey("The addon in Polish, whatever the client's language.") },
}

-- Keys (ns.Lkey), translated where they are drawn (L[...]).

local INTRO = ns.Lkey("These options are for this computer only: nothing here changes what anyone else sees.")

local W = {}            -- the widgets, made once by build()
local defs   = {}       -- the sections added: { id, title, order, build, built, items, heading }
local byId   = {}
local refresh           -- assigned below; the controls call it

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

--- Grey out a control, label included: a checkbox's label is our own
--- fontstring and does not dim with the box.
local function enable(control, on)
    on = on and true or false

    -- SetEnabled first: the skin's buttons dim their label on it.
    if control.SetEnabled then
        control:SetEnabled(on)
    elseif on then
        control:Enable()
    else
        control:Disable()
    end

    if control.text then
        control.text:SetTextColor(unpack(on and S.colour.text or S.colour.dim))
    end
end

--- A tooltip on hover: a title, then wrapped lines (a function of
--- nothing returning them is read at each hover).
local function tooltip(frame, title, lines)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        for _, line in ipairs(type(lines) == "function" and lines() or lines) do
            GameTooltip:AddLine(line, S.colour.text[1], S.colour.text[2], S.colour.text[3], true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

--- The same on a skinned button, hooked rather than set: S.button
--- paints its hover look in its own OnEnter and OnLeave.
local function buttonTip(button, title, lines)
    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        for _, line in ipairs(lines) do
            GameTooltip:AddLine(line, S.colour.text[1], S.colour.text[2], S.colour.text[3], true)
        end
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- ---------------------------------------------------------------------
-- Sections
-- ---------------------------------------------------------------------

--- The sections in page order: by order, then id.
local function sorted()
    local list = {}
    for _, d in ipairs(defs) do
        list[#list + 1] = d
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end

        return a.id < b.id
    end)

    return list
end

--- What build(sec) is given: the ways to add a row to the section.
local function newSec(d)
    local sec = { content = W.content }

    function sec.place(region, height, x, wide, sync)
        d.items[#d.items + 1] = { region = region, height = height, x = x or 0, wide = wide, sync = sync }

        return region
    end

    function sec.checkbox(label, get, set, onChange, tip)
        local box = S.checkbox(W.content, label, get, set, onChange)
        if tip then
            tooltip(box, tip.title or label, tip.lines)
        end

        return sec.place(box, ROW_H, 0, false, function() box:Sync() end)
    end

    function sec.hint(text, tip)
        local frame = CreateFrame("Frame", nil, W.content)
        frame:SetHeight(LINE_H)
        frame.text = S.text(frame, type(text) == "string" and text or "", true)
        frame.text:SetPoint("LEFT", frame, "LEFT", 0, 0)
        frame.text:SetWordWrap(false)
        if tip then
            -- A frame, not just text: a fontstring takes no mouse.
            frame:EnableMouse(true)
            tooltip(frame, tip.title, tip.lines)
        end

        return sec.place(frame, LINE_H + 2, 30, true, function()
            if type(text) == "function" then
                frame.text:SetText(text())
            end
        end)
    end

    function sec.choice(label, hint, options, get, set, enabled)
        local row = CreateFrame("Frame", nil, W.content)
        row:SetHeight(BTN_H + 6)

        local buttons = {}
        for i, o in ipairs(options) do
            local b = S.button(W.content, o.label, o.width, BTN_H)
            b.key = o.key
            -- The widths hold the English labels; a longer translation
            -- widens its button rather than spill out.
            local need = math.ceil((tonumber(b.label:GetStringWidth()) or 0) + 12)
            if need > (o.width or 0) then
                b:SetWidth(need)
            end
            b:SetScript("OnClick", function(self)
                set(self.key)
                refresh()
            end)
            if o.lines then
                buttonTip(b, o.title or o.label, o.lines)
            end
            buttons[i] = b
        end

        buttons[1]:SetPoint("LEFT", row, "LEFT", LABEL_W, 0)
        for i = 2, #buttons do
            buttons[i]:SetPoint("LEFT", buttons[i - 1], "RIGHT", 6, 0)
        end

        local text = S.text(W.content, label, false, "GameFontHighlight")
        text:SetPoint("LEFT", row, "LEFT", 0, 0)
        text:SetWidth(LABEL_W - 8)
        text:SetWordWrap(false)

        local after = S.text(W.content, hint, true)
        after:SetPoint("LEFT", buttons[#buttons], "RIGHT", 8, 0)
        after:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        after:SetWordWrap(false)

        sec.place(row, BTN_H + 6, 0, true, function()
            local chosen = get()
            local on = enabled == nil or enabled()
            for _, b in ipairs(buttons) do
                enable(b, on)
                S.setSelected(b, b.key == chosen)
            end
        end)
        -- Made on the content beside the row, not in it: hidden with it
        -- on a rebuild.
        d.items[#d.items].parts = { text, after, unpack(buttons) }

        return { row = row, buttons = buttons, label = text, hint = after }
    end

    return sec
end

--- Run a section's build; a failure is the client's to report and the
--- other sections carry on.
local function buildSection(d)
    if d.built or not W.content then
        return
    end
    d.built = true

    d.heading = S.heading(W.content, L[d.title], 13)
    d.rule = S.rule(W.content)
    d.rule:SetPoint("TOPLEFT", d.heading, "BOTTOMLEFT", 0, -4)
    d.rule:SetPoint("RIGHT", W.content, "RIGHT", -4, 0)
    W.sections[d.id] = d

    local sec = newSec(d)
    local handler = geterrorhandler and geterrorhandler()
    if handler then
        -- (A closure: 5.1's xpcall passes no arguments to the function.)
        xpcall(function() d.build(sec) end, handler)
    else
        -- Outside the client (tests): unprotected, so it fails loudly.
        d.build(sec)
    end
end

--- Every section drawn again, in the language now set: the widgets on
--- the page are hidden for good (a frame cannot be freed) and each
--- section's build runs afresh, so the words this tab looked up when it
--- was built are looked up again.
local function rebuild()
    if not W.content then
        return
    end

    W.intro:Hide()
    for _, d in ipairs(defs) do
        if d.built then
            d.heading:Hide()
            d.rule:Hide()
            for _, item in ipairs(d.items) do
                item.region:Hide()
                for _, part in ipairs(item.parts or {}) do
                    part:Hide()
                end
            end
        end
        d.built, d.items = false, {}
    end

    W.intro = S.text(W.content, L[INTRO], true)
    W.intro:SetWordWrap(false)
    for _, d in ipairs(sorted()) do
        buildSection(d)
    end
end

--- Add a section (ADDING A SECTION, above). False if the id is taken.
function Settings.section(id, title, order, build)
    assert(type(id) == "string" and id ~= "", "Settings.section needs an id")
    assert(type(title) == "string", "Settings.section needs a title")
    assert(type(order) == "number", "Settings.section needs an order")
    assert(type(build) == "function", "Settings.section needs a build function")

    if byId[id] then
        return false
    end

    local d = { id = id, title = title, order = order, build = build, items = {}, built = false }
    byId[id] = d
    defs[#defs + 1] = d

    -- The tab is already built: this section joins the page now.
    if W.content then
        buildSection(d)
        refresh()
    end

    return true
end

--- The ids of the sections, in page order.
function Settings.sections()
    local out = {}
    for _, d in ipairs(sorted()) do
        out[#out + 1] = d.id
    end

    return out
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

refresh = function()
    local content = W.content
    if not content then
        return
    end

    -- Everything is placed top-down on each refresh. A wide one runs to
    -- the right edge from its own top (TOPRIGHT, not RIGHT: the right
    -- edge's midpoint is the content's, half the page down).
    local y = 0
    local function place(region, x, height, wide)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        if wide then
            region:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -y)
        end
        y = y + height
    end

    place(W.intro, 0, LINE_H + 2, true)

    for _, d in ipairs(sorted()) do
        if d.built then
            y = y + GAP
            place(d.heading, 0, HEAD_H)
            for _, item in ipairs(d.items) do
                place(item.region, item.x, item.height, item.wide)
                if item.sync then
                    item.sync()
                end
            end
        end
    end

    content:SetHeight(y + 8)
    W.bar:Sync()
end

-- ---------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------

local function buildScroll(pane)
    local scroll = CreateFrame("ScrollFrame", nil, pane)
    scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -(S.SCROLL_BAR_W + 6), 0)
    scroll.offset = 0

    -- A scroll child has no width of its own: it follows the scroll
    -- frame's, so the full-width lines resize with the window.
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(math.max(1, tonumber(scroll:GetWidth()) or 1), 1)
    scroll:SetScrollChild(content)
    scroll.child = content

    local bar = S.scrollBar(pane, scroll)
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)

    W.scroll, W.content, W.bar = scroll, content, bar

    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        S.scrollTo(scroll, S.scrollOffset(scroll) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    scroll:SetScript("OnSizeChanged", function(_, width)
        content:SetWidth(math.max(1, tonumber(width) or 1))
        bar:Sync()
    end)
end

-- The built-in sections. Each setting is read where it is acted on
-- (RaidAlert on every look, CallToArms on every call, Excom on every
-- chat line), so a click has nobody to tell.

-- Read by ns.L on every lookup (Locales/Locale.lua): what is drawn from
-- now on follows it. This tab is built again at once (rebuild), the tab
-- on screen redraws (ns.notify); what other tabs drew before keeps its
-- words until they redraw, or a /reload.
local function alertMode()
    if ns.RaidAlert and ns.RaidAlert.mode then
        return ns.RaidAlert.mode()
    end

    local v = ns.settings.raidAlerts

    return (v == "chat" or v == "off") and v or "full"
end

local function alertLead()
    if ns.RaidAlert and ns.RaidAlert.lead then
        return ns.RaidAlert.lead()
    end

    local v = tonumber(ns.settings.raidAlertLead)
    for _, minutes in ipairs(ALERT_LEADS) do
        if v == minutes then
            return v
        end
    end

    return DEFAULT_LEAD
end


local function language(sec)
    local reload = L["Tabs drawn after the change follow it; type /reload to apply it everywhere."]
    local options = {}
    for i, o in ipairs(LANGUAGES) do
        local label = L[o.label]
        options[i] = { key = o.key, label = label, width = o.width,
                       title = L["Language: %s"]:format(label), lines = { L[o.tip], reload } }
    end

    local row = sec.choice(L["Language"], L["/reload applies it everywhere"], options,
        function() return ns.Locale.active() end,
        function(key)
            local was = ns.Locale.active()
            ns.settings.language = key
            if ns.Locale.active() ~= was then
                rebuild()
            end
            if ns.notify then
                ns.notify()
            end
        end)

    W.languageRow, W.languages, W.languageLabel, W.languageHint = row.row, row.buttons, row.label, row.hint
end

local function callToArms(sec)
    W.ctaButton = sec.checkbox(L["Show the Call to Arms button"],
        function() return ns.settings.ctaButton end,
        function(v) ns.settings.ctaButton = v end,
        function()
            if ns.CallToArms and ns.CallToArms.refreshButton then
                ns.CallToArms.refreshButton()
            end
        end,
        { title = L["Show the Call to Arms button"], lines = {
          L["A small button on screen (drag it anywhere) that calls the guild to your location. /fg cta does the same, and so does the key you bind under Key Bindings, AddOns."],
          L["Only members the Guild Master allows can call to arms (the Guild Manager tab); nobody else sees the button."] } })

    W.ctaAlerts = sec.checkbox(L["Call to Arms alerts: raid warning, sound and popup"],
        function() return ns.settings.ctaAlerts end,
        function(v) ns.settings.ctaAlerts = v end,
        nil,
        { title = L["Call to Arms alerts"], lines = {
          L["When a guildmate calls to arms: a raid warning on screen, a sound, and a popup that can put a waypoint on your map. Off, you still get the line in chat."] } })

    -- Read by CallToArms on every call it takes (on unless false; off by
    -- default since 1.3.5, as the alerts are).
    W.ctaPin = sec.checkbox(L["Call to Arms map pin"],
        function() return ns.settings.ctaPin ~= false end,
        function(v) ns.settings.ctaPin = v end,
        nil,
        { title = L["Call to Arms map pin"], lines = {
          L["A guildmate's call puts a pin on your map where they are (not in an instance or a raid group), for 15 minutes, and then brings your own pin back. Setting a pin yourself keeps yours. Off, the popup still has Set waypoint."] } })
end

-- Crafting alerts only; automatic LFG/BG notices were removed in v1.9.19.
local function raidAlerts(sec)
    local modes, leads = {}, {}
    for i, m in ipairs(ALERT_MODES) do
        local label = L[m.label]
        modes[i] = { key = m.key, label = label, width = m.width,
                     title = L["Raid alerts: %s"]:format(label), lines = { L[m.tip], L[ALERTS_FOR] } }
    end
    for i, minutes in ipairs(ALERT_LEADS) do
        leads[i] = { key = minutes, label = tostring(minutes), width = LEAD_W,
                     title = L["First raid alert: %d minutes before"]:format(minutes),
                     lines = { L["The first raid alert comes this long before the start, and another at the start."] } }
    end

    local ways = sec.choice(L["Raid alerts"], L["for the raids you're going to"], modes,
        alertMode,
        function(key) ns.settings.raidAlerts = key end)
    local lead = sec.choice(L["First alert"], L["minutes before the start, then one at it"], leads,
        alertLead,
        function(key) ns.settings.raidAlertLead = key end,
        function() return alertMode() ~= "off" end)

    W.alertsRow, W.alertModes, W.alertsLabel, W.alertsHint = ways.row, ways.buttons, ways.label, ways.hint
    W.leadRow, W.alertLeads, W.leadLabel, W.leadHint = lead.row, lead.buttons, lead.label, lead.hint
end


local function chatLines(sec)
    W.craftNotice = sec.checkbox(L["Craft requests: a chat line when a guildmate asks for something I can make"],
        function() return ns.settings.craftNotices ~= false end,
        function(v)
            if v then
                ns.settings.craftNotices = nil
            else
                ns.settings.craftNotices = false
            end
        end)
    -- Automatic LFG/BG notices removed in 1.9.19: announcements are /g only.
end

local function minimap(sec)
    W.minimap = sec.checkbox(L["Show minimap button"],
        function() return ns.settings.minimap end,
        function(v) ns.settings.minimap = v end,
        function()
            if ns.Minimap and ns.Minimap.refresh then
                ns.Minimap.refresh()
            end
        end)
end

local function build(pane)
    buildScroll(pane)

    W.sections = {}
    W.intro = S.text(W.content, L[INTRO], true)
    W.intro:SetWordWrap(false)

    -- The controls, for anything that needs to reach them (the tests do).
    pane.widgets = W

    for _, d in ipairs(sorted()) do
        buildSection(d)
    end

    refresh()
end

-- The tab's own sections, in the first slots (titles drawn as L[title]).
if #LANGUAGES > 1 then
    Settings.section("language", ns.Lkey("Language"), 5, language)
end
Settings.section("alerts", ns.Lkey("Raid alerts"), 10, raidAlerts)
Settings.section("chat",     ns.Lkey("Chat lines"),      30, chatLines)
Settings.section("minimap",  ns.Lkey("Minimap"),         50, minimap)

UI.registerTab({
    id      = "settings",
    label   = ns.Lkey("Settings"),
    icon    = "Interface\\Icons\\Trade_Engineering",
    build   = build,
    refresh = function() refresh() end,
})
