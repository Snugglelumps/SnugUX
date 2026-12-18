--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  SnugCard: the look the corner trackers share
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- One copy in each addon that uses it (SnugUX and Tier Zero),
-- the same file in each, so every one of them works alone. Change one, copy it
-- over the others. It registers nothing and needs nothing but the game.
--
-- A card: a soft see-through panel with a faint edge, its accent colour
-- glowing lightly down from the top and down its left edge, a framed icon, a title, a line under it, and a note top
-- right. Click the header to fold the card to just that; it's remembered.
-- The body under the header is the addon's to fill.
--
-- Placing: with SnugUX on, a card joins its dock (trackerdock.lua) and the
-- whole stack drags as one. Without it, the card goes where its addon last
-- saved it and drags on its own.

local _, ns = ...

local Card = {}
ns.Card = Card

Card.WIDTH = 300
Card.EDGE = 12                          -- the card's sides to what's in it
Card.INNER = Card.WIDTH - 2 * Card.EDGE
Card.SECTION = 20                       -- a section header and the gap under it
local HEADER = 54
local ICON = 34
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR = "Interface\\TargetingFrame\\UI-StatusBar"
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local FILL_SPEED = 5                    -- how fast bars slide: higher is snappier

Card.GOLD = CreateColor(1, 0.82, 0.2, 1)
Card.GREEN = CreateColor(0.5, 0.9, 0.5, 1)
Card.CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
Card.CROSS = "Interface\\RaidFrame\\ReadyCheck-NotReady"

-- SetGradient needs colours with alpha, and the game's own often have none
function Card.color(c, alpha)
    return CreateColor(c.r, c.g, c.b, alpha or 1)
end

function Card.gradient(parent, layer, orientation, from, to, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetColorTexture(1, 1, 1, 1)
    tex:SetGradient(orientation, from, to)
    return tex
end
local gradient = Card.gradient

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Moving
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function dock()
    return SnugUX and SnugUX.dock
end

local function startMoving(card)
    if card.docked then dock().startMoving() else card:StartMoving() end
end

-- Alone, it's saved by its top left corner, so it grows down after a reload
local function stopMoving(card)
    if card.docked then
        dock().stopMoving()
        return
    end
    card:StopMovingOrSizing()
    card.saved.at = { card:GetLeft(), card:GetTop() - UIParent:GetHeight() }
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", UIParent, "TOPLEFT", card.saved.at[1], card.saved.at[2])
end

-- Dragging this frame drags the card, or the dock it's in
function Card.dragsCard(frame, card)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() startMoving(card) end)
    frame:SetScript("OnDragStop", function() stopMoving(card) end)
end

-- Into SnugUX's dock at this place in the stack, or alone at the saved spot
-- (at, { x, y } from the top left, the first time)
function Card.place(card, order, at)
    if dock() and dock().add(card, order) then
        card.docked = true
        return
    end
    card.saved.at = card.saved.at or at
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", UIParent, "TOPLEFT", card.saved.at[1], card.saved.at[2])
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Small pieces
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- An icon cropped of its own border, in a thin frame: frame.icon, frame:border(colour)
function Card.icon(parent, size)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(size + 2, size + 2)
    frame:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("TOPLEFT", 1, -1)
    frame.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    function frame:border(color)
        self:SetBackdropBorderColor(color.r, color.g, color.b, color.a or 1)
    end
    frame:border(CreateColor(0, 0, 0, 1))
    return frame
end

-- Small gold capitals y down the parent, and a line fading out to the right
function Card.section(parent, text, y)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", Card.EDGE, -y)
    label:SetText(text:upper())
    label:SetTextColor(Card.GOLD:GetRGB())
    local line = gradient(parent, "ARTWORK", "HORIZONTAL", Card.color(Card.GOLD, 0.3), Card.color(Card.GOLD, 0))
    line:SetHeight(1)
    line:SetPoint("LEFT", label, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", -Card.EDGE, 0)
    return label
end

-- One segment per step, filled from the left: pips:set(have, colour)
function Card.pips(parent, count, width, height)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, height)
    local gap = 3
    local each = (width - gap * (count - 1)) / count
    holder.pips = {}
    for i = 1, count do
        local pip = holder:CreateTexture(nil, "ARTWORK")
        pip:SetSize(each, height)
        pip:SetPoint("LEFT", (i - 1) * (each + gap), 0)
        holder.pips[i] = pip
    end
    function holder:set(have, color)
        for i, pip in ipairs(self.pips) do
            if i <= have then
                pip:SetColorTexture(color.r, color.g, color.b, 1)
            else
                pip:SetColorTexture(0.18, 0.18, 0.18, 0.9)
            end
        end
    end
    return holder
