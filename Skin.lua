--[[---------------------------------------------------------------------
  Skin — the look shared by the window, its tabs, the export window and
  the minimap button.

  The site's dark theme, TRIBUNAL: near-black crimson panels, cream text,
  gold headings and lines. Add to it rather than styling a frame by hand.

  INNOMINATE 1.7.2: GILDED WOW-INSPIRED LOOK, THE SAME PALETTE

  Every colour token is the one 1.x had (S.colour, S.hex); what changed is
  how they are used. Flat faces with no edge until the mouse is over them
  (a soft gold edge then), buttons in three variants, our own flat
  checkbox, edit boxes with a placeholder of their own, list rows with
  zebra striping, header rows in small gold capitals, a flat 8 px
  scrollbar, cards and pills. It diverges from SystematicLayers' skin on
  purpose (Layers is restyled later).

  Metal plates are original INNOMINATE TGA textures; panels use native
  WoW edging. Existing art, layout and GameFont objects are unchanged.

    S.button(parent, text, w, h, variant)   "plain" (the default), "primary"
                                            (gold face, dark label) or "danger"
                                            (red face); b.label, b:SetText,
                                            the SetEnabled hook and
                                            S.setSelected work as in 1.x
    S.checkbox(parent, label, get, set, onChange)   box:Sync(), box.text
    S.editBox(parent, w, h, placeholder)    the placeholder shows while empty
    S.card(parent, title), S.pill(parent, text, colour)
    S.gradient(tex, colour, top, bottom)    a vertical fade, or a flat tint
    S.caps(text)                            capitals, escapes untouched
    S.scrollBar(owner, scroll), S.scrollTo, S.scrollRange, S.scrollOffset

  GRADIENTS

  A Retail-era client's Texture:SetGradient takes (orientation,
  minColour, maxColour) as colour objects; the old numeric form errors.
  So: a white base, then SetGradient with CreateColor objects under pcall,
  only where CreateColor exists; anything else falls back to one flat
  tint. A gradient is never worth an error in the window's build.

  The one piece of game art is the role icons (S.roleIcon), because
  players know them on sight. They are drawn inline in text, so a
  client that lacks the file shows the label alone, never a broken frame.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local S = {}
ns.Skin = S

local FLAT = "Interface\\Buttons\\WHITE8X8"
S.FLAT = FLAT

-- INNOMINATE: emerald-and-gold guild hall palette, across all screens.
S.colour = {
    bg       = { 0.018, 0.075, 0.058, 0.97 },
    bgRaised = { 0.034, 0.112, 0.079, 0.98 },
    bgHover  = { 0.055, 0.238, 0.116, 0.98 },
    edge     = { 0.86, 0.66, 0.23, 0.52 },
    edgeLit  = { 0.93, 0.77, 0.27, 0.96 },
    gold     = { 0.99, 0.80, 0.37, 1 },
    text     = { 0.96, 0.92, 0.79, 1 },
    dim      = { 0.64, 0.69, 0.59, 1 },
    olympus  = { 0.98, 0.32, 0.27, 1 },
    ok       = { 0.40, 0.98, 0.53, 1 },
}

-- The same colours as chat escapes, for text built into strings.
S.hex = {
    gold    = "|cfffbd078",
    text    = "|cfff1e9cb",
    dim     = "|cffa3b096",
    olympus = "|cffff5145",
    ok      = "|cff66fa87",
    warn    = "|cffffd25f",
}

-- A list row's height, and how much taller a list's panel is than its
-- rows (the scroll area's inset, top and bottom). UI.newList draws with
-- them; a tab that sizes a list to show N rows uses them too.
S.ROW_HEIGHT = 20
S.LIST_INSET = 8

-- Original INNOMINATE metal plates; no dependency on other addons.
-- Width-independent end caps preserve the bevel on narrow and wide buttons.
local METAL_PATH = "Interface\\AddOns\\Innominate\\Assets\\WoWStyle\\"
function S.metalPlate(frame)
    if frame.innominateMetal then return end
    local left = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    local mid = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    local right = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    local function layout(self)
        local h, w = self:GetHeight() or 22, self:GetWidth() or 80
        local cap = math.max(1, math.min(8, h * 0.375, w * 0.33))
        left:ClearAllPoints(); mid:ClearAllPoints(); right:ClearAllPoints()
        left:SetPoint("TOPLEFT", self, "TOPLEFT"); left:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT"); left:SetWidth(cap)
        right:SetPoint("TOPRIGHT", self, "TOPRIGHT"); right:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT"); right:SetWidth(cap)
        mid:SetPoint("TOPLEFT", left, "TOPRIGHT"); mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    end
    local textures = {left, mid, right}
    frame.innominateMetal = textures
    for _, t in ipairs(textures) do
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    end
    layout(frame)
    frame:HookScript("OnSizeChanged", layout)
end

function S.paintMetal(frame, state)
    local textures = frame.innominateMetal
    if not textures or frame.innominateMetalState == state then return end
    frame.innominateMetalState = state
    for _, t in ipairs(textures) do t:SetTexture(METAL_PATH .. state .. ".tga") end
    textures[1]:SetTexCoord(0, 24/256, 0, 1)
    textures[2]:SetTexCoord(24/256, 232/256, 0, 1)
    textures[3]:SetTexCoord(232/256, 1, 0, 1)
end
-- Ornamental frame edging inspired by GuildAtlas. This texture comes from
-- the WoW client itself; no art or code is copied from GuildAtlas.
local GILD_FRAME = {
    bgFile = FLAT,
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- Explicit continuous strokes for the outer rim and compact controls.
function S.outline(frame, inset, width, layer)
    local lines = {}
    for _, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
        local t = frame:CreateTexture(nil, layer or "ARTWORK", nil, 5)
        t:SetColorTexture(1, 1, 1, 1)
        if side == "TOP" or side == "BOTTOM" then
            local y = side == "TOP" and -inset or inset
            t:SetPoint(side.."LEFT", frame, side.."LEFT", inset, y)
            t:SetPoint(side.."RIGHT", frame, side.."RIGHT", -inset, y)
            t:SetHeight(width)
        else
            local x = side == "LEFT" and inset or -inset
            t:SetPoint("TOP"..side, frame, "TOP"..side, x, -inset-width)
            t:SetPoint("BOTTOM"..side, frame, "BOTTOM"..side, x, inset+width)
            t:SetWidth(width)
        end
        lines[#lines+1] = t
    end
    return lines
end
function S.tintOutline(lines, r,g,b,a)
    for _, t in ipairs(lines) do t:SetColorTexture(r,g,b,a) end
end
--- Give a frame the panel look. The frame must have been created with
--- "BackdropTemplate" (every client since 9.0 and Classic 1.14 has it).
function S.panel(frame, raised)
    frame:SetBackdrop(GILD_FRAME)
    frame:SetBackdropColor(unpack(raised and S.colour.bgRaised or S.colour.bg))
    -- GuildAtlas-style gilded inset: stronger on raised panels, subtler on window.
    local edge = S.colour.edge
    frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], raised and 0.76 or 0.60)

    return frame
end

--- A gold heading.
function S.heading(parent, text, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetTextColor(unpack(S.colour.gold))
    if size then
        local font, _, flags = fs:GetFont()
        fs:SetFont(font, size, flags)
    end
    fs:SetText(text)

    return fs
end

--- Body text, in the theme's cream (or dim) colour.
function S.text(parent, text, dim, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetTextColor(unpack(dim and S.colour.dim or S.colour.text))
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")

    return fs
end

--- A thin gold rule, for under a heading.
function S.rule(parent)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(S.colour.edge[1], S.colour.edge[2], S.colour.edge[3], 0.35)
    line:SetHeight(1)

    return line
end

--- A vertical fade of one colour on a texture: alpha top at the top,
--- bottom at the bottom. Where the client can't (no CreateColor, or
--- SetGradient refuses), one flat tint at alpha flat (0.08). True if the
--- gradient took.
function S.gradient(tex, colour, top, bottom, flat)
    local c = colour or S.colour.gold
    tex:SetColorTexture(1, 1, 1, 1)

    local ok = false
    if type(CreateColor) == "function" and tex.SetGradient then
        local okLow, low  = pcall(CreateColor, c[1], c[2], c[3], bottom or 0)
        local okHigh, high = pcall(CreateColor, c[1], c[2], c[3], top or 0.12)
        if okLow and okHigh then
            -- VERTICAL: the first colour is the bottom's, the second the top's.
            ok = pcall(tex.SetGradient, tex, "VERTICAL", low, high)
        end
    end

    if not ok then
        tex:SetColorTexture(c[1], c[2], c[3], flat or 0.08)
    end

    return ok
end

--- Text in capitals for a header ("small gold caps"), with its escapes
--- (colours |c...|r, textures |T...|t, atlases |A...|a, links |H...|h,
--- |n and ||) left exactly as they are. a-z change, and (1.2.0, Spanish)
--- the Latin-1 letters UTF-8 writes as 0xC3 0xA0-0xBE (á é í ó ú ñ ü,
--- but not ÷) become their capitals, 0x20 lower in the second byte: the
--- client's upper-casing knows only a-z.
local function upperLatin(b)
    if b == "\183" then   -- ÷, the one non-letter in the range
        return nil
    end

    return "\195" .. string.char(b:byte() - 32)
end

function S.caps(text)
    if type(text) ~= "string" then
        return text
    end

    local out, n = {}, #text
    local i, from = 1, 1

    local function plain(to)
        if to >= from then
            local s = text:sub(from, to):gsub("[a-z]", string.upper)
            -- WoW's old string.upper understands ASCII only. Support Polish
            -- accented capitals used by the INNOMINATE translation.
            local pol = {
                ["ą"] = "Ą", ["ć"] = "Ć", ["ę"] = "Ę", ["ł"] = "Ł",
                ["ń"] = "Ń", ["ó"] = "Ó", ["ś"] = "Ś", ["ź"] = "Ź", ["ż"] = "Ż",
            }
            for lower, upper in pairs(pol) do
                s = s:gsub(lower, upper)
            end
            out[#out + 1] = (s:gsub("\195([\160-\190])", upperLatin))
        end
    end

    while i <= n do
        if text:byte(i) == 124 then   -- "|"
            local c = text:sub(i + 1, i + 1)
            local last
            if c == "c" then
                if text:sub(i + 2, i + 2) == "n" then
                    last = text:find(":", i + 3, true) or n
                else
                    last = math.min(n, i + 9)
                end
            elseif c == "T" then
                last = select(2, text:find("|t", i + 2, true)) or n
            elseif c == "A" then
                last = select(2, text:find("|a", i + 2, true)) or n
            elseif c == "H" then
                -- The link's data, up to the |h that starts its text.
                last = select(2, text:find("|h", i + 2, true)) or n
            elseif c == "K" then
                last = select(2, text:find("|k", i + 2, true)) or n
            elseif c ~= "" then
                last = i + 1   -- |r, |n, ||, a link's closing |h
            else
                last = i
            end
            plain(i - 1)
            out[#out + 1] = text:sub(i, last)
            i = last + 1
            from = i
        else
            i = i + 1
        end
    end
    plain(n)

    return table.concat(out)
end

-- ---------------------------------------------------------------------
-- Buttons
-- ---------------------------------------------------------------------

-- Variants share the original guild colour palette with new metallic art.
local LOOK = { plain = true, primary = true, danger = true }
S.VARIANTS = { "plain", "primary", "danger" }

local function paintButton(b)
    local enabled = b:IsEnabled() and true or false
    local state, label
    if not enabled then
        state, label = b.selected and "DisabledSelected" or "Disabled", S.colour.dim
    elseif b.pressed then
        state, label = b.variant == "danger" and "DangerPressed" or "Pressed", S.colour.gold
    elseif b.selected ~= nil then
        state = b.selected and "Selected" or (b.hovered and "Hover" or "Normal")
        label = b.selected and S.colour.gold or S.colour.text
    elseif b.variant == "danger" then
        state, label = b.hovered and "DangerHover" or "Danger", S.colour.text
    elseif b.variant == "primary" then
        state, label = b.hovered and "PrimaryHover" or "Primary", S.colour.text
    else
        state, label = b.hovered and "Hover" or "Normal", S.colour.gold
    end
    S.paintMetal(b, state)
    if b.rosterBright and b.innominateMetal then
        local middle = b.innominateMetal[2]
        if b.selected and enabled then
            middle:SetVertexColor(1, 1, 1)
        else
            middle:SetVertexColor(0.72, 0.72, 0.72)
        end
    end
    b.label:SetTextColor(unpack(label))
end

local function paintSelected(button)
    paintButton(button)
end

--- A gilded metal button with distinct normal, hover, pressed and disabled plates.
function S.button(parent, text, width, height, variant)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width or 80, height or 22)
    S.metalPlate(b)
    b.variant = LOOK[variant] and variant or "plain"

    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("CENTER")
    b.label:SetText(text or "")
    b.label:SetShadowColor(0, 0, 0, 0.95)
    b.label:SetShadowOffset(1, -1)

    -- A disabled button doesn't light up (not even its face is touched).
    b:HookScript("OnEnter", function(self)
        if self:IsEnabled() then
            self.hovered = true
            paintButton(self)
        end
    end)
    b:HookScript("OnLeave", function(self)
        self.hovered = false
        self.pressed = false
        paintButton(self)
    end)

    -- Repaint on the actual click state, without replacing caller handlers.
    b:HookScript("OnMouseDown", function(self)
        if self:IsEnabled() then self.pressed = true; paintButton(self) end
    end)
    b:HookScript("OnMouseUp", function(self)
        self.pressed = false; paintButton(self)
    end)
    b:HookScript("OnHide", function(self)
        self.pressed, self.hovered = false, false; paintButton(self)
    end)
    for _, method in ipairs({"SetEnabled", "Enable", "Disable"}) do
        if type(b[method]) == "function" then
            hooksecurefunc(b, method, function(self)
                if not self:IsEnabled() then self.hovered, self.pressed = false, false end
                paintButton(self)
            end)
        end
    end

    function b:SetText(t)
        self.label:SetText(t)
    end

    paintButton(b)

    return b
end

--- Change a skinned button's variant ("plain", "primary", "danger").
function S.setVariant(button, variant)
    button.variant = LOOK[variant] and variant or "plain"
    paintButton(button)
end

--- A close "x" for a skinned window, top right.
function S.closeButton(frame)
    local b = S.button(frame, "X", 20, 20, "danger")
    b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
    b:SetScript("OnClick", function() frame:Hide() end)
    return b
end

--- Mark a skinned button as the selected one of its set (a filter, a
--- role choice), or not. Survives hovering: the button's own OnLeave
--- paints the look its state calls for. A disabled button shows it
--- muted, with a dim label.
function S.setSelected(button, selected)
    button.selected = selected and true or false
    paintSelected(button)

    if not button.selectHooked then
        button.selectHooked = true
        button:HookScript("OnLeave", function(self)
            if self.selected then
                paintSelected(self)
            end
        end)
    end
end

-- ---------------------------------------------------------------------
-- Checkbox
-- ---------------------------------------------------------------------

--- Repaint a widget whenever it is enabled or disabled, by whichever of
--- SetEnabled, Enable and Disable it has (hooking a method a widget
--- lacks would raise an error in the middle of a tab's build).
local function hookEnabled(widget, paint)
    for _, method in ipairs({ "SetEnabled", "Enable", "Disable" }) do
        if type(widget[method]) == "function" then
            hooksecurefunc(widget, method, paint)
        end
    end
end

local BOX_SIZE  = 16   -- the square drawn
local BOX_FRAME = 24   -- the frame round it, as the stock box was: tabs centre it on that

local function paintBox(box)
    local checked = box:GetChecked() and true or false
    local enabled = box:IsEnabled() and true or false
    if enabled then
        if checked then
            box.fill:SetColorTexture(0.10, 0.26, 0.12, 1)
            S.tintOutline(box.face.lines, 1, 0.83, 0.38, 1)
        else
            box.fill:SetColorTexture(0.10, 0.12, 0.09, 1)
            S.tintOutline(box.face.lines, 0.84, 0.69, 0.38, 1)
        end
    else
        box.fill:SetColorTexture(0.06, 0.09, 0.07, 1)
        S.tintOutline(box.face.lines, 0.45, 0.43, 0.31, 0.85)
    end
    box.check:SetVertexColor(unpack(enabled and S.colour.gold or S.colour.dim))
    box.check:SetShown(checked)
end

--- Our own flat checkbox, with its label: a raised square with a gold
--- mark, centred in a 24 px frame as the stock box was (tabs line it up
--- on that). get() says whether it is ticked (box:Sync() asks), set(v)
--- takes a click's answer, then onChange() runs.
--
-- A CheckButton without a template: the client still ticks and unticks
-- it on a click before OnClick runs, and the mouse-over tint is a
-- HIGHLIGHT-layer texture the client shows by itself, so a caller's own
-- OnEnter (a tooltip) costs no look.
--
-- The client draws a child frame above every layer of its parent, the
-- HIGHLIGHT one included, so nothing opaque of the square may be on one:
-- its fill (box.fill) is a BACKGROUND texture of the box itself, under
-- the tint (box.lit), and the child frame (box.face) draws only the edge,
-- see-through, and holds the mark, over the tint.
function S.checkbox(parent, label, get, set, onChange)
    local box = CreateFrame("CheckButton", nil, parent)
    box:SetSize(BOX_FRAME, BOX_FRAME)

    box.face = CreateFrame("Frame", nil, box)
    box.face:SetSize(BOX_SIZE, BOX_SIZE)
    box.face:SetPoint("CENTER", box, "CENTER", 0, 0)
    box.face.lines = S.outline(box.face, 0, 1.5)
    box.face:EnableMouse(false)

    box.fill = box:CreateTexture(nil, "BACKGROUND")
    box.fill:SetAllPoints(box.face)

    box.check = box.face:CreateTexture(nil, "OVERLAY")
    box.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    box.check:SetPoint("CENTER", box.face, "CENTER", 0, 0)
    box.check:SetSize(20, 20)

    box.lit = box:CreateTexture(nil, "HIGHLIGHT")
    box.lit:SetAllPoints(box.face)
    box.lit:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.18)

    box.text = S.text(box, label, false, "GameFontHighlight")
    box.text:SetPoint("LEFT", box, "RIGHT", 4, 1)

    box:SetScript("OnClick", function(self)
        paintBox(self)
        set(self:GetChecked() and true or false)
        if onChange then
            onChange()
        end
    end)

    hooksecurefunc(box, "SetChecked", paintBox)
    hookEnabled(box, paintBox)

    function box:Sync()
        self:SetChecked(get() and true or false)
    end

    paintBox(box)

    return box
end

-- ---------------------------------------------------------------------
-- Edit boxes
-- ---------------------------------------------------------------------

local function syncPlaceholder(box)
    if box.placeholder then
        local text = box:GetText()
        box.placeholder:SetShown(text == nil or text == "")
    end
end

-- Enabled: cream text on the raised face, the plain edge (lit while it
-- has the focus). Disabled: flat, a faded edge, dim text.
local function paintEditBox(box)
    local on = box:IsEnabled() and true or false
    local edge = S.colour.edge

    box:SetTextColor(unpack(on and S.colour.text or S.colour.dim))
    box:SetBackdropColor(unpack(on and S.colour.bgRaised or S.colour.bg))
    if not on then
        box:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] * 0.4)
    elseif box:HasFocus() then
        box:SetBackdropBorderColor(unpack(S.colour.edgeLit))
    else
        box:SetBackdropBorderColor(unpack(edge))
    end
end

--- Give an edit box a placeholder (or change it): dim text in the box
--- while it is empty. It follows every SetText, and typing: the box's
--- OnTextChanged runs ours first, whatever script a caller set before or
--- sets later.
function S.setPlaceholder(box, text)
    if not box.placeholder then
        local p = S.text(box, "", true)
        p:SetPoint("LEFT", box, "LEFT", 6, 0)
        p:SetPoint("RIGHT", box, "RIGHT", -6, 0)
        p:SetWordWrap(false)
        box.placeholder = p

        hooksecurefunc(box, "SetText", syncPlaceholder)

        -- A caller's own OnTextChanged (SetScript replaces every handler
        -- and hook) keeps the placeholder in step: ours goes in front of
        -- the one the box has now, and of any set later.
        local theirsNow = box:GetScript("OnTextChanged")
        local setScript = box.SetScript
        box.SetScript = function(self, name, fn)
            if name == "OnTextChanged" then
                local theirs = fn
                fn = function(...)
                    syncPlaceholder(self)
                    if theirs then
                        return theirs(...)
                    end
                end
            end
            return setScript(self, name, fn)
        end
        box:SetScript("OnTextChanged", theirsNow)
    end

    box.placeholder:SetText(text or "")
    syncPlaceholder(box)

    return box.placeholder
end

--- A single-line text box on a raised panel, with an optional placeholder.
function S.editBox(parent, width, height, placeholder)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 160, height or 22)
    S.panel(box, true)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(unpack(S.colour.edgeLit))
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(unpack(S.colour.edge))
    end)

    -- The disabled look, so no tab has to paint one by hand.
    hookEnabled(box, paintEditBox)

    if placeholder then
        S.setPlaceholder(box, placeholder)
    end

    return box
