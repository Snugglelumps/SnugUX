--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Quest item status
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("bags")

-- Works out whether each quest item in your bags is still needed, using the
-- ForeverDB data addon plus the game's own quest log and completed-quest list.
--
-- Statuses:
--   current      (green)  a quest in your log is linked to the item
--   obsolete     (red)    every quest linked to the item is done
--   notOnQuest   (yellow) none of its quests are in your log, and not every one is done
--   unsure       (grey)   ForeverDB links the item to no quest
--
-- The data is the forever-db addon by fatedfr, in its own ForeverDB folder. The
-- ForeverDB from foreverdb.net uses the same folder name and shares none of it.
--
-- bagtrash.lua shows the list:
--   S.questItems.scan(alsoCheck)                  every status in your bags, or nil without the data
--   S.questItems.addToTooltip(tooltip, itemID)
--   S.questItems.COLOR, S.questItems.LABEL     by status

------------------------------------------------------------------------
-- Settings
------------------------------------------------------------------------

-- Where each piece of quest detail sits in a ForeverDB.qx row.
local QUEST_DETAIL_SLOT = {
    itemsNeeded = 10,       -- items the quest needs
    specialFlags = 13,      -- an odd number here means the quest is repeatable
    itemGivenOnAccept = 18, -- item handed to you when you accept
    otherItemsGiven = 21,   -- other items handed to you for the quest
}

-- Where each field sits in a ForeverDB.quest row.
local QUEST_FIELD = {
    title = 1,
    level = 2,
}

-- Where each field sits in a ForeverDB.npc row.
local NPC_FIELD = {
    name = 1,
    minLevel = 3,
    maxLevel = 4,
}

-- A quest level of -1 means the quest takes on your level.
local SCALES_WITH_PLAYER_LEVEL = -1

-- ForeverDB.idrop rows hold two spots per container: container item ID, then drop chance.
local CONTAINER_DROP_ENTRY_SIZE = 2

-- ForeverDB.drop rows hold two spots per source: NPC ID, then drop chance.
local NPC_DROP_ENTRY_SIZE = 2

-- How many NPCs that drop an unsure item to list in its tooltip.
local MAX_DROP_SOURCES_IN_TOOLTIP = 3

-- The item class the game gives quest items.
local QUEST_ITEM_CLASS = 12

local BAGS_TO_SCAN = {
    0, -- backpack
    1, -- bag slot 1
    2, -- bag slot 2
    3, -- bag slot 3
    4, -- bag slot 4
    5, -- reagent bag
}

local STATUS_COLOR = {
    current = "ff33dd33",     -- green
    obsolete = "ffdd3333",    -- red
    notOnQuest = "ffeecc33", -- yellow
    unsure = "ff999999",      -- grey
}

local STATUS_LABEL = {
    current = "Current",
    obsolete = "Obsolete",
    notOnQuest = "Not on quest",
    unsure = "Unsure",
}

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------

-- [itemID] = { [questID] = true } for every quest linked to the item
local questIDsByItem = {}
local databaseLoaded = false

-- [itemID] = what the last scan worked out for that item
local itemStatusResults = {}

------------------------------------------------------------------------
-- Building the item -> quest list (once, on the first scan)
------------------------------------------------------------------------

local function AddQuestToItem(itemID, questID)
    if questIDsByItem[itemID] == nil then
        questIDsByItem[itemID] = {}
    end
    questIDsByItem[itemID][questID] = true
end

local function LoadQuestDatabase()
    C_AddOns.LoadAddOn("ForeverDB")
    if ForeverDB == nil then
        return
    end

    for questID, questDetails in pairs(ForeverDB.qx) do
        local itemsNeeded = questDetails[QUEST_DETAIL_SLOT.itemsNeeded]
        if itemsNeeded ~= nil then
            for _, itemID in ipairs(itemsNeeded) do
                AddQuestToItem(itemID, questID)
            end
        end

        local itemGivenOnAccept = questDetails[QUEST_DETAIL_SLOT.itemGivenOnAccept]
        if itemGivenOnAccept ~= nil then
            AddQuestToItem(itemGivenOnAccept, questID)
        end

        local otherItemsGiven = questDetails[QUEST_DETAIL_SLOT.otherItemsGiven]
        if otherItemsGiven ~= nil then
            for _, itemID in ipairs(otherItemsGiven) do
                AddQuestToItem(itemID, questID)
            end
        end
    end

    -- ForeverDB.start[itemID] = the quest that item starts
    for itemID, questID in pairs(ForeverDB.start) do
        AddQuestToItem(itemID, questID)
    end

    -- Quests that give the item as a reward (ForeverDB.rew) aren't linked: they
    -- don't use it up, so a finished one doesn't mean the item is done with.

    databaseLoaded = true