end

-- A glassy bar: a thin black frame, the fill shaded dark to bright, a shine
-- over its top half, a spark at its end and text in the middle. It slides to
-- its value. bar:set(value, max, text, colour), bar:empty() to slide up again.
function Card.bar(parent, width, height)
    local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    holder:SetSize(width, height)
    holder:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    holder:SetBackdropColor(0, 0, 0, 0.55)
    holder:SetBackdropBorderColor(0, 0, 0, 0.9)

    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(BAR)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)

    local shine = gradient(bar, "OVERLAY", "VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.16), 1)
    shine:SetPoint("TOPLEFT")
    shine:SetPoint("TOPRIGHT")
    shine:SetHeight(height / 2)

    local spark = bar:CreateTexture(nil, "OVERLAY", nil, 2)
    spark:SetTexture(SPARK)
    spark:SetBlendMode("ADD")
    spark:SetSize(12, height * 2)
    spark:Hide()

    holder.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    holder.text:SetPoint("CENTER")
    holder.text:SetShadowOffset(1, -1)

    local shown, target, max = 0, 0, 1
    bar:SetScript("OnUpdate", function(self, elapsed)
        local gap = target - shown
        if math.abs(gap) < max * 0.001 then
            shown = target
        else
            shown = shown + gap * math.min(1, elapsed * FILL_SPEED)
        end
        self:SetValue(shown)
        local part = shown / max
        spark:SetShown(part > 0.01 and part < 0.99)
        spark:SetPoint("CENTER", self, "LEFT", self:GetWidth() * part, 0)
    end)

    function holder:set(value, maxValue, text, color)
        max, target = math.max(maxValue, 1), value
        bar:SetMinMaxValues(0, max)
        self.text:SetText(text or "")
        bar:GetStatusBarTexture():SetGradient("HORIZONTAL",
            CreateColor(color.r * 0.55, color.g * 0.55, color.b * 0.55, 1), Card.color(color))
    end
    function holder:empty()
        shown = 0
        bar:SetValue(0)
    end
    return holder
end

-- A row: framed icon, a name, a line under it, a note top right and a check
-- at the right. Lit on hover, drags the card, and row:flash() glows it gold.
-- row.iconFrame, row.name, row.sub, row.note, row.check
function Card.row(parent, card, height, iconSize)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(Card.INNER + 8, height)

    local hover = gradient(row, "HIGHLIGHT", "HORIZONTAL", CreateColor(1, 1, 1, 0.08), CreateColor(1, 1, 1, 0))
    hover:SetAllPoints()

    local flash = gradient(row, "OVERLAY", "HORIZONTAL", Card.color(Card.GOLD, 0.6), Card.color(Card.GOLD, 0))
    flash:SetAllPoints()
    flash:Hide()
    local glow = row:CreateAnimationGroup()
    glow:SetScript("OnPlay", function() flash:Show() end)
    glow:SetScript("OnFinished", function() flash:Hide() end)
    local up = glow:CreateAnimation("Alpha")
    up:SetTarget(flash)
    up:SetFromAlpha(0)
    up:SetToAlpha(1)
    up:SetDuration(0.2)
    local down = glow:CreateAnimation("Alpha")
    down:SetTarget(flash)
    down:SetFromAlpha(1)
    down:SetToAlpha(0)
    down:SetDuration(1.4)
    down:SetStartDelay(0.2)
    function row:flash() glow:Play() end

    row.iconFrame = Card.icon(row, iconSize)
    row.iconFrame:SetPoint("LEFT", 4, 0)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.iconFrame, "TOPRIGHT", 8, -1)
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.note:SetPoint("TOPRIGHT", -8, -4)

    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
    row.sub:SetPoint("RIGHT", -28, 0)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetWordWrap(false)

    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetSize(16, 16)
    row.check:SetPoint("RIGHT", -6, 0)
    row.check:SetTexture(Card.CHECK)

    Card.dragsCard(row, card)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The card
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function fold(card)
    local open = not card.saved.collapsed
    card.body:SetShown(open)
    card:SetHeight(HEADER + (open and card.bodyHeight or 0))
    card.fold:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
