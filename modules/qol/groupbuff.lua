--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Group buff
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("groupbuff", {
    group = "qol",
    title = "Group Buff Key",
    blurb = "Shift-G casts Mark of the Wild on whoever in your group needs it next, with a Group Buff reminder on screen while anyone does.",
})

-- Moved here from SnugTools.

-- Buff queue: one key keeps your group in Mark of the Wild. Out of combat, every
-- TICK seconds the queue gains whoever needs it and drops whoever doesn't, and KEY
-- is pointed at the first valid person: alive and in the spell's range. Invalid
-- people go to the back of the queue.
-- When nobody needs it, KEY casts it on your mouseover.
--
-- Needing it: missing it, or under REFRESH_BELOW seconds left of your rank or
-- lower. A higher rank from someone else is left alone.
--
-- "Group Buff" glows a quarter of the way up the screen while anyone is in the
-- queue, with a gold bullet under it for each of them: grey and faint while
-- they're out of range or dead, and fading out once they're buffed. LINGER
-- seconds after the queue empties, the word fades too. Pressing the key when it
-- has nobody valid flashes the word red.
-- In combat the queue can't change, so bullets stay until combat ends.
local KEY = "SHIFT-G"
local TICK = 0.25
local REFRESH_BELOW = 10 * 60 -- seconds of buff left
local IDLE_SPELL = "Mark of the Wild"
local LINGER = 1.5 -- seconds the word stays after the queue empties

-- Mark of the Wild spell IDs from rank 1 up. Classic IDs; the known ranks matched on Forever.
local RANKS = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }

-- Flags
local inCombat = InCombatLockdown()
local roster = {} -- unit tokens: "player", "party1", "raid7"...
local myRank = 0  -- highest rank known, 0 = none
local queue = {}

S.register.event("PLAYER_REGEN_DISABLED", function() inCombat = true end)
S.register.event("PLAYER_REGEN_ENABLED", function() inCombat = false end)