end

-- ---------------------------------------------------------------------
-- Cards and pills
-- ---------------------------------------------------------------------

local CARD_TITLE_H = 26

--- A raised card with an optional title in small gold capitals. card.body
--- is the area under the title (8 px in from the edges) to draw in;
--- card:SetTitle(text) changes it.
function S.card(parent, title)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    S.panel(card, true)
    local e = S.colour.edge
    card:SetBackdropBorderColor(e[1], e[2], e[3], 0.58)

    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.title:SetTextColor(unpack(S.colour.gold))
    card.title:SetJustifyH("LEFT")
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -9)
    card.title:SetPoint("RIGHT", card, "RIGHT", -10, 0)
    card.title:SetWordWrap(false)

    card.body = CreateFrame("Frame", nil, card)
    card.body:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 8)

    function card:SetTitle(text)
        self.title:SetText(text and S.caps(text) or "")
        self.title:SetShown(text ~= nil and text ~= "")
        self.body:SetPoint("TOPLEFT", self, "TOPLEFT", 8, (text ~= nil and text ~= "") and -CARD_TITLE_H or -8)
    end

    card:SetTitle(title)

    return card
end

local PILL_H, PILL_PAD = 16, 6

local function colourOf(c)
    if type(c) == "string" then
        return S.colour[c] or S.colour.dim
    end

    return type(c) == "table" and c or S.colour.dim
