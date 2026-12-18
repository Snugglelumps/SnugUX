--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Emote clover
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- One key (Key Bindings > AddOns > SnugUX). Hold it: a clover of emotes
-- opens in the middle of the screen, three petals, one per feeling:
--   Joy     up          energy: cheer, laugh, dance...
--   Warmth  down right  toward someone: wave, bow, thank...
--   Quiet   down left   inward: sigh, ponder, look round...
-- Point the cursor: the emote nearest that direction lights up, and its
-- petal with it. Let go: you do it. Let go near the middle: nothing.
--
-- Direction only, distance doesn't matter past the middle, so you aim at a
-- feeling and overshooting is fine. The game can't move your cursor to the
-- middle, so press with it near there: pressed far off, something's
-- already lit, and letting go does it.
--
-- An entry is a game emote (emote = "WAVE": the animation plays, at your
-- target if you have one) or your own text (say = "...": posted as a custom
-- emote, "Name tips their hat."), marked with ... in its corner. Custom
-- text has no animation, the game doesn't let us add one.
--
-- Emotes aren't protected, so none of this needs secure code: works in
-- combat too. (Midnight may block custom text mid-encounter in instances.)
--
-- Looks Blizzard's, gold rims and gold labels. Ours: the petals' tints and
-- the XP bar's gradient round the lit emote.

S.emotes = {}

-- Edit these. Six per petal reads best, first one is the most anticlockwise.
-- icon is a name from Interface\Icons; one that doesn't exist shows a "?".
local PETALS = {
    {
        name = "Joy", angle = 0, color = { 0.95, 0.72, 0.29 },
        { label = "Cheer",   emote = "CHEER",   icon = "Ability_Warrior_BattleShout" },
        { label = "Laugh",   emote = "LAUGH",   icon = "Achievement_Halloween_Smiley_01" },
        { label = "Dance",   emote = "DANCE",   icon = "INV_Misc_Toy_07" },
        { label = "Applaud", emote = "APPLAUD", icon = "Spell_Holy_SurgeOfLight" },
        { label = "Flex",    emote = "FLEX",    icon = "Ability_Warrior_StrengthOfArms" },
        { label = "Wink",    emote = "WINK",    icon = "Spell_Shadow_Charm" },
    },
    {
        name = "Warmth", angle = 120, color = { 1.00, 0.47, 0.44 },
        { label = "Wave",    emote = "WAVE",    icon = "Ability_Warrior_Rally" },
        { label = "Hello",   emote = "HELLO",   icon = "Spell_Holy_HolyBolt" },
        { label = "Bow",     emote = "BOW",     icon = "Spell_Holy_PrayerOfHealing" },
        { label = "Thank",   emote = "THANK",   icon = "Spell_Holy_Heal" },
        { label = "Hug",     emote = "HUG",     icon = "INV_ValentinesCandy" },
        { label = "Tip hat", say = "tips their hat.", icon = "Ability_Rogue_Disguise" },
    },
    {
        name = "Quiet", angle = 240, color = { 0.50, 0.65, 0.85 },
        { label = "Sigh",       emote = "SIGH",  icon = "Spell_Nature_Sleep" },
        { label = "Slow nod",   say = "nods slowly.", icon = "Spell_Holy_PowerWordShield" },
        { label = "Ponder",     say = "taps their chin, thinking it over.", icon = "INV_Misc_Note_01" },
        { label = "Look round", say = "glances around, taking it all in.", icon = "INV_Misc_Spyglass_03" },
        { label = "Stretch",    say = "stretches with a quiet yawn.", icon = "Spell_Nature_Polymorph" },
        { label = "Shy",        emote = "SHY",   icon = "Spell_Shadow_Charm" },
    },
}

local RADIUS   = 300  -- middle of the screen to the icons
local ICON     = 42
local SPREAD   = 16   -- degrees between icons in a petal
local DEADZONE = 60   -- the cursor this close to the middle: nothing
local HUB      = 150  -- the round plate in the middle

local RIM      = 3    -- gold rim round icons and the plate
local LIT_RIM  = 5    -- the gradient rim round the lit one
local LIT_GROW = 6    -- the lit icon grows this much

-- Each petal: a tinted band from just inside the icons to just past their labels
local PETAL_IN   = ICON * 0.9
local PETAL_OUT  = ICON * 0.95 + 26
local NAME_OUT   = PETAL_OUT + 16     -- its name, past the band
local PETAL_FILL = 0.09
local PETAL_EDGE = 0.35
local SLICE      = 4                  -- degrees per piece of the band
local DIM_PETAL  = 0.45               -- petals you're not pointing into, emotes and all

