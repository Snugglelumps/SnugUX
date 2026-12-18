--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Swing timer
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- A bar under action bar 1, always as wide as it, in the XP bar's style. It
-- fills from each main hand swing or ranged shot to when the next one's due,
-- a spark riding its edge and the time left on the right.
--
-- Forever tells us itself: PLAYER_SWING fires on every swing and shot with
-- how long until the next one, so resets, parry haste and haste are all in
-- it. (The combat log, the usual way, is blocked for addons on Forever.)
-- Off hand swings are left out: one bar, one hand.
--
-- Full means ready. For a hunter in combat a full bar stays up, and combat
-- starting puts the shot bar up full: you haven't shot yet, so one's ready.
-- Otherwise it hides a moment after the last swing: anyone else only sees it
-- while they're shooting or wanding.
--
-- The windup, inferred like WeaponSwingTimer does: an Auto Shot ends in a
-- short cast that needs you standing still. So the last stretch of a shot
-- bar is shaded coral, and the spark turns coral crossing it. With Auto Shot
-- on, moving holds the bar at the start of the coral until you stand still
-- (moving mid-windup starts it over), and turning Auto Shot on with a shot
-- ready starts the windup. The next shot's PLAYER_SWING puts the bar right
-- whatever we guessed.
--
-- How long the windup is, we measure: each time the bar was held waiting on
-- you, the time from you stopping to the shot going is a real windup, your
-- latency in it too. The coral is the average of the last few, starting
-- from the game's half second. Kept for the session only.
--
-- Its setting lives on the Bars page, under Cast Bar Stuff (load it right
-- after bars.lua).

-- For now: which kinds the bar shows (to be settings later)
local SHOW_SWING = false
local SHOW_SHOT  = true

local IS_HUNTER = select(2, UnitClass("player")) == "HUNTER"