end

--- A small tag: text in a colour on a faint tint of it ("Confirmed" in
--- green, "Can't come" in red). colour: a token name ("ok", "olympus",
--- "gold", "dim") or { r, g, b }. As wide as its text.
function S.pill(parent, text, colour)
    local pill = CreateFrame("Frame", nil, parent)
    pill:SetHeight(PILL_H)

    pill.bg = pill:CreateTexture(nil, "BACKGROUND")
    pill.bg:SetAllPoints()

    pill.label = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pill.label:SetPoint("CENTER", pill, "CENTER", 0, 0)
    pill.label:SetWordWrap(false)

    function pill:SetColour(c)
        c = colourOf(c)
        self.colour = c
        self.bg:SetColorTexture(c[1], c[2], c[3], 0.18)
        self.label:SetTextColor(c[1], c[2], c[3], 1)
    end

    function pill:SetText(t)
        self.label:SetText(t or "")
        local w = tonumber(self.label:GetStringWidth()) or 0
        self:SetWidth(math.ceil(w) + 2 * PILL_PAD)
    end

    pill:SetColour(colour)
    pill:SetText(text)

    return pill
end

-- ---------------------------------------------------------------------
-- The flat scrollbar
--
-- TabManager's pattern, made shared: an 8 px track at the edge colour's
-- 0.10 and a gold thumb, no template. The thumb is as tall as the share
-- of the content on view (20 px at the least); dragging it scrolls, a
-- click on the track pages, and the owner gives its scroll frame the
-- wheel (S.SCROLL_STEP a notch). The scroll frame's .child is what it
-- scrolls; .offset is where it is (kept here: the client's own range
-- lags a frame behind a new content height).
-- ---------------------------------------------------------------------