local CIRCLE    = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local UNKNOWN   = "Interface\\Icons\\INV_Misc_QuestionMark"
local RIM_COLOR = { 0.42, 0.33, 0.13, 1 }   -- Blizzard's dark gold
local PLATE     = { 0.05, 0.06, 0.08, 0.88 }
local litTop    = CreateColor(0.337, 0.388, 1.000, 1)   -- #5663FF, the XP bar's
local litBottom = CreateColor(0.776, 0.380, 1.000, 1)   -- #C661FF

-- Key Bindings menu text. The game looks these up by these global names.
BINDING_HEADER_SNUGUX      = "SnugUX"
BINDING_NAME_SNUGUX_EMOTES = "Emote Clover"

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("emotes", {
    group = "qol",
    title = "Emote Clover",
    blurb = "Hold a key for a clover of emotes, point at one, let go. Key under Key Bindings > AddOns.",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing helpers
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Angles here: 0 is straight up, growing clockwise, in degrees
local function at(angle, radius)
    local a = math.rad(angle)
    return math.sin(a) * radius, math.cos(a) * radius
end

-- The whole screen, holding everything round its middle
local wheel = CreateFrame("Frame", nil, UIParent)
wheel:SetAllPoints()
wheel:SetFrameStrata("DIALOG")
wheel:Hide()

-- A round texture of this size, centred on frame
local function disc(frame, layer, size)
    local tex = frame:CreateTexture(nil, layer)
    tex:SetSize(size, size)
    tex:SetPoint("CENTER")
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
    return tex
end

-- A flat colour stretched to any four corners (x, y from the screen's
-- middle), so slices of a band meet edge to edge. It's a 1px square at the
-- middle, each corner pulled out to where it's wanted.
local function quad(frame, color, alpha, outerA, innerA, outerB, innerB)
    local tex = frame:CreateTexture(nil, "BACKGROUND")
    tex:SetSize(1, 1)
    tex:SetPoint("CENTER", wheel, "CENTER")
    tex:SetColorTexture(color[1], color[2], color[3], alpha)
    -- corners: 1 upper left, 2 lower left, 3 upper right, 4 lower right
    tex:SetVertexOffset(1, outerA[1] + 0.5, outerA[2] - 0.5)
    tex:SetVertexOffset(2, innerA[1] + 0.5, innerA[2] + 0.5)
    tex:SetVertexOffset(3, outerB[1] - 0.5, outerB[2] - 0.5)
    tex:SetVertexOffset(4, innerB[1] - 0.5, innerB[2] + 0.5)
end

local function line(frame, color, alpha, a, b)
    local l = frame:CreateLine(nil, "BORDER")
    l:SetThickness(1)
    l:SetColorTexture(color[1], color[2], color[3], alpha)
    l:SetStartPoint("CENTER", wheel, a[1], a[2])
    l:SetEndPoint("CENTER", wheel, b[1], b[2])
end

-- A petal's band: from angle `from` to `to`, between radius r1 and r2.
-- Filled in slices, edged with thin lines.
local function band(frame, color, from, to, r1, r2)
    local slices = math.ceil((to - from) / SLICE)
    local step = (to - from) / slices
    for n = 0, slices - 1 do
        local a, b = from + n * step, from + (n + 1) * step
        local oa, ia = { at(a, r2) }, { at(a, r1) }
        local ob, ib = { at(b, r2) }, { at(b, r1) }
        quad(frame, color, PETAL_FILL, oa, ia, ob, ib)
        line(frame, color, PETAL_EDGE, oa, ob)
        line(frame, color, PETAL_EDGE, ia, ib)
    end
    line(frame, color, PETAL_EDGE, { at(from, r1) }, { at(from, r2) })
    line(frame, color, PETAL_EDGE, { at(to, r1) }, { at(to, r2) })
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The clover, built once: it's always in the same place
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local emotes = {} -- every emote: its entry, petal, angle and frame

local function newEmote(petal, entry, angle)
    local frame = CreateFrame("Frame", nil, petal.frame)
    frame:SetSize(ICON, ICON)
    frame:SetPoint("CENTER", wheel, "CENTER", at(angle, RADIUS))

    frame.rim = disc(frame, "BACKGROUND", ICON + 2 * RIM)
    frame.rim:SetColorTexture(unpack(RIM_COLOR))

    frame.lit = disc(frame, "BORDER", ICON + 2 * LIT_RIM)
    frame.lit:SetColorTexture(1, 1, 1, 1)
    frame.lit:SetGradient("VERTICAL", litBottom, litTop)
    frame.lit:Hide()

    frame.icon = disc(frame, "ARTWORK", ICON)
    local path = "Interface\\Icons\\" .. entry.icon
    frame.icon:SetTexture(GetFileIDFromPath(path) and path or UNKNOWN)

    frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.label:SetPoint("TOP", frame, "BOTTOM", 0, -RIM - 2)
    frame.label:SetText(entry.label)

    if entry.say then
        local badge = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge:SetPoint("CENTER", frame, "BOTTOMRIGHT", -2, 2)
        badge:SetText("...")
    end

    table.insert(emotes, { entry = entry, petal = petal, angle = angle % 360, frame = frame })
end

for _, petal in ipairs(PETALS) do
    petal.frame = CreateFrame("Frame", nil, wheel)
    petal.frame:SetAllPoints()

    local count = #petal
    local half = ((count - 1) * SPREAD + SPREAD * 1.1) / 2
    band(petal.frame, petal.color, petal.angle - half, petal.angle + half,
        RADIUS - PETAL_IN, RADIUS + PETAL_OUT)

    local name = petal.frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    name:SetPoint("CENTER", wheel, "CENTER", at(petal.angle, RADIUS + NAME_OUT))
    name:SetText(petal.name:upper())
    name:SetTextColor(unpack(petal.color))

    for i, entry in ipairs(petal) do
        newEmote(petal, entry, petal.angle + (i - 1 - (count - 1) / 2) * SPREAD)
    end
end

-- The plate in the middle reads back the lit emote
local hub = CreateFrame("Frame", nil, wheel)
hub:SetSize(HUB, HUB)
hub:SetPoint("CENTER")
disc(hub, "BACKGROUND", HUB + 2 * RIM):SetColorTexture(unpack(RIM_COLOR))
disc(hub, "BORDER", HUB):SetColorTexture(unpack(PLATE))

hub.family = hub:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hub.family:SetPoint("BOTTOM", hub, "CENTER", 0, 8)
hub.emote = hub:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
hub.emote:SetPoint("CENTER")
hub.hint = hub:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hub.hint:SetPoint("TOP", hub, "CENTER", 0, -12)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Pointing and doing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local lit -- the lit emote, or nil

local function grow(e, on)
    local size = ICON + (on and LIT_GROW or 0)
    e.frame.icon:SetSize(size, size)
    e.frame.rim:SetSize(size + 2 * RIM, size + 2 * RIM)
    e.frame.lit:SetSize(size + 2 * LIT_RIM, size + 2 * LIT_RIM)
    e.frame.lit:SetShown(on)
end

-- Lights one emote and its petal, dims the rest, reads it back in the
-- middle. nil: none, everything bright.
local function light(e)
    if lit then grow(lit, false) end
    lit = e
    if e then grow(e, true) end

    for _, petal in ipairs(PETALS) do
        petal.frame:SetAlpha((e == nil or e.petal == petal) and 1 or DIM_PETAL)
    end

    if e then
        hub.family:SetText(e.petal.name:upper())
        hub.family:SetTextColor(unpack(e.petal.color))
        hub.emote:SetText(e.entry.label)
        hub.hint:SetText(e.entry.say and "your own text" or "")
    else
        hub.family:SetText("")
        hub.emote:SetText("")
        hub.hint:SetText("point at a feeling")
    end
end

-- The emote nearest the cursor's direction from the middle, or nil in the dead zone
local function pointedAt()
    local scale = wheel:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local cx, cy = wheel:GetCenter()
    local dx, dy = x / scale - cx, y / scale - cy
    if dx * dx + dy * dy < DEADZONE * DEADZONE then return nil end

    local angle = math.deg(math.atan2(dx, dy)) % 360
    local best, bestGap
    for _, e in ipairs(emotes) do
        local gap = math.abs(angle - e.angle)
        gap = math.min(gap, 360 - gap)
        if best == nil or gap < bestGap then best, bestGap = e, gap end
    end
    return best
end

wheel:SetScript("OnUpdate", function()
    local e = pointedAt()
    if e ~= lit then light(e) end
end)

local function open()
    light(nil)
    wheel:Show()
end

local function close()
    wheel:Hide()
    if lit == nil then return end

    if lit.entry.emote then
        DoEmote(lit.entry.emote)
    else
        SendChatMessage(lit.entry.say, "EMOTE")
    end
end

-- Bindings.xml calls this on key down and key up
function S.emotes.key(keystate)
    if not S.settings.emotes.enabled then return end
    if keystate == "down" then
        open()
    else
        close()
    end
end
