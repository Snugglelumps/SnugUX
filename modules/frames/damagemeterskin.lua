--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Damage meter skin
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- Blizzard's damage meter in SnugUX's look: flat bars on a faint black
-- background, like the cast bar, with the small white font. Blizzard still
-- colours each bar (by class, or its own colours), since it does that by
-- tinting the fill and our fill is plain white.
--
-- Each row is skinned when the meter's list hands it out, and again whenever
-- Blizzard redoes its style (the meter's Style setting). That covers every
-- window, the "you" row pinned at the bottom, and windows opened later.
-- Hiding the header and background is Blizzard Frames' job (blizzframes.lua).
-- Tradeoff: turning it off needs a reload; Blizzard's art isn't put back.

local BAR = "Interface\\Buttons\\WHITE8X8"
local ICON_CROP = 0.08 -- trims the class icon's own border
local WINDOWS = 3      -- the most meter windows Blizzard allows

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.declareModule("damagemeterskin", {
    group = "frames",
    title = "Damage Meter Skin",
    blurb = "Blizzard's damage meter with flat bars and SnugUX's font.",
})

module:checkbox("skin", {
    label   = "Skin the Damage Meter",
    tooltip = "Turning it off needs a reload.",
    default = true,
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function skinRow(row)
    local bar = row.StatusBar
    -- The new fill starts white, so Blizzard's tint is carried over by hand. Its
    -- own UpdateStatusBarColor saves the colour on the row, and saved by us that
    -- taints the meter: it errors in a big group.
    local r, g, b = bar:GetStatusBarTexture():GetVertexColor()
    bar:SetStatusBarTexture(BAR)
    bar:GetStatusBarTexture():SetVertexColor(r, g, b)

    bar.Background:SetColorTexture(0, 0, 0, 0.3)
    bar.BackgroundEdge:SetColorTexture(0, 0, 0, 0)

    -- Outlined, so white text still reads on a pale bar
    for _, text in ipairs({ bar.Name, bar.Value }) do
        text:SetFontObject(GameFontHighlightSmall)
        local font, size = text:GetFont()
        text:SetFont(font, size, "OUTLINE")
    end
    row.Icon.Icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)

    -- Once per row: Blizzard's style change puts its own art back
    if not row.snugSkinned then
        row.snugSkinned = true
        hooksecurefunc(row, "UpdateStyle", skinRow)
    end
end

-- Every row the window has now, and every one it hands out after
local function skinWindow(window)
    if window == nil or window.snugSkinned then return end
    window.snugSkinned = true

    local scrollBox = window:GetScrollBox()
    scrollBox:ForEachFrame(skinRow)
    ScrollUtil.AddAcquiredFrameCallback(scrollBox, function(_, row) skinRow(row) end, window)
    skinRow(window.MinimizeContainer.LocalPlayerEntry)
end

local function skinMeter()
    if not S.settings.damagemeterskin.skin then return end

    for i = 1, WINDOWS do
        skinWindow(_G["DamageMeterSessionWindow" .. i])
    end

    -- Windows opened later, from the meter's settings menu
    hooksecurefunc(DamageMeter, "SetupSessionWindow", function(_, index)
        skinWindow(_G["DamageMeterSessionWindow" .. index])
    end)
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.playerLogin(skinMeter)