local BAR_W     = 8
local MIN_THUMB = 20
S.SCROLL_BAR_W = BAR_W
S.SCROLL_STEP  = 40

--- How far scroll can go: its child's height less its own, never below 0.
function S.scrollRange(scroll)
    local child = scroll and scroll.child
    if type(child) ~= "table" then
        return 0
    end

    local range = (tonumber(child:GetHeight()) or 0) - (tonumber(scroll:GetHeight()) or 0)

    return range > 0 and range or 0
end

function S.scrollOffset(scroll)
    return scroll and scroll.offset or 0
end

--- Scroll to y, kept within the range, the bar in step. Returns where.
function S.scrollTo(scroll, y)
    y = math.max(0, math.min(S.scrollRange(scroll), tonumber(y) or 0))
    scroll.offset = y
    scroll:SetVerticalScroll(y)
    if scroll.flatBar then
        scroll.flatBar:Sync()
    end

    return y
end

local function cursorY(frame)
    local _, y = GetCursorPosition()
    local scale = frame:GetEffectiveScale()
    if not ns.usable(y) or not ns.usable(scale) or not scale or scale <= 0 then
        return nil
    end

    return y / scale
end

local function stopThumb(thumb)
    thumb.grab = nil
    thumb:SetScript("OnUpdate", nil)
    thumb.tex:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.55)