end

------------------------------------------------------------------------
-- Looking up one item
------------------------------------------------------------------------

-- The containers an item can come out of.
local function GetContainersForItem(itemID)
    local containerItemIDs = {}
    local containerDrops = ForeverDB.idrop[itemID]
    if containerDrops == nil then
        return containerItemIDs
    end

    for position = 1, #containerDrops, CONTAINER_DROP_ENTRY_SIZE do
        table.insert(containerItemIDs, containerDrops[position])
    end
    return containerItemIDs
end

-- Every quest linked to the item, or to a container it came out of.
-- Returns { [questID] = true }
local function GetQuestIDsForItem(itemID)
    local questIDs = {}

    if questIDsByItem[itemID] ~= nil then
        for questID in pairs(questIDsByItem[itemID]) do
            questIDs[questID] = true
        end
    end

    for _, containerItemID in ipairs(GetContainersForItem(itemID)) do
        if questIDsByItem[containerItemID] ~= nil then
            for questID in pairs(questIDsByItem[containerItemID]) do
                questIDs[questID] = true
            end
        end
    end

    return questIDs
end

------------------------------------------------------------------------
-- Checks
------------------------------------------------------------------------

-- The linked quests that are in your log. Empty when there are none.
local function CheckIfCurrent(itemID)
    local currentQuestIDs = {}
    for questID in pairs(GetQuestIDsForItem(itemID)) do
        if C_QuestLog.IsOnQuest(questID) == true then
            table.insert(currentQuestIDs, questID)
        end
    end
    return currentQuestIDs
end

-- Where one linked quest stands for you: done or not, its level, and
-- whether it's a low level quest for you.
local function GetQuestStanding(questID)
    local questStanding = {
        title = "Quest " .. questID,
        level = nil,
        done = false,
        lowLevel = false,
    }

    local questRow = ForeverDB.quest[questID]
    if questRow ~= nil then
        questStanding.title = questRow[QUEST_FIELD.title]
        questStanding.level = questRow[QUEST_FIELD.level]
    end

    -- A repeatable quest can show as completed and still need the item next
    -- time, so it never counts as done. Some linked quests have no detail row.
    local isRepeatable = false
    local questDetails = ForeverDB.qx[questID]
    if questDetails ~= nil and questDetails[QUEST_DETAIL_SLOT.specialFlags] ~= nil then
        isRepeatable = questDetails[QUEST_DETAIL_SLOT.specialFlags] % 2 == 1
    end

    if isRepeatable == false and C_QuestLog.IsQuestFlaggedCompleted(questID) == true then
        questStanding.done = true
    end

    if questStanding.level ~= nil and questStanding.level ~= SCALES_WITH_PLAYER_LEVEL then
        local grayBelowLevel = UnitLevel("player") - UnitQuestTrivialLevelRange("player")
        if questStanding.level < grayBelowLevel then
            questStanding.lowLevel = true
        end
    end

    return questStanding
end

-- Grey when no quest is linked, red when every linked quest is done, yellow otherwise.
local function CheckIfObsolete(itemID)
    local questStandings = {}
    local allQuestsDone = true

    for questID in pairs(GetQuestIDsForItem(itemID)) do
        local questStanding = GetQuestStanding(questID)
        table.insert(questStandings, questStanding)
        if questStanding.done == false then
            allQuestsDone = false
        end
    end

    if #questStandings == 0 then
        return { status = "unsure", questStandings = questStandings }
    end

    if allQuestsDone == true then
        return { status = "obsolete", questStandings = questStandings }
    end

    return { status = "notOnQuest", questStandings = questStandings }
end