local GAP          = 4      -- between action bar 1 and the bar, like bars.lua's
local HIDE_AFTER   = 1.5    -- seconds it stays full when no swing follows (a hunter's, out of combat)
local SPARK_WIDTH  = 16
local WINDUP         = 0.5  -- the game's windup, until we've measured yours
local WINDUP_SAMPLES = 10   -- measured windups averaged
local WINDUP_MIN     = 0.1  -- a measurement outside these wasn't a plain windup
local WINDUP_MAX     = 1.5  -- (an Aimed Shot, a stall), so it's thrown away
local WINDUP_COLOR   = { 1.000, 0.467, 0.443 }   -- #FF7771, bars.lua's rep coral
local WINDUP_ALPHA   = 0.45 -- the coral shading on the bar's end

-- gradient, left to right: bars.lua's colours
local gradientEnd = CreateColor(0.776, 0.380, 1.000, 1)   -- #C661FF
local meleeStart  = CreateColor(1.000, 0.624, 0.000, 1)   -- #FF9F00, the notch orange
local rangedStart = CreateColor(0.337, 0.388, 1.000, 1)   -- #5663FF, the XP bar's

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.partOf("bars")

module:checkbox("swingTimer", {
    label   = "Enable Swing Timer",
    tooltip = "A bar under action bar 1 counting down to your next melee swing or ranged shot.",
    default = true,
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The bar
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Anchored at both ends, so it grows and shrinks with action bar 1
local bar = CreateFrame("Frame", "SnugUXSwingTimer", UIParent)
bar:SetFrameStrata("LOW")
bar:SetPoint("TOPLEFT",  MainActionBar, "BOTTOMLEFT",  0, -GAP)
bar:SetPoint("TOPRIGHT", MainActionBar, "BOTTOMRIGHT", 0, -GAP)
bar:Hide()

local bg = bar:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints(bar)
bg:SetTexture("Interface\\Buttons\\WHITE8X8")
bg:SetVertexColor(0, 0, 0, .3)

local fill = bar:CreateTexture(nil, "ARTWORK")
fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
fill:SetColorTexture(1, 1, 1, 1)

-- The windup's stretch at the bar's end, over the fill
local windupZone = bar:CreateTexture(nil, "ARTWORK", nil, 1)
windupZone:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
windupZone:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
windupZone:SetColorTexture(WINDUP_COLOR[1], WINDUP_COLOR[2], WINDUP_COLOR[3], WINDUP_ALPHA)

-- Blizzard's cast bar spark, on the fill's leading edge
local spark = bar:CreateTexture(nil, "OVERLAY")
spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
spark:SetBlendMode("ADD")
spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)

local leftText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
leftText:SetPoint("LEFT", bar, "LEFT", 6, 0)

local rightText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rightText:SetPoint("RIGHT", bar, "RIGHT", -6, 0)

local elapsed  = 0      -- seconds into this swing; held back while a shot can't go
local duration = 1      -- seconds this swing lasts, windup included
local windup   = 0      -- seconds of it that are the windup: WINDUP for shots, 0 for melee
local inCombat  = false
local repeating = false -- Auto Shot or Shoot is on
local moving    = false

local samples   = {}        -- your last measured windups, oldest first
local learned   = WINDUP    -- their average: the windup shot bars use
local stoppedAt = nil       -- when you stopped with the bar held waiting on you

local function applyHeight()
    local height = S.settings.bars.height
    bar:SetHeight(height)
    spark:SetSize(SPARK_WIDTH, height * 2)
end

bar:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt

    -- On the move with Auto Shot on, the windup waits at its start
    local windupStart = duration - windup
    if repeating and moving and elapsed > windupStart then
        elapsed = windupStart
    end

    local staysUp = IS_HUNTER and inCombat
    if not staysUp and elapsed >= duration + HIDE_AFTER then
        self:Hide()
        return
    end

    local pct = math.min(elapsed / duration, 1)
    fill:SetWidth(self:GetWidth() * pct)
    spark:SetShown(pct < 1)

    if elapsed > windupStart then
        spark:SetVertexColor(unpack(WINDUP_COLOR))
    else
        spark:SetVertexColor(1, 1, 1)
    end

    windupZone:SetWidth(self:GetWidth() * windup / duration)
    windupZone:SetShown(windup > 0)

    if pct < 1 then
        rightText:SetText(string.format("%.1f", duration - elapsed))
    else
        rightText:SetText("")
    end
end)

-- Puts a swing on the bar, counting up from empty
local function show(label, colorStart, seconds, windupSeconds)
    elapsed, duration, windup = 0, seconds, windupSeconds
    fill:SetGradient("HORIZONTAL", colorStart, gradientEnd)
    leftText:SetText(label)
    bar:Show()
end

local function isFull()
    return bar:IsShown() and elapsed >= duration
end

-- One real windup: kept if it looks like one, and the average follows
local function recordWindup(seconds)
    if seconds < WINDUP_MIN or seconds > WINDUP_MAX then return end

    table.insert(samples, seconds)
    if #samples > WINDUP_SAMPLES then table.remove(samples, 1) end

    local total = 0
    for _, s in ipairs(samples) do total = total + s end
    learned = total / #samples
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Swings, combat, Auto Shot, moving
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- swingDuration: seconds until the next swing of that kind
local function onSwing(_, swingDuration, swingType)
    if not S.settings.bars.swingTimer then return end
    -- hidden from addons, it'd error on every frame's maths: skip that swing
    if issecretvalue(swingDuration) or issecretvalue(swingType) then return end

    if SHOW_SWING and swingType == Enum.PlayerSwingType.MainHand then
        show("Swing", meleeStart, swingDuration, 0)
    elseif SHOW_SHOT and swingType == Enum.PlayerSwingType.Ranged then
        if stoppedAt then
            recordWindup(GetTime() - stoppedAt)
            stoppedAt = nil
        end
        show("Shot", rangedStart, swingDuration, learned)
    end
end

-- A fight starting: you haven't shot, so a shot's ready. Only the windup's
-- left of it, already done. Unless a shot's already counting: your opener.
local function onCombatStart()
    inCombat = true
    if not IS_HUNTER then return end
    if not S.settings.bars.swingTimer or not SHOW_SHOT then return end
    if bar:IsShown() and not isFull() then return end

    show("Shot", rangedStart, learned, learned)
    elapsed = learned
end

-- Stopping while the bar's held waiting on you: the windup starts now, so
-- the shot that follows measures it
local function onStoppedMoving()
    local held = bar:IsShown() and repeating and windup > 0 and elapsed >= duration - windup
    moving = false
    if held then stoppedAt = GetTime() end
end

-- Moving again before the shot: that windup never finished, nothing to measure
local function onStartedMoving()
    moving = true
    stoppedAt = nil
end

-- Auto Shot on with a shot ready: the windup starts
local function onRepeatStart()
    repeating = true
    if isFull() and windup > 0 then
        elapsed = duration - windup
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Registrations
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.controls.bars.height:onChange(applyHeight)
S.controls.bars.swingTimer:onChange(function(on)
    if not on then bar:Hide() end
end)

S.register.playerLogin(applyHeight)

S.register.event("PLAYER_SWING", onSwing)
S.register.event("PLAYER_REGEN_DISABLED", onCombatStart)
S.register.event("PLAYER_REGEN_ENABLED", function() inCombat = false end)
S.register.event("START_AUTOREPEAT_SPELL", onRepeatStart)
S.register.event("STOP_AUTOREPEAT_SPELL", function()
    repeating = false
    stoppedAt = nil
end)
S.register.event("PLAYER_STARTED_MOVING", onStartedMoving)
S.register.event("PLAYER_STOPPED_MOVING", onStoppedMoving)
