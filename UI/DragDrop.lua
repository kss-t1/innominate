--[[---------------------------------------------------------------------
  DragDrop — dragging players between lists, cards and lanes.

  A list opts in with list.drag = function(rowData) returning the payload
  (UI.newList calls DragDrop.start). A frame becomes a drop target with
  DragDrop.target(frame, opts):

    scope     the tab id it belongs to (only the tab on screen's targets hit)
    accepts   fn(payload, frame) -> true if it takes the payload
    drop      fn(payload, frame), once, after the drag is over
    clip      the scroll frame it is drawn in: a target scrolled out of
              view still has its rectangle, so the clip must have the
              mouse too. It also auto-scrolls during a drag.
    light     fn(frame, state), state "lit", "hit" or nil (default: gold)

  The payload is read from the row's data when the drag starts (rows are
  pooled). The drag ends in the ghost's own OnUpdate, never the source
  row's scripts: a refresh can hide the row and it would never hear the
  button go up. Right button cancels, left button up drops; Escape and a
  tab switch cancel. While a drag is on, and until the frame after it
  ends, list rows ignore clicks, and the source list keeps its rows.

  THE HIT TEST: targets of the tab on screen, visible, under the cursor,
  inside their clip, accepting the payload; the smallest wins. Never
  GetMouseFocus(es), which this client may not have.
-----------------------------------------------------------------------]]

local _, ns = ...

local DragDrop = {}
ns.DragDrop = DragDrop

local S = ns.Skin

-- Auto-scroll: the band along a scroll area's top and bottom edges, and
-- how fast, in pixels a second.
local EDGE  = 24
local SPEED = 320

-- The ghost: beside the cursor, not under it.
local GHOST_X, GHOST_H, GHOST_PAD = 16, 22, 8

local targets = {}     -- in the order registered: { frame, opts, state, tint }
local byFrame = {}     -- frame -> its entry in targets

local drag             -- the drag on now: { payload, source, list }
local guard = false    -- list rows ignore their clicks while true
local holdSerial = 0   -- which end the guard waits on (a later end supersedes)
local ghost, watcher

DragDrop.EDGE = EDGE

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local function yes(v)
    return ns.usable(v) and v and true or false
end

--- Is this mouse button down: true, false, or nil if the client can't say.
local function down(button)
    if type(IsMouseButtonDown) ~= "function" then
        return nil
    end

    local v = IsMouseButtonDown(button)
    if not ns.usable(v) then
        return nil
    end

    return v and true or false
end

--- The cursor in UI units, or nil.
local function cursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    if not (ns.usable(x) and ns.usable(y) and ns.usable(scale)) or not x or not y then
        return nil
    end
    if not scale or scale <= 0 then
        scale = 1
    end

    return x / scale, y / scale
end

local function currentScope()
    return ns.UI and ns.UI.currentTab and ns.UI.currentTab() or nil
end

--- A target's accepts(), protected the way the window protects a tab: an
--- error is reported (once a frame, by the client) and counts as no.
local function accepts(entry, payload)
    local fn = entry.opts.accepts
    if not fn then
        return true
    end

    local handler = geterrorhandler and geterrorhandler()
    if not handler then
        return fn(payload, entry.frame) and true or false
    end

    local ok, taken = xpcall(function() return fn(payload, entry.frame) end, handler)

    return ok and taken and true or false
end

--- Could this target take payload now: the tab on screen's, shown, and
--- willing?
local function eligible(entry, payload, scope)
    local o = entry.opts
    if o.scope ~= nil and o.scope ~= scope then
        return false
    end
    if not yes(entry.frame:IsVisible()) then
        return false
    end

    return accepts(entry, payload)
end

--- Is the cursor over this target, where it can be seen (in its clip)?
local function under(entry)
    if not yes(entry.frame:IsMouseOver()) then
        return false
    end

    local clip = entry.opts.clip

    return clip == nil or yes(clip:IsMouseOver())
end

