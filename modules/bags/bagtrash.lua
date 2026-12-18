--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags: Delete
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("bags")

-- The Delete page of the bag window's side (bags.lua): every grey stack in
-- your bags and everything on Sort's To vendor list, cheapest first by what
-- the whole stack sells for. Shift-click one to delete it.
-- Its list box and rows are the quest check's too (questcheck.lua).

local ROW_HEIGHT = 18
local HEADER = 24       -- the line above the list, like Sort's
local SCROLL_EDGES = 36 -- the scroll frame's insets and its scroll bar

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  A list box: shared with the quest check
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Deleting can't be undone, so only on shift-click, and only if the slot still
-- holds what the row shows: the bags may have changed since it was drawn.
function S.bags.deleteItem(item)
    if not IsShiftKeyDown() then return end
    if C_Container.GetContainerItemID(item.bag, item.slot) ~= item.itemID then return end
    ClearCursor() -- whatever you were holding would be deleted instead
    C_Container.PickupContainerItem(item.bag, item.slot)
    DeleteCursorItem()
end

-- A sunken box with the Auction House's list background, and a list that
-- scrolls in it, width wide. The caller places it.
function S.bags.makeListBox(parent, width)
    local box = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    box.rows = {}
    box.rowWidth = width - SCROLL_EDGES

    local art = box:CreateTexture(nil, "BACKGROUND", nil, 2)
    art:SetAtlas("auctionhouse-background-index")
    art:SetPoint("TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", -3, 3)

    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)

    box.list = CreateFrame("Frame", nil, scroll)
    box.list:SetSize(box.rowWidth, 100)
    scroll:SetScrollChild(box.list)

    box.empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    box.empty:SetPoint("CENTER")
    return box
end

-- A row that glows like the Auction House's when you hover it.
-- A Button, because only buttons draw their HIGHLIGHT layer on hover.
function S.bags.makeListRow(box, number)
    local row = CreateFrame("Button", nil, box.list)
    row:SetSize(box.rowWidth, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -ROW_HEIGHT * (number - 1))

    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetAtlas("auctionhouse-ui-row-highlight")
    hover:SetBlendMode("ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 2, ROW_HEIGHT - 2)
    row.icon:SetPoint("LEFT", 2, 0)

    row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.value:SetPoint("RIGHT", -4, 0)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.name:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    return row
end

-- One row per item: its icon, its link and count, and rightText(item) on the right
function S.bags.fillList(box, items, makeBoxRow, rightText)
    local rows = box.rows
    for i = 1, math.max(#items, #rows) do
        local item = items[i]
        if item and not rows[i] then rows[i] = makeBoxRow(i) end
        local row = rows[i]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            row.icon:SetTexture(item.icon)
            row.name:SetText(item.count > 1 and ("%s x%d"):format(item.link, item.count) or item.link)
            row.value:SetText(rightText(item))
        end
    end
    box.list:SetHeight(math.max(1, #items * ROW_HEIGHT))
    box.empty:SetShown(#items == 0)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  What's in the bags
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function trashList()
    local trash = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and (info.quality == Enum.ItemQuality.Poor or S.bags.sortKind(bag, slot) == "vendor") then
                local sellPrice = select(11, C_Item.GetItemInfo(info.itemID)) or 0
                trash[#trash + 1] = {
                    bag = bag, slot = slot, itemID = info.itemID, icon = info.iconFileID,
                    link = info.hyperlink, count = info.stackCount, value = sellPrice * info.stackCount,
                }
            end
        end
    end
    table.sort(trash, function(a, b) return a.value < b.value end)
    return trash
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The page
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local WIDTH = 284

local page = S.bags.newPage("Delete", WIDTH)

local hint = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hint:SetPoint("TOPLEFT", 4, -6)
hint:SetText("Shift-click a row to delete it.")

local trashBox = S.bags.makeListBox(page, WIDTH)
trashBox:SetPoint("TOPLEFT", 0, -HEADER)
trashBox:SetPoint("BOTTOMRIGHT")
trashBox.empty:SetText("Nothing to throw away")

local function makeTrashRow(number)
    local row = S.bags.makeListRow(trashBox, number)
    row:SetScript("OnClick", function(self)
        S.bags.deleteItem(self.item)
        S.bags.keepSideOut() -- using it keeps it out
    end)
    return row
end

local function valueText(item)
    return GetMoneyString(item.value)
end

local function refresh()
    S.bags.fillList(trashBox, trashList(), makeTrashRow, valueText)
end

page:SetScript("OnShow", refresh)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.event("BAG_UPDATE_DELAYED", function()
    if page:IsVisible() then refresh() end
end)
