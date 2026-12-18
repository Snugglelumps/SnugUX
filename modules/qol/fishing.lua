--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  One key fishing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("fishing", {
    group   = "qol",
    title   = "One Key Fishing",
    blurb   = "With a fishing pole equipped, F casts Fishing. While the line is out, F is your interact key again.",
    default = false,
    was     = { "qol", "fishing" },
})

-- With a pole equipped, FISHING_KEY casts Fishing. While the line is out it's
-- the normal interact key again, which reels in the bobber.
-- Credit: swapping the key to interact while fishing is from BetterFishing by Yuyuli.

local FISHING_KEY = "F"
local FISHING_SPELL = "Fishing"
local FISHING_REARM_DELAY = 0.1 -- so the press that reels in can't also recast

local fishingOwner = CreateFrame("Frame")
local hasPole = false

local function isFishing()
    return UnitChannelInfo("player") == FISHING_SPELL
end

-- Bindings can't change in combat, so PLAYER_REGEN_ENABLED catches up afterwards.
local function bindKey()
    if InCombatLockdown() then return end

    ClearOverrideBindings(fishingOwner)
    if hasPole and not isFishing() then
        SetOverrideBindingSpell(fishingOwner, true, FISHING_KEY, FISHING_SPELL)
    end
end

local function checkPole()
    local itemID = GetInventoryItemID("player", INVSLOT_MAINHAND)
    hasPole = itemID and select(7, C_Item.GetItemInfoInstant(itemID)) == Enum.ItemWeaponSubclass.Fishingpole
end

S.register.event("PLAYER_ENTERING_WORLD", function()
    checkPole(); bindKey()
end)
S.register.event("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
    if slot == INVSLOT_MAINHAND then checkPole(); bindKey() end
end)
S.register.event("UNIT_SPELLCAST_CHANNEL_START", function(_, unit)
    if unit == "player" then bindKey() end
end)
S.register.event("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
    if unit == "player" then C_Timer.After(FISHING_REARM_DELAY, bindKey) end
end)
S.register.event("PLAYER_REGEN_ENABLED", bindKey)