end

--- A flat scrollbar for scroll (whose .child it scrolls), made on owner.
--- The caller anchors it (8 px wide); bar:Sync() after the content's
--- height changes. Hidden while everything fits.
function S.scrollBar(owner, scroll)
    local bar = CreateFrame("Frame", nil, owner)
    bar:SetWidth(BAR_W)
    bar:EnableMouse(true)
    bar.scroll = scroll
    scroll.flatBar = bar

    bar.track = bar:CreateTexture(nil, "BACKGROUND")
    bar.track:SetAllPoints()
    bar.track:SetColorTexture(S.colour.edge[1], S.colour.edge[2], S.colour.edge[3], 0.10)

    local thumb = CreateFrame("Button", nil, bar)
    thumb:SetWidth(BAR_W)
    thumb:SetPoint("TOP", bar, "TOP", 0, 0)
    thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
    thumb.tex:SetAllPoints()
    thumb.tex:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.55)
    bar.thumb = thumb

    bar.range, bar.thumbH, bar.thumbY = 0, nil, 0

    function bar:Sync()
        local range = S.scrollRange(scroll)
        if range <= 0 then
            self.range, self.thumbH, self.thumbY = 0, nil, 0
            if (scroll.offset or 0) ~= 0 then
                scroll.offset = 0
                scroll:SetVerticalScroll(0)
            end
            stopThumb(thumb)
            self:Hide()

            return
        end

        -- Content that shrank: back inside the range.
        if (scroll.offset or 0) > range then
            scroll.offset = range
            scroll:SetVerticalScroll(range)
        end

        local trackH = tonumber(self:GetHeight()) or 0
        local viewH  = tonumber(scroll:GetHeight()) or 0
        local thumbH = math.floor(trackH * viewH / (viewH + range))
        thumbH = math.min(trackH, math.max(MIN_THUMB, thumbH))
        local y = math.floor((trackH - thumbH) * (scroll.offset or 0) / range + 0.5)

        thumb:SetHeight(thumbH)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", self, "TOP", 0, -y)
        self.range, self.thumbH, self.thumbY = range, thumbH, y
        self:Show()
    end

    -- Dragging the thumb: the content follows the cursor, the thumb's
    -- free travel standing for the whole range.
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= nil and button ~= "LeftButton" then
            return
        end
        local y = cursorY(bar)
        if not y then
            return
        end
        self.grab = { y = y, offset = scroll.offset or 0 }
        self.tex:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.85)
        self:SetScript("OnUpdate", ns.Performance.script("OnUpdate Skin scrollbar", function(me)
            local down = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
            if ns.usable(down) and not down then
                return stopThumb(me)
            end
            local now = cursorY(bar)
            local free = (tonumber(bar:GetHeight()) or 0) - (bar.thumbH or 0)
            if now and me.grab and free > 0 then
                S.scrollTo(scroll, me.grab.offset + (me.grab.y - now) * S.scrollRange(scroll) / free)
            end
        end))
    end)
    thumb:SetScript("OnMouseUp", stopThumb)

    -- A click on the track pages towards it.
    bar:SetScript("OnMouseDown", function(self)
        local y = cursorY(self)
        local top = self:GetTop()
        if not y or not ns.usable(top) or not top then
            return
        end
        local page = tonumber(scroll:GetHeight()) or 0
        if y > top - (self.thumbY or 0) then
            S.scrollTo(scroll, (scroll.offset or 0) - page)
        elseif y < top - (self.thumbY or 0) - (self.thumbH or 0) then
            S.scrollTo(scroll, (scroll.offset or 0) + page)
        end
    end)

    bar:Hide()

    return bar
