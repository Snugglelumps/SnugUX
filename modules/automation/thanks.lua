--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Thanks for the buff
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- Another player buffs you: most of the time you thank them with a real emote,
-- picked from a short passive list, never the same one twice in a row. It
-- comes 3 seconds after the buff.
--
-- A buff starts a 10 second cooldown whether or not you thanked for it, so
-- someone casting three buffs on you gets one roll, not three.
-- Once you've thanked someone, their buffs get no thanks for an hour. This
-- resets when you reload.
--
-- Skipped: your own buffs, logging in or zoning (the game reports every aura
-- you have at once), combat (the game can hide who cast what), and a buff
-- from someone the game gives us no unit for (not in your group, targeted
-- or on a nameplate): the emote would go to no one.

local EMOTES   = { "BOW", "THANK", "SMILE" }
local CHANCE   = 0.75
local COOLDOWN = 10       -- seconds
local PER_PERSON = 3600   -- seconds before thanking the same person again
local DELAY    = 3        -- seconds after the buff, so it feels human

local lastBuff = -COOLDOWN -- when a buff last counted
local lastEmote           -- so the next one is different
local thanked = {}        -- [guid] = when you last thanked them

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("thanks", {
    group = "automation",
    title = "Thanks for the Buff",
    blurb = "Thanks players who buff you with an emote, most of the time.",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Any of the list but the last one used
local function pickEmote()
    local emote = lastEmote
    while emote == lastEmote do
        emote = EMOTES[math.random(#EMOTES)]
    end
    lastEmote = emote
    return emote
end

-- A unit like "target" can be someone else by now: then the emote would go
-- to the wrong person, so it's skipped
local function thank(unit, guid)
    if UnitGUID(unit) ~= guid then return end
    DoEmote(pickEmote(), unit)
end

-- The unit that cast a buff newly on you, if it's another player
local function buffer(updateInfo)
    for _, aura in ipairs(updateInfo.addedAuras or {}) do
        local unit = aura.sourceUnit
        if aura.isHelpful and unit ~= nil and UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") then
            return unit
        end
    end
end

local function onAura(_, unit, updateInfo)
    if unit ~= "player" or updateInfo == nil then return end
    -- In combat the game hides aura details as "secret" values, and even
    -- looking at one is an error, so bail before touching any of them
    if InCombatLockdown() or issecretvalue(updateInfo.isFullUpdate) then return end
    if updateInfo.isFullUpdate then return end
    if GetTime() - lastBuff < COOLDOWN then return end

    local from = buffer(updateInfo)
    if from == nil then return end
    local guid = UnitGUID(from)
    if thanked[guid] and GetTime() - thanked[guid] < PER_PERSON then return end

    lastBuff = GetTime()
    if math.random() < CHANCE then
        thanked[guid] = GetTime()
        C_Timer.After(DELAY, function() thank(from, guid) end)
    end
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.event("UNIT_AURA", onAura)
