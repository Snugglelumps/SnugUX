--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags: the quest item check
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("bags")

-- A tool on the Utilities page (utilities.lua): your quest items, each with
-- whether you still need it (questitems.lua). It checks when you open it, since
-- the check loads a lot of data. Shift-click deletes the obsolete ones only.
-- Right-click one to put it on Sort's To bank list, or take it off. One that's
-- on it says so in place of its status, and doesn't delete.
-- Drop any other item on it to check that too, until it next opens.

local HEADER = 24 -- the line above the list, like Sort's

-- Obsolete first, since those are the ones to delete
local STATUS_ORDER = { obsolete = 1, unsure = 2, notOnQuest = 3, current = 4 }

-- [itemID] = true: dropped in to be checked. Cleared when it opens.
local dropped = {}

-- Every stack the quest scan has a status for. nil without its data.
local function questList()
    local statuses = S.questItems.scan(dropped)
    if statuses == nil then return nil end

    local quest = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and statuses[info.itemID] then
                quest[#quest + 1] = {
                    bag = bag, slot = slot, itemID = info.itemID, icon = info.iconFileID,
                    link = info.hyperlink, count = info.stackCount, status = statuses[info.itemID].status,
                }
            end
        end
    end
    table.sort(quest, function(a, b)
        if a.status ~= b.status then return STATUS_ORDER[a.status] < STATUS_ORDER[b.status] end
        return a.itemID < b.itemID
    end)
    return quest
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The tool
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local WIDTH = 284

local utility = S.bags.newUtility("Quest items", "Interface\\Icons\\INV_Misc_Note_02",
    "Which ones you still need.", WIDTH, 0)

local hint = utility:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hint:SetPoint("TOPLEFT", 4, -6)
hint:SetText("Shift-click deletes obsolete ones. Drop items to check.")

local questBox = S.bags.makeListBox(utility, WIDTH)
questBox:SetPoint("TOPLEFT", 0, -HEADER)
questBox:SetPoint("BOTTOMRIGHT")

local refresh -- below; the menu changes what a row says
local dropItem -- below

local function isToBank(itemID)
    return SnugUXCharDB.sort[itemID] == "bank"
end

-- In that list's colour
local function bankText(text)
    return CreateColor(unpack(S.bags.BANK_COLOR)):WrapTextInColorCode(text)
end

-- Onto To bank, or off it
local function showBankMenu(row)
    local itemID = row.item.itemID -- the row can be another item's by the time you click
    MenuUtil.CreateContextMenu(row, function(_, menu)
        if isToBank(itemID) then
            menu:CreateButton(bankText("Remove from To bank"), function()
                S.bags.takeOffList(itemID)
                refresh()
            end)
        else
            menu:CreateButton(bankText("To bank"), function()
                S.bags.putOnList(itemID, "bank")
                refresh()
            end)
        end
    end)
end

-- The item's own tooltip, and under it why it has its status
local function showQuestTooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(row.item.bag, row.item.slot)
    S.questItems.addToTooltip(GameTooltip, row.item.itemID)
    GameTooltip:Show()
end

local function makeQuestRow(number)
    local row = S.bags.makeListRow(questBox, number)
    row:SetScript("OnReceiveDrag", function() dropItem() end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", showQuestTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            showBankMenu(self)
        elseif GetCursorInfo() == "item" then
            dropItem()
        elseif self.item.status == "obsolete" and not isToBank(self.item.itemID) then
            S.bags.deleteItem(self.item)
        end
        S.bags.keepSideOut()
    end)
    return row
end

local function statusText(item)
    if isToBank(item.itemID) then return bankText("To bank") end
    return "|c" .. S.questItems.COLOR[item.status] .. S.questItems.LABEL[item.status] .. "|r"
end

refresh = function()
    local quest = questList()
    if quest == nil then
        questBox.empty:SetText("Needs the forever-db addon")
    else
        questBox.empty:SetText("No quest items")
    end
    S.bags.fillList(questBox, quest or {}, makeQuestRow, statusText)
end

-- The item on the cursor gets checked, and drops back where it was
dropItem = function()
    local what, itemID = GetCursorInfo()
    if what ~= "item" then return end
    dropped[itemID] = true
    ClearCursor()
    refresh()
    S.bags.keepSideOut()
end

questBox:EnableMouse(true)
questBox:SetScript("OnReceiveDrag", dropItem)
questBox:SetScript("OnMouseUp", dropItem)

utility:SetScript("OnShow", function()
    wipe(dropped)
    refresh()
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.event("BAG_UPDATE_DELAYED", function()
    if utility:IsVisible() then refresh() end
end)