end

-- ---------------------------------------------------------------------
-- Added for ForeverGuild
-- ---------------------------------------------------------------------

-- Roles, in the order the addon always lists them. The colours are the
-- conventional ones (tank blue, healer green, damage red), muted to sit
-- on the dark panels.
S.roleOrder = { "T", "H", "D" }
-- The English keys; S.roleLabel[role] reads them in the player's language
-- (looked up on every read, so it follows the Language setting).
local ROLE_KEYS = { T = ns.Lkey("Tank"), H = ns.Lkey("Healer"), D = ns.Lkey("DPS") }
S.roleLabel = setmetatable({}, {
    __index = function(_, role)
        local key = ROLE_KEYS[role]

        return key and L[key] or nil
    end,
})
S.roleColour = {
    T = { 0.42, 0.66, 1.00, 1 },
    H = { 0.45, 0.86, 0.48, 1 },
    D = { 1.00, 0.45, 0.40, 1 },
}
S.roleHex = { T = "|cff6ba8ff", H = "|cff73db7a", D = "|cffff7366" }

-- The group finder's role icons: one 64x64 sheet, the three icons cut
-- out of it by pixel coordinates (left, right, top, bottom). A client
-- without the file draws nothing where the icon would be; the coloured
-- label beside it still says the role.
local ROLE_ICONS = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_CUT = {
    T = "0:19:22:41",
    H = "20:39:1:20",
    D = "20:39:22:41",
}
local ROLE_ICON_SIZE = 14