end

-- saved: a table kept between sessions, for collapsed and at.
-- card.iconFrame, card.title, card.sub, card.note, card.body
function Card.new(saved)
    local card = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    card:SetWidth(Card.WIDTH)
    card:SetMovable(true)
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card.saved = saved
    card.bodyHeight = 0
    Card.dragsCard(card, card)

    card:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    card:SetBackdropBorderColor(0, 0, 0, 0.35)
    local back = gradient(card, "BACKGROUND", "VERTICAL",
        CreateColor(0.02, 0.02, 0.025, 0.55), CreateColor(0.06, 0.05, 0.045, 0.6))
    back:SetPoint("TOPLEFT", 1, -1)
    back:SetPoint("BOTTOMRIGHT", -1, 1)

    -- the accent: a glow down from the top, a stripe down the left edge
    card.glow = card:CreateTexture(nil, "BACKGROUND", nil, 2)
    card.glow:SetColorTexture(1, 1, 1, 1)
    card.glow:SetPoint("TOPLEFT", 1, -1)
    card.glow:SetPoint("TOPRIGHT", -1, -1)
    card.glow:SetHeight(HEADER + 16)
    card.stripe = card:CreateTexture(nil, "BORDER")
    card.stripe:SetColorTexture(1, 1, 1, 1)
    card.stripe:SetPoint("TOPLEFT", 1, -1)
    card.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    card.stripe:SetWidth(2)
    local shine = card:CreateTexture(nil, "BORDER")
    shine:SetColorTexture(1, 1, 1, 0.04)
    shine:SetPoint("TOPLEFT", 1, -1)
    shine:SetPoint("TOPRIGHT", -1, -1)
    shine:SetHeight(1)

    local header = CreateFrame("Button", nil, card)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER)
    header:SetScript("OnClick", function()
        saved.collapsed = not saved.collapsed
        fold(card)
    end)
    Card.dragsCard(header, card)

    card.iconFrame = Card.icon(header, ICON)
    card.iconFrame:SetPoint("LEFT", Card.EDGE, 0)

    card.note = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.note:SetPoint("TOPRIGHT", -26, -12)

    card.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.title:SetPoint("TOPLEFT", card.iconFrame, "TOPRIGHT", 10, -2)
    card.title:SetPoint("RIGHT", card.note, "LEFT", -6, 0)
    card.title:SetJustifyH("LEFT")
    card.title:SetWordWrap(false)
    card.title:SetShadowOffset(1, -1)

    card.sub = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.sub:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
    card.sub:SetPoint("RIGHT", -Card.EDGE, 0)
    card.sub:SetJustifyH("LEFT")
    card.sub:SetWordWrap(false)

    card.fold = header:CreateTexture(nil, "OVERLAY")
    card.fold:SetSize(12, 12)
    card.fold:SetPoint("TOPRIGHT", -8, -9)
    card.fold:SetAlpha(0.5)

    card.body = CreateFrame("Frame", nil, card)
    card.body:SetPoint("TOPLEFT", 0, -HEADER)
    card.body:SetPoint("TOPRIGHT", 0, -HEADER)
    card.body:SetHeight(1)

    local fadeIn = card:CreateAnimationGroup()
    local alpha = fadeIn:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0)
    alpha:SetToAlpha(1)
    alpha:SetDuration(0.25)
    alpha:SetSmoothing("OUT")
    card:SetScript("OnShow", function() fadeIn:Play() end)

    -- Its colour: the glow, the stripe, the title and the icon's frame
    function card:setAccent(color)
        self.glow:SetGradient("VERTICAL", Card.color(color, 0), Card.color(color, 0.08))
        self.stripe:SetGradient("VERTICAL", Card.color(color, 0), Card.color(color, 0.45))
        self.title:SetTextColor(color.r, color.g, color.b)
        self.iconFrame:border(color)
    end

    -- How tall the body is, laid out from its top
    function card:setBodyHeight(height)
        self.bodyHeight = height
        self.body:SetHeight(math.max(height, 1))
        fold(self)
    end

    card:setAccent(Card.GOLD)
    fold(card)
    return card
end
