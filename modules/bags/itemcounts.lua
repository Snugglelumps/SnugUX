--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Item counts
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("itemcounts", {
    group = "bags",
    title = "Item Counts",
    blurb = "Item tooltips say how many you have in your bags and bank, and how many the vault has.",
})

-- Item tooltips say how many you have in your bags and bank, and, when the
-- vault has some, how many it has:
--   Owned 12  bags 5, bank 7  ·  vault 40
-- Bags are counted whenever they change. The bank can only be read while it's
-- open, so its counts are saved and stay as they were on your last visit.
-- The bank is read as the game names it (storagememory.lua's bankBags).
-- The vault's count is what it thinks it has (storagememory.lua): every other
-- linked character's bags, bank and mail. Your own are already your bags and
-- bank.
--
-- SnugUXBankCountsDB (per character): [itemID] = count in the bank when you
-- last saw it. Moved here from SnugTools, whose saved counts come along the
-- first time.

local bags = {} -- [itemID] = count

local function countItems(counts, bag)
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then counts[info.itemID] = (counts[info.itemID] or 0) + info.stackCount end
    end
end

local function scanBags()
    wipe(bags)
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do countItems(bags, bag) end
end

local function scanBank()
    wipe(SnugUXBankCountsDB)
    for _, bag in ipairs(S.storage.bankBags()) do
        countItems(SnugUXBankCountsDB, bag)
    end
end

-- What your other linked characters hold. With the Vault module off, its
-- memory never loads, so there's nothing to ask.
local function inVault(itemID)
    if not S.settings.storage.enabled then return 0 end
    return S.storage.othersItems()[itemID] or 0
end

local function addCountLine(tooltip, data)
    local inBags, inBank = bags[data.id] or 0, SnugUXBankCountsDB[data.id] or 0
    local vault = inVault(data.id)
    if inBags + inBank == 0 and vault == 0 then return end

    -- the totals in bright white so they're what your eye lands on, the rest dimmed
    local line = ""
    if inBags + inBank > 0 then
        line = ("|cffffd100Owned|r |cffffffff%d|r  |cff999999bags %d, bank %d|r"):format(inBags + inBank, inBags, inBank)
    end
    if vault > 0 then
        if line ~= "" then line = line .. "  |cff999999·|r  " end
        line = line .. ("|cffffd100Vault|r |cffffffff%d|r"):format(vault)
    end
    tooltip:AddLine(line)
end

local bankOpen = false

S.register.playerLogin(function()
    SnugUXBankCountsDB = SnugUXBankCountsDB or (SnugToolsCharDB and SnugToolsCharDB.bank) or {}
    scanBags()
    -- Tooltip hooks run in the order they were added. Most addons add theirs
    -- when they load, so adding ours at login puts our line below theirs.
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addCountLine)
end)

S.register.event("BAG_UPDATE_DELAYED", function()
    scanBags()
    if bankOpen then scanBank() end
end)

S.register.event("BANKFRAME_OPENED", function()
    bankOpen = true
    scanBank()
end)

-- One last count as it closes, the way Bagnon saves its bank: something that
-- takes from the bank and closes it straight away (Zygor) can close it before
-- the bags settle. Only the first close: the game can send it twice, and by
-- the second the bank can't be read, so it would count as empty.
S.register.event("BANKFRAME_CLOSED", function()
    if bankOpen then scanBank() end
    bankOpen = false
end)
