--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Cast bar
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- Your casts and channels, right over the swing timer, which is out of sight
-- meanwhile but keeps counting. A cast fills, a channel drains.
--
-- Its settings live on the Bars page, under Cast Bar Stuff (load it right
-- after swingtimer.lua).

local SPARK_WIDTH = 16

-- gradient, left to right
local castStart   = CreateColor(0.247, 0.784, 0.784, 1)   -- #3FC8C8, bars.lua's teal
local gradientEnd = CreateColor(0.776, 0.380, 1.000, 1)   -- #C661FF

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.partOf("bars")

module:checkbox("castBar", {
    label   = "Enable SnugUX Cast Bar",
    tooltip = "Your casts and channels, in the swing timer's place.",
    default = true,
})

module:checkbox("blizzCastBar", {
    label   = "Disable Blizzard's Cast Bar",
    tooltip = "Bringing Blizzard's back needs a reload.",
    default = true,
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The bar
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local swingTimer = SnugUXSwingTimer

local bar = CreateFrame("Frame", "SnugUXCastBar", UIParent)
bar:SetFrameStrata("LOW")
bar:SetAllPoints(swingTimer)
bar:Hide()

local bg = bar:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints(bar)
bg:SetTexture("Interface\\Buttons\\WHITE8X8")
bg:SetVertexColor(0, 0, 0, .3)

local fill = bar:CreateTexture(nil, "ARTWORK")
fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
fill:SetColorTexture(1, 1, 1, 1)
fill:SetGradient("HORIZONTAL", castStart, gradientEnd)

-- Blizzard's cast bar spark, on the fill's leading edge
local spark = bar:CreateTexture(nil, "OVERLAY")
spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
spark:SetBlendMode("ADD")
spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)

local leftText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
leftText:SetPoint("LEFT", bar, "LEFT", 6, 0)

local rightText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rightText:SetPoint("RIGHT", bar, "RIGHT", -6, 0)

local startTime, endTime = 0, 1
local channeling = false

bar:SetScript("OnShow", function() swingTimer:SetAlpha(0) end)
bar:SetScript("OnHide", function() swingTimer:SetAlpha(1) end)

bar:SetScript("OnUpdate", function(self)
    local left = endTime - GetTime()
    if left <= 0 then
        self:Hide()
        return
    end

    local pct = math.min(left / (endTime - startTime), 1)
    if not channeling then pct = 1 - pct end

    fill:SetWidth(math.max(1, self:GetWidth() * pct))
    rightText:SetText(string.format("%.1f", left))
end)

local function applyHeight()
    spark:SetSize(SPARK_WIDTH, S.settings.bars.height * 2)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Whatever you're casting right now goes on the bar, or nothing does
local function readCast()
    local name, _, _, startMs, endMs = UnitCastingInfo("player")
    channeling = false

    if not name then
        name, _, _, startMs, endMs = UnitChannelInfo("player")
        channeling = true
    end

    if not name or not S.settings.bars.castBar then
        bar:Hide()
        return
    end

    startTime, endTime = startMs / 1000, endMs / 1000
    leftText:SetText(name)
    bar:Show()
end

local function onCast(_, unit)
    if unit == "player" then readCast() end
end

-- Without its events, Blizzard's bar never hears of a cast. Hiding it alone
-- wouldn't last, it shows itself on every cast.
-- Tradeoff: there's no giving the events back short of a reload.
local function silenceBlizzCastBar()
    PlayerCastingBarFrame:UnregisterAllEvents()
    PlayerCastingBarFrame:Hide()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Registrations
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.controls.bars.height:onChange(applyHeight)
S.controls.bars.castBar:onChange(readCast)
S.controls.bars.blizzCastBar:onChange(function(disable)
    if disable then silenceBlizzCastBar() else S.core.requestReload() end
end)

S.register.playerLogin(applyHeight)
S.register.playerLogin(function()
    if S.settings.bars.blizzCastBar then silenceBlizzCastBar() end
end)

S.register.event("UNIT_SPELLCAST_START",          onCast)
S.register.event("UNIT_SPELLCAST_DELAYED",        onCast)   -- pushed back by a hit
S.register.event("UNIT_SPELLCAST_STOP",           onCast)   -- finished or interrupted
S.register.event("UNIT_SPELLCAST_CHANNEL_START",  onCast)
S.register.event("UNIT_SPELLCAST_CHANNEL_UPDATE", onCast)
S.register.event("UNIT_SPELLCAST_CHANNEL_STOP",   onCast)