-- Lining names up, the same way in every list that shows members: the
-- icon goes in a list column of its own, immediately before the name
-- column, never into the name's own cell. A member with no role leaves
-- that column empty, and their name still starts where everyone else's
-- does. Nothing else lines up: no inline texture is transparent (a blank
-- cut of the sheet still draws), and spaces never add up to an icon's
-- width in every font and locale.
--
--     list:SetColumns({ S.ROLE_COLUMN, { width = 150 }, ... })
--     cells  = { S.roleIcon(role), name, ... }   -- roleIcon is "" for none
--     header = { "", "Name", ... }               -- "Name" over the names
--
-- A message row meant to line up with the names starts with "" too.
-- 22 wide because UI.newList keeps 6 px between cells: the 14 px icon
-- gets 16, and is never cut to an ellipsis. 2.0's 20 px rows keep it:
-- the icon sits centred with 3 px above and below. Shared, so never
-- written to.
S.ROLE_COLUMN = { width = 22 }

--- The role's icon as an inline texture for a fontstring's text, or ""
--- for no role. size in pixels, 14 by default (a list row is 20 high).
function S.roleIcon(role, size)
    local cut = role and ROLE_CUT[role]
    if not cut then
        return ""
    end

    -- Whole pixels: "%d" refuses a fraction on some Lua builds.
    size = math.floor((tonumber(size) or ROLE_ICON_SIZE) + 0.5)

    return string.format("|T%s:%d:%d:0:0:64:64:%s|t", ROLE_ICONS, size, size, cut)
end

--- The icon and "Tank" in its colour, or a dim dash for no role.
function S.roleText(role)
    if role and S.roleLabel[role] then
        return S.roleIcon(role) .. " " .. S.roleHex[role] .. S.roleLabel[role] .. "|r"
    end

    return S.hex.dim .. "—|r"
end
