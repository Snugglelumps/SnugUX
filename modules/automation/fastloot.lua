--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Fast loot
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("fastloot", {
    group   = "automation",
    title   = "Fast Loot",
    blurb   = "Takes loot quickly with the loot window hidden when you're solo and auto-looting. The window appears if something can't be looted. Based on SpeedyAutoLoot by Yuyuli.",
    default = false,
    was     = { "qol", "fastLoot" },
})

-- Credit: a cut-down version of the idea in SpeedyAutoLoot by Yuyuli
-- (https://www.curseforge.com/wow/addons/speedyautoloot), including its 0.033s
-- slot timer and hiding the loot window under a hidden parent frame.
-- Solo only: in a group the normal loot window and rules apply.

local LOOT_SLOT_DELAY = 0.033

local lootHidden = CreateFrame("Frame", nil, UIParent) -- keeps UIParent's scale for the window's position
lootHidden:Hide()

local looting, lootTicker

local function showLootWindow()
    LootFrame:SetParent(UIParent)
    LootFrame:SetFrameStrata("HIGH")
end

-- Ready for the next loot: the window back under the hidden frame
local function hideLootWindow()
    if lootTicker then lootTicker:Cancel() end
    looting, lootTicker = false, nil
    LootFrame:SetParent(lootHidden)
end

local function lootSlot(slot)
    if GetLootSlotType(slot) == Enum.LootSlotType.None then return end

    if select(6, GetLootSlotInfo(slot)) then -- locked
        showLootWindow()
    else
        LootSlot(slot)
    end
end

local function onLoot(_, autoLoot)
    if looting then return end

    local slot = GetNumLootItems()
    if slot == 0 then return end
    looting = true

    -- the event's flag can flip if you spam click, so only the first one counts
    local auto = autoLoot or GetCVarBool("autoLootDefault") ~= IsModifiedClick("AUTOLOOTTOGGLE")
    if not auto or IsInGroup() then
        showLootWindow()
        return
    end

    lootTicker = C_Timer.NewTicker(LOOT_SLOT_DELAY, function()
        if slot >= 1 then
            lootSlot(slot)
            slot = slot - 1
        end
    end, slot)
end

-- anything left behind needs the window, or it would sit there unseen
local function onLootError(_, _, message)
    if looting and (message == ERR_INV_FULL or message == ERR_ITEM_MAX_COUNT or message == ERR_LOOT_ROLL_PENDING) then
        showLootWindow()
    end
end

S.register.playerLogin(hideLootWindow)
S.register.event("LOOT_READY", onLoot)
S.register.event("LOOT_OPENED", onLoot)
S.register.event("LOOT_CLOSED", hideLootWindow)
S.register.event("UI_ERROR_MESSAGE", onLootError)