local function area(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    if not (ns.usable(w) and ns.usable(h)) then
        return math.huge
    end

    return (tonumber(w) or 0) * (tonumber(h) or 0)
end

local function hit(payload)
    local scope = currentScope()
    local best, bestArea

    for _, entry in ipairs(targets) do
        if eligible(entry, payload, scope) and under(entry) then
            local a = area(entry.frame)
            if not best or a < bestArea then
                best, bestArea = entry, a
            end
        end
    end

    return best
end

-- ---------------------------------------------------------------------
-- Lighting the targets
-- ---------------------------------------------------------------------

local function light(entry, state)
    if entry.state == state then
        return
    end
    entry.state = state

    -- A tab's own tint, protected the way accepts() is: one that fails is
    -- reported and skipped, never the end of the drag it was lit for.
    local fn = entry.opts.light
    if fn then
        local handler = geterrorhandler and geterrorhandler()
        if handler then
            xpcall(function() fn(entry.frame, state) end, handler)
        else
            fn(entry.frame, state)
        end

        return
    end

    local tint = entry.tint
    if not tint then
        if not state then
            return
        end
        tint = entry.frame:CreateTexture(nil, "OVERLAY")
        tint:SetAllPoints(entry.frame)
        entry.tint = tint
        -- Where a test (or a tab restyling it) finds it.
        entry.frame.dropTint = tint
    end

    local g = S.colour.gold
    if state == "hit" then
        tint:SetColorTexture(g[1], g[2], g[3], 0.22)
        tint:Show()
    elseif state == "lit" then
        tint:SetColorTexture(g[1], g[2], g[3], 0.08)
        tint:Show()
    else
        tint:Hide()
    end
end

local function relight(payload, over)
    local scope = currentScope()

    for _, entry in ipairs(targets) do
        local state
        if entry == over then
            state = "hit"
        elseif payload ~= nil and eligible(entry, payload, scope) then
            state = "lit"
        end
        light(entry, state)
    end
end

-- ---------------------------------------------------------------------
-- Auto-scroll
-- ---------------------------------------------------------------------

--- The scroll areas of the tab on screen: its targets' clip frames.
local function scrollAreas()
    local scope, seen, out = currentScope(), {}, {}

    local function add(scroll, s)
        if scroll and not seen[scroll] and (s == nil or s == scope) then
            seen[scroll] = true
            out[#out + 1] = scroll
        end
    end

    for _, entry in ipairs(targets) do
        add(entry.opts.clip, entry.opts.scope)
    end

    return out
end

--- Scroll by delta pixels (down when positive), kept within the range:
--- the skin's way for a scroll frame of the skin's (.child: S.scrollTo
--- keeps .offset and the flat bar in step), the client's for any other,
--- from wherever its own code left it.
local function scrollBy(scroll, delta)
    if type(scroll.child) == "table" then
        S.scrollTo(scroll, S.scrollOffset(scroll) + delta)

        return
    end

    local at, range = scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()
    if not (ns.usable(at) and ns.usable(range)) then
        return
    end
    at, range = tonumber(at) or 0, tonumber(range) or 0
    scroll:SetVerticalScroll(math.max(0, math.min(range, at + delta)))
end

local function autoScroll(elapsed)
    local _, y = cursor()
    if not y then
        return
    end

    local step = SPEED * (tonumber(elapsed) or 0)
    for _, scroll in ipairs(scrollAreas()) do
        if yes(scroll:IsVisible()) and yes(scroll:IsMouseOver()) then
            local top, bottom = scroll:GetTop(), scroll:GetBottom()
            if ns.usable(top) and ns.usable(bottom) and top and bottom then
                if y > top - EDGE then
                    scrollBy(scroll, -step)
                elseif y < bottom + EDGE then
                    scrollBy(scroll, step)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- The ghost, and the end of a drag
-- ---------------------------------------------------------------------

local function ghostText(payload)
    if type(payload) ~= "table" then
        return tostring(payload)
    end
    if type(payload.label) == "string" then
        return payload.label
    end
    if type(payload.name) == "string" then
        local icon = S.roleIcon(payload.role)
        local name = ns.UI and ns.UI.classColoured and ns.UI.classColoured(payload.name, payload.class)
            or ns.shortName(payload.name)

        return icon ~= "" and (icon .. " " .. name) or name
    end

    return "?"
end

local function follow()
    local x, y = cursor()
    if not x then
        return
    end

    ghost:ClearAllPoints()
    ghost:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x + GHOST_X, y)
end

--- Clicks stay ignored until the frame after both buttons are up.
local function holdClicks()
    guard = true
    holdSerial = holdSerial + 1
    local this = holdSerial

    if not watcher then
        watcher = CreateFrame("Frame", nil, UIParent)
    end
    watcher:SetScript("OnUpdate", ns.Performance.script("OnUpdate DragDrop guard", function(self)
        if down("LeftButton") or down("RightButton") then
            return
        end
        self:SetScript("OnUpdate", nil)
        ns.Performance.after("Timer DragDrop:371", 0, function()
            if not drag and holdSerial == this then
                guard = false
            end
        end)
    end))
    watcher:Show()
end

--- End the drag: drop it where the cursor is (how "drop") or not at all.
--- True if it was dropped on a target.
local function finish(how)
    local d = drag
    if not d then
        return false
    end

    -- Where the player let go, as they saw it: before anything is redrawn.
    local over = how == "drop" and hit(d.payload) or nil

    -- What must happen whatever else goes wrong first: the drag over, the
    -- click guard set to lift, the rows its list held back drawn. Only then
    -- the targets put out (a tab's own tint runs there).
    drag = nil
    ghost:Hide()
    holdClicks()

    local list = d.list
    if list and list.deferred then
        local rows = list.deferred
        list.deferred = nil
        list:SetRows(rows)
    end

    relight(nil, nil)

    if over and over.opts.drop then
        over.opts.drop(d.payload, over.frame)
    end

    return over ~= nil
end

local function onUpdate(_, elapsed)
    if not drag then
        return
    end

    if down("RightButton") then
        return finish("cancel")
    end
    if down("LeftButton") == false then
        return finish("drop")
    end

    follow()
    relight(drag.payload, hit(drag.payload))
    autoScroll(elapsed)
end

local function ghostFrame()
    if ghost then
        return ghost
    end

    ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    S.panel(ghost, true)
    ghost:SetBackdropBorderColor(unpack(S.colour.edgeLit))
    ghost:SetFrameStrata("FULLSCREEN_DIALOG")
    ghost:SetHeight(GHOST_H)
    ghost:EnableMouse(false)
    ghost.text = S.text(ghost, "", false, "GameFontHighlightSmall")
    ghost.text:SetPoint("LEFT", ghost, "LEFT", GHOST_PAD, 0)
    ghost.text:SetWordWrap(false)
    ghost:SetScript("OnUpdate", ns.Performance.script("OnUpdate DragDrop ghost", onUpdate))
    ghost:Hide()

    return ghost
end

-- ---------------------------------------------------------------------
-- The API
-- ---------------------------------------------------------------------

--- Make frame a drop target (see the top of the file for opts), or
--- change its opts. Returns the frame.
function DragDrop.target(frame, opts)
    assert(type(frame) == "table", "DragDrop.target needs a frame")

    local entry = byFrame[frame]
    if entry then
        entry.opts = opts or {}
    else
        entry = { frame = frame, opts = opts or {} }
        byFrame[frame] = entry
        targets[#targets + 1] = entry
    end

    return frame
end

--- Start a drag carrying payload, from the frame source (a list row) of
--- list (a UI.newList, or nil). A drag already on is cancelled first.
function DragDrop.start(payload, source, list)
    if payload == nil then
        return false
    end
    if drag then
        finish("cancel")
    end

    local g = ghostFrame()
    drag = { payload = payload, source = source, list = list }
    guard = true

    g.text:SetText(ghostText(payload))
    g:SetWidth(math.ceil(tonumber(g.text:GetStringWidth()) or 0) + 2 * GHOST_PAD)
    follow()
    g:Show()
    relight(payload, nil)

    return true
end

--- The source's OnDragStop: the drag ends here if the ghost hasn't
--- ended it already (a drop at the cursor). True if it dropped.
function DragDrop.release()
    return finish("drop")
end

--- End the drag, if one is on, without dropping it (why: for the
--- reader; "hide", "tab", "right").
function DragDrop.cancel()
    return finish("cancel")
end

--- The payload of the drag on now, and the frame it came from; nil when
--- there is none.
function DragDrop.active()
    if not drag then
        return nil
    end

    return drag.payload, drag.source
end

--- Did the drag on now start on one of this list's rows?
function DragDrop.holds(list)
    return drag ~= nil and list ~= nil and drag.list == list
end

--- Should a list row ignore a click now (a drag on, or just ended)?
function DragDrop.blocksClicks()
    return guard
end

--- The ghost frame (for the tests), once a drag has made it.
function DragDrop.ghost()
    return ghost
end

--- How a target is lit now: "lit" (it takes the payload), "hit" (a
--- release would drop on it) or nil.
function DragDrop.stateOf(frame)
    local entry = byFrame[frame]

    return entry and entry.state or nil
end