local function ScanRoster()
    wipe(roster)
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do roster[#roster + 1] = "raid" .. i end
    else
        roster[1] = "player"
        for i = 1, GetNumSubgroupMembers() do roster[#roster + 1] = "party" .. i end
    end
end

local function LearnRank()
    myRank = 0
    for rank, spellID in ipairs(RANKS) do
        if C_SpellBook.IsSpellKnown(spellID) then myRank = rank end
    end
end

-- Guards
-- The game's own range check for the spell, the same one that greys out an
-- action button. It answers nil for anyone it can't check (offline, too far
-- away to see), which counts as out of range.
-- Replaces UnitDistanceSquared, which can answer "can't tell" (in instances, for
-- one), and that would leave everyone invalid and the key on mouseover.
local function InRange(unit)
    if UnitIsUnit(unit, "player") then return true end
    return C_Spell.IsSpellInRange(RANKS[myRank], unit) == true
end

local function IsValid(unit)
    return not UnitIsDeadOrGhost(unit) and InRange(unit)
end

-- Helpers

-- rank and seconds left of whichever rank the unit has, or 0, 0
local function FindBuff(unit)
    for i = 1, 40 do
        local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
        if not aura then return 0, 0 end
        local rank = tIndexOf(RANKS, aura.spellId)
        if rank then return rank, aura.expirationTime - GetTime() end
    end
    return 0, 0
end

local function NeedsBuff(unit)
    local rank, timeLeft = FindBuff(unit)
    return rank <= myRank and timeLeft < REFRESH_BELOW
end

-- Queue population: add whoever needs it, remove whoever doesn't. The dead don't.
local function UpdateQueue()
    for _, unit in ipairs(roster) do
        local needs = not UnitIsDeadOrGhost(unit) and NeedsBuff(unit)
        local index = tIndexOf(queue, unit)
        if needs and not index then
            queue[#queue + 1] = unit
        elseif index and not needs then
            table.remove(queue, index)
        end
    end
end

-- First valid person in the queue; anyone invalid goes to the back
local function NextTarget()
    for _ = 1, #queue do
        if IsValid(queue[1]) then return queue[1] end
        table.insert(queue, table.remove(queue, 1))
    end
end

-- The key
local button = CreateFrame("Button", "SnugUXBuffButton", UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
button:SetAttribute("type", "spell")

local function SetButton(spell, unit)
    button:SetAttribute("spell", spell)
    button:SetAttribute("unit", unit)
end

-- The key points at someone valid right now (not the mouseover fallback)
local function KeyReady()
    local unit = button:GetAttribute("unit")
    return myRank > 0 and unit ~= nil and unit ~= "mouseover" and IsValid(unit)
end

-- The word: gold, outlined, between two thin gold lines that fade outward
local GOLD = { 1, 0.82, 0 }
local RED = { 1, 0.25, 0.2 }
local FADE = 4      -- alpha per second, in and out
local FLASH = 0.6   -- seconds a red flash takes to go back to gold
local BULLET = 9    -- bullet size in pixels
local BULLET_GAP = 16 -- bullet centre to centre
local BULLET_Y = -36  -- how far below the word's centre the row sits
local SLIDE = 10      -- how quickly the row closes up when a bullet goes
local BULLET_ALPHA = 0.85 -- the most solid a bullet gets, so it sits softly under the word
local OUT_OF_RANGE_ALPHA = 0.35

local label = CreateFrame("Frame", nil, UIParent)
label:SetSize(1, 1)
label:SetPoint("CENTER", UIParent, "BOTTOM", 0, UIParent:GetHeight() / 4)
label:SetAlpha(0)

-- The word and its lines sit on this, so a flash can grow them together
local pop = CreateFrame("Frame", nil, label)
pop:SetSize(1, 1)
pop:SetPoint("CENTER")

local word = pop:CreateFontString(nil, "OVERLAY")
word:SetFont(STANDARD_TEXT_FONT, 24, "OUTLINE")
word:SetShadowOffset(2, -2)
word:SetShadowColor(0, 0, 0, 0.8)
word:SetPoint("CENTER")
word:SetText("Group Buff")

local function MakeLine(side)
    local line = pop:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetSize(70, 1)
    local faint, strong = CreateColor(1, 0.82, 0, 0), CreateColor(1, 0.82, 0, 0.8)
    if side == "LEFT" then
        line:SetPoint("RIGHT", word, "LEFT", -10, 0)
        line:SetGradient("HORIZONTAL", faint, strong)
    else
        line:SetPoint("LEFT", word, "RIGHT", 10, 0)
        line:SetGradient("HORIZONTAL", strong, faint)
    end
end
MakeLine("LEFT")
MakeLine("RIGHT")

-- Bullets: one per person in the queue, in the order they joined, in a row
-- centred under the word. Each eases toward its goal alpha; one that has faded
-- out after its person left the queue is put away and the row closes up.
local bullets = {} -- { unit, goal, frame }
local spare = {}   -- frames put away, to reuse

local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GLOW = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight" -- a soft round glow

-- A little gem: a soft gold glow behind, a dark rim, the dot shaded light at
-- the top to deep at the bottom, and a white glint near its top left
local function NewBulletFrame()
    local frame = table.remove(spare)
    if frame then return frame end
    frame = CreateFrame("Frame", nil, label)
    frame:SetSize(BULLET, BULLET)

    frame.glow = frame:CreateTexture(nil, "BACKGROUND")
    frame.glow:SetTexture(GLOW)
    frame.glow:SetBlendMode("ADD")
    frame.glow:SetVertexColor(1, 0.75, 0.1)
    frame.glow:SetPoint("CENTER")
    frame.glow:SetSize(BULLET * 3, BULLET * 3)

    local rim = frame:CreateTexture(nil, "BORDER")
    rim:SetTexture(CIRCLE)
    rim:SetVertexColor(0, 0, 0, 0.85)
    rim:SetPoint("CENTER")
    rim:SetSize(BULLET + 3, BULLET + 3)

    frame.dot = frame:CreateTexture(nil, "ARTWORK")
    frame.dot:SetTexture(CIRCLE)
    frame.dot:SetAllPoints()

    local glint = frame:CreateTexture(nil, "OVERLAY")
    glint:SetTexture(CIRCLE)
    glint:SetVertexColor(1, 1, 1, 0.75)
    glint:SetSize(BULLET * 0.35, BULLET * 0.35)
    glint:SetPoint("CENTER", frame, "CENTER", -BULLET * 0.18, BULLET * 0.18)
    return frame
end

-- Gold for someone valid, glowing; grey for someone not, without the glow
local function ColorBullet(frame, valid)
    if valid then
        frame.dot:SetGradient("VERTICAL", CreateColor(0.8, 0.45, 0, 1), CreateColor(1, 0.93, 0.45, 1))
    else
        frame.dot:SetGradient("VERTICAL", CreateColor(0.35, 0.35, 0.35, 1), CreateColor(0.75, 0.75, 0.75, 1))
    end
    frame.glow:SetShown(valid)
end

local function FindBullet(unit)
    for _, bullet in ipairs(bullets) do
        if bullet.unit == unit then return bullet end
    end
end

-- Gold and solid for someone valid, grey and faint for someone not, out for
-- someone who's left the queue
local function UpdateBullets()
    for _, unit in ipairs(queue) do
        if not FindBullet(unit) then
            local frame = NewBulletFrame()
            frame:SetAlpha(0)
            frame:Show()
            bullets[#bullets + 1] = { unit = unit, goal = 0, frame = frame }
        end
    end
    for _, bullet in ipairs(bullets) do
        local valid = true
        if not tIndexOf(queue, bullet.unit) then
            bullet.goal = 0
        elseif IsValid(bullet.unit) then
            bullet.goal = BULLET_ALPHA
        else
            bullet.goal = OUT_OF_RANGE_ALPHA
            valid = false
        end
        ColorBullet(bullet.frame, valid)
    end
end

-- Where each bullet belongs in the row; a new one starts there, the rest slide
local function PlaceBullets()
    for i, bullet in ipairs(bullets) do
        bullet.targetX = (i - (#bullets + 1) / 2) * BULLET_GAP
        if bullet.x == nil then bullet.x = bullet.targetX end
    end
end

-- Moves alpha toward goal by FADE per second
local function Ease(alpha, goal, elapsed)
    if alpha < goal then return math.min(goal, alpha + FADE * elapsed) end
    return math.max(goal, alpha - FADE * elapsed)
end

local lastQueued = -LINGER -- GetTime() the queue last had anyone in it
local flashAt = -FLASH     -- GetTime() of the last red flash

local function Showing()
    return GetTime() - lastQueued < LINGER
end

-- Eases the whole thing and each bullet, breathes the word gently, and fades a
-- red flash back to gold
label:SetScript("OnUpdate", function(self, elapsed)
    local now = GetTime()
    self:SetAlpha(Ease(self:GetAlpha(), Showing() and 1 or 0, elapsed))

    for i = #bullets, 1, -1 do
        local bullet = bullets[i]
        local alpha = Ease(bullet.frame:GetAlpha(), bullet.goal, elapsed)
        bullet.frame:SetAlpha(alpha)
        bullet.x = bullet.x + (bullet.targetX - bullet.x) * math.min(1, SLIDE * elapsed)
        bullet.frame:SetPoint("CENTER", label, "CENTER", bullet.x, BULLET_Y) -- on label, so the red pop doesn't move them
        bullet.frame.glow:SetAlpha(0.45 + 0.25 * math.sin(now * 3)) -- breathes with the word
        if alpha == 0 and bullet.goal == 0 and not tIndexOf(queue, bullet.unit) then
            bullet.frame:Hide()
            spare[#spare + 1] = bullet.frame
            table.remove(bullets, i)
            PlaceBullets()
        end
    end

    word:SetAlpha(0.85 + 0.15 * math.sin(now * 3))

    local t = math.min(1, (now - flashAt) / FLASH)
    word:SetTextColor(RED[1] + (GOLD[1] - RED[1]) * t, RED[2] + (GOLD[2] - RED[2]) * t, RED[3] + (GOLD[3] - RED[3]) * t)
    pop:SetScale(1 + 0.15 * (1 - t)) -- a small pop with the flash
end)

-- A press while the word shows but the key has nobody valid: flash red
button:HookScript("OnClick", function(_, _, down)
    if down and Showing() and not KeyReady() then flashAt = GetTime() end
end)

-- The loop
local function Tick()
    -- Out of combat, with a rank known and buffs readable, the key gets its person
    if not inCombat and myRank > 0 and not C_Secrets.ShouldAurasBeSecret() then
        UpdateQueue()
        local unit = NextTarget()
        if unit then
            SetButton(RANKS[myRank], unit)
        else
            SetButton(IDLE_SPELL, "mouseover")
        end
    end
    UpdateBullets()
    PlaceBullets()
    if #queue > 0 then lastQueued = GetTime() end
end

S.register.event("PLAYER_ENTERING_WORLD", ScanRoster)
-- unit tokens point at different people after a roster change
S.register.event("GROUP_ROSTER_UPDATE", function() ScanRoster(); wipe(queue) end)

S.register.event("SPELLS_CHANGED", LearnRank) -- a new rank from the trainer counts straight away

S.register.playerLogin(function()
    LearnRank()
    SetOverrideBindingClick(button, true, KEY, button:GetName())
    C_Timer.NewTicker(TICK, Tick)
end)