local function ClassifyItem(itemID)
    local currentQuestIDs = CheckIfCurrent(itemID)
    if #currentQuestIDs > 0 then
        itemStatusResults[itemID] = { status = "current", currentQuestIDs = currentQuestIDs }
        return
    end

    itemStatusResults[itemID] = CheckIfObsolete(itemID)
end

------------------------------------------------------------------------
-- Entry points
------------------------------------------------------------------------

-- Checks everything in your bags that Blizzard tags as a quest item, and any
-- item in alsoCheck, { [itemID] = true }, whatever it's tagged. The first run also
-- loads ForeverDB and builds the item -> quest list.
local function ScanBagQuestItems(alsoCheck)
    if databaseLoaded == false then
        LoadQuestDatabase()
    end
    if databaseLoaded == false then
        return nil
    end

    wipe(itemStatusResults)

    for _, bagID in ipairs(BAGS_TO_SCAN) do
        for slotIndex = 1, C_Container.GetContainerNumSlots(bagID) do
            local itemID = C_Container.GetContainerItemID(bagID, slotIndex)
            if itemID ~= nil and itemStatusResults[itemID] == nil then
                local _, _, _, _, _, itemClassID = C_Item.GetItemInfoInstant(itemID)

                if itemClassID == QUEST_ITEM_CLASS or alsoCheck[itemID] then
                    ClassifyItem(itemID)
                end
            end
        end
    end

    return itemStatusResults
end

-- Adds the item's status and what we know about its quests to a tooltip.
-- Does nothing for items the last scan didn't check.
local function AddQuestItemStatusToTooltip(tooltip, itemID)
    local itemStatus = itemStatusResults[itemID]
    if itemStatus == nil then
        return
    end

    local statusColor = STATUS_COLOR[itemStatus.status]
    tooltip:AddLine("|c" .. statusColor .. STATUS_LABEL[itemStatus.status] .. "|r")

    if itemStatus.status == "current" then
        for _, questID in ipairs(itemStatus.currentQuestIDs) do
            local questTitle = C_QuestLog.GetTitleForQuestID(questID)
            tooltip:AddLine("In your log: " .. questTitle, 1, 1, 1)
        end
        return
    end

    if itemStatus.status == "unsure" then
        local npcDrops = ForeverDB.drop[itemID]
        if npcDrops == nil then
            tooltip:AddLine("No quest or drop info", 1, 1, 1)
            return
        end

        local sourcesShown = 0
        for position = 1, #npcDrops, NPC_DROP_ENTRY_SIZE do
            local npcRow = ForeverDB.npc[npcDrops[position]]
            if npcRow ~= nil and sourcesShown < MAX_DROP_SOURCES_IN_TOOLTIP then
                -- Some NPC rows have no level.
                if npcRow[NPC_FIELD.minLevel] ~= nil then
                    local npcLevelText = npcRow[NPC_FIELD.minLevel] .. "-" .. npcRow[NPC_FIELD.maxLevel]
                    tooltip:AddLine("Drops from: " .. npcRow[NPC_FIELD.name] .. " (level " .. npcLevelText .. ")", 1, 1, 1)
                else
                    tooltip:AddLine("Drops from: " .. npcRow[NPC_FIELD.name], 1, 1, 1)
                end
                sourcesShown = sourcesShown + 1
            end
        end
        return
    end

    -- Obsolete and not on quest: every linked quest with its level and where it stands.
    for _, questStanding in ipairs(itemStatus.questStandings) do
        local levelText = "level ?"
        if questStanding.level == SCALES_WITH_PLAYER_LEVEL then
            levelText = "your level"
        elseif questStanding.level ~= nil then
            levelText = "level " .. questStanding.level
        end

        local standingText = "Not done"
        if questStanding.done == true then
            standingText = "Done"
        elseif questStanding.lowLevel == true then
            standingText = "Used in low level quest"
        end

        tooltip:AddLine(questStanding.title .. " (" .. levelText .. "): " .. standingText, 1, 1, 1)
    end
end

S.questItems = {
    scan = ScanBagQuestItems,
    addToTooltip = AddQuestItemStatusToTooltip,
    COLOR = STATUS_COLOR,
    LABEL = STATUS_LABEL,
}
