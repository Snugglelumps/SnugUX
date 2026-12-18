--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault's Lists tab
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Making to-gather and to-do lists (lists.lua), under the Vault's network
-- area (vault.lua).
--
-- Along the top: which list, from a dropdown, and "+ New list". Then its
-- name, Track (shows it in the corner and at the auction house), Edit as
-- text and Delete, which asks for a second click.
--
-- Then the items: icon, name, have / want. The want box saves on Enter or
-- clicking away; x takes the item off, after a second click. Under them, an
-- add box: an item's name or ID, then how many, Enter adds it.
--
-- Edit as text swaps the items for one box, a line each: "Name;count". Done
-- saves it whole; a line it can't find an item for stays, marked, and
-- nothing saves until it's fixed.

local ROW = 22
local ICON = 16
local WANT = 44         -- the want box
local TOP = 52          -- the list picker and its settings, above the items
local ADD = 30          -- the add box, under the items
local DROPDOWN = 200
local SCROLL_BAR = 22

local storage = S.storage
local lists = S.lists

local page, list, textBox, textScroll, itemScroll, addBar
local rows = {}
local current       -- the list shown
local asText = false
local armedList     -- the list Delete was clicked once for
local armedItem     -- the item x was clicked once for
local textProblem   -- what Done last couldn't read

-- The one picked, or the first; nil with none
local function shown()
    if current and lists.name(current) then return current end
    current = lists.all()[1]
    return current
end

-- Saves with commit(text) on Enter or clicking away; Escape puts it back
local function makeBox(parent, width, commit)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", EditBox_ClearFocus)
    box:SetScript("OnEscapePressed", function(self)
        self.cancelled = true
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if self.cancelled then
            self.cancelled = nil
            storage.changed()
            return
        end
        commit(self, strtrim(self:GetText()))
    end)
    return box
end

-- Its text, unless you're typing in it
local function showText(box, text)
    if not box:HasFocus() then box:SetText(text or "") end
end

local function makeLink(parent, text, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetNormalFontObject("GameFontNormalSmall")
    button:SetHighlightFontObject("GameFontHighlightSmall")
    button:SetText(text)
    button:SetSize(button:GetFontString():GetStringWidth() + 4, 16)
    button:SetScript("OnClick", onClick)
    return button
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Text
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- "Name;count", a line each, by name
local function toText(id)
    local lines = {}
    for itemID, count in pairs(lists.items(id)) do
        table.insert(lines, (C_Item.GetItemNameByID(itemID) or itemID) .. ";" .. count)
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

-- [itemID] = count, or nil and the first line it can't read. No count is 1.
local function fromText(text)
    local items = {}
    for line in text:gmatch("[^\n]+") do
        local name, count = line:match("^(.-);%s*(%d+)%s*$")
        name = name or line
        local itemID = lists.findItem(name)
        if itemID == nil then return nil, strtrim(line) end
        items[itemID] = (items[itemID] or 0) + (tonumber(count) or 1)
    end
    return items
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The items
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function makeRow()
    local row = CreateFrame("Frame", nil, list)
    row:SetHeight(ROW)
    row:SetPoint("LEFT")
    row:SetPoint("RIGHT")
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT", 4, 0)
    row.remove = makeLink(row, "x", function(self)
        local itemID = self:GetParent().itemID
        if armedItem == itemID then
            armedItem = nil
            lists.setCount(shown(), itemID, 0)
        else
            armedItem = itemID
            storage.changed()
        end
    end)
    row.remove:SetPoint("RIGHT", -4, 0)
    row.want = makeBox(row, WANT, function(box, text)
        local count = tonumber(text)
        if count then lists.setCount(shown(), box:GetParent().itemID, count) else storage.changed() end
    end)
    row.want:SetNumeric(true)
    row.want:SetPoint("RIGHT", row.remove, "LEFT", -8, 0)
    row.have = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.have:SetPoint("RIGHT", row.want, "LEFT", -8, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.have, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    return row
end

local function byName(a, b)
    return (C_Item.GetItemNameByID(a) or "") < (C_Item.GetItemNameByID(b) or "")
end

local function fillItems(id)
    local have = lists.haveAll()
    local itemIDs = {}
    for itemID in pairs(lists.items(id)) do table.insert(itemIDs, itemID) end
    table.sort(itemIDs, byName)
    for i, itemID in ipairs(itemIDs) do
        rows[i] = rows[i] or makeRow()
        local row = rows[i]
        row.itemID = itemID
        row:SetPoint("TOP", 0, -(i - 1) * ROW)
        row.icon:SetTexture(C_Item.GetItemIconByID(itemID))
        row.name:SetText(C_Item.GetItemNameByID(itemID) or ("item " .. itemID))
        local want = lists.items(id)[itemID]
        local count = have[itemID] or 0
        row.have:SetText((count >= want and "|cff80ff80" or "") .. count .. "|r /")
        showText(row.want, want)
        row.remove:SetText(armedItem == itemID and "|cffff5555Again to remove|r" or "x")
        row.remove:SetWidth(row.remove:GetFontString():GetStringWidth() + 4)
        row:Show()
    end
    for i = #itemIDs + 1, #rows do rows[i]:Hide() end
    list:SetHeight(math.max(1, #itemIDs * ROW))
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The page
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function listsMenu(dropdown, menu)
    for _, id in ipairs(lists.all()) do
        menu:CreateRadio(lists.name(id), function() return id == shown() end, function()
            current, asText, armedList, armedItem = id, false, nil, nil
            storage.changed()
        end)
    end
end

local draw -- below, once it's all made
page = storage.page("Lists", function() draw() end)

local picker = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
picker:SetWidth(DROPDOWN)
picker:SetPoint("TOPLEFT", 0, -2)
-- At login: setting it up builds the menu, which reads the saved lists
S.register.playerLogin(function() picker:SetupMenu(listsMenu) end)

local nameBox
local new = makeLink(page, "+ New list", function()
    current, asText = lists.create("New list"), false
    storage.changed() -- again, now it's the one shown
    nameBox:SetFocus()
    nameBox:HighlightText()
end)
new:SetPoint("TOPRIGHT", -4, -6)

local none = page:CreateFontString(nil, "OVERLAY", "GameFontDisable")
none:SetPoint("TOP", 0, -60)
none:SetText("No lists yet. Make one with + New list.")

-- Its settings: name, Track, Edit as text, Delete
local settings = CreateFrame("Frame", nil, page)
settings:SetPoint("TOPLEFT", 0, -28)
settings:SetPoint("TOPRIGHT", 0, -28)
settings:SetHeight(TOP - 28)

nameBox = makeBox(settings, 150, function(_, text)
    if text ~= "" then lists.rename(shown(), text) else storage.changed() end
end)
nameBox:SetPoint("LEFT", 6, 0)

local track = CreateFrame("CheckButton", nil, settings, "UICheckButtonTemplate")
track:SetSize(22, 22)
track:SetPoint("LEFT", nameBox, "RIGHT", 10, 0)
track.text:SetFontObject("GameFontHighlightSmall")
track.text:SetText("Track")
track:SetScript("OnClick", function(self) lists.setTracked(shown(), self:GetChecked()) end)

local deleteButton = makeLink(settings, "Delete list", function()
    if armedList == shown() then
        armedList = nil
        lists.delete(shown())
    else
        armedList = shown()
        storage.changed()
    end
end)
deleteButton:SetPoint("RIGHT", -4, 0)

local textButton = makeLink(settings, "Edit as text", function()
    if not asText then
        asText, textProblem = true, nil
        textBox:SetText(toText(shown()))
        textBox:SetFocus()
        storage.changed()
        return
    end
    local items, problem = fromText(textBox:GetText())
    textProblem = problem
    if items then
        asText = false
        lists.replace(shown(), items)
    else
        storage.changed()
    end
end)
textButton:SetPoint("RIGHT", deleteButton, "LEFT", -14, 0)

-- The items
itemScroll = storage.inset(page)
itemScroll:SetPoint("TOPLEFT", 0, -TOP)
itemScroll:SetPoint("BOTTOMRIGHT", 0, ADD)
local scroll = storage.scrollFrame(itemScroll)
scroll:SetPoint("TOPLEFT", 6, -6)
scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR - 2, 6)
list = CreateFrame("Frame", nil, scroll)
list:SetSize(storage.VAULT_WIDTH - SCROLL_BAR - 14, 1)
scroll:SetScrollChild(list)

local empty = itemScroll:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
empty:SetPoint("TOP", 0, -20)
empty:SetText("Nothing on it yet. Add items below.")

-- Edit as text, in the items' place
textScroll = CreateFrame("ScrollFrame", nil, page, "InputScrollFrameTemplate")
textScroll:SetPoint("TOPLEFT", 6, -TOP - 6)
textScroll:SetPoint("BOTTOMRIGHT", -6, ADD + 6)
textScroll.CharCount:Hide()
textBox = textScroll.EditBox
textBox:SetFontObject("ChatFontNormal")
textBox:SetWidth(storage.VAULT_WIDTH - 30)

-- The add box: a name or ID, then how many
addBar = CreateFrame("Frame", nil, page)
addBar:SetPoint("BOTTOMLEFT")
addBar:SetPoint("BOTTOMRIGHT")
addBar:SetHeight(ADD)

local addLabel = addBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
addLabel:SetPoint("LEFT", 4, 0)
addLabel:SetText("Add")

local addCount
local addItem = CreateFrame("EditBox", nil, addBar, "InputBoxTemplate")
addItem:SetSize(220, 20)
addItem:SetPoint("LEFT", addLabel, "RIGHT", 10, 0)
addItem:SetAutoFocus(false)
addItem:SetScript("OnEscapePressed", EditBox_ClearFocus)
addItem:SetScript("OnTabPressed", function() addCount:SetFocus() end)

addCount = CreateFrame("EditBox", nil, addBar, "InputBoxTemplate")
addCount:SetSize(WANT, 20)
addCount:SetPoint("LEFT", addItem, "RIGHT", 10, 0)
addCount:SetAutoFocus(false)
addCount:SetNumeric(true)
addCount:SetScript("OnEscapePressed", EditBox_ClearFocus)
addCount:SetScript("OnTabPressed", function() addItem:SetFocus() end)

local addProblem = addBar:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
addProblem:SetPoint("LEFT", addCount, "RIGHT", 10, 0)
addProblem:SetPoint("RIGHT", -4, 0)
addProblem:SetJustifyH("LEFT")
addProblem:SetWordWrap(false)

local function addTyped()
    local itemID = lists.findItem(addItem:GetText())
    if itemID == nil then
        addProblem:SetText("No item called that")
        return
    end
    addProblem:SetText("")
    lists.add(shown(), itemID, tonumber(addCount:GetText()) or 1)
    addItem:SetText("")
    addCount:SetText("")
    addItem:SetFocus()
end
addItem:SetScript("OnEnterPressed", addTyped)
addCount:SetScript("OnEnterPressed", addTyped)

draw = function()
    local id = shown()
    picker:GenerateMenu()
    picker:SetShown(id ~= nil)
    none:SetShown(id == nil)
    settings:SetShown(id ~= nil)
    itemScroll:SetShown(id ~= nil and not asText)
    textScroll:SetShown(id ~= nil and asText)
    addBar:SetShown(id ~= nil and not asText)
    if id == nil then return end

    showText(nameBox, lists.name(id))
    track:SetChecked(lists.isTracked(id))
    deleteButton:SetText(armedList == id and "|cffff5555Click again to delete|r" or "Delete list")
    deleteButton:SetWidth(deleteButton:GetFontString():GetStringWidth() + 4)
    textButton:SetText(asText and (textProblem and "|cffff5555Can't find: " .. textProblem .. "|r  Done" or "Done") or "Edit as text")
    textButton:SetWidth(textButton:GetFontString():GetStringWidth() + 4)
    if not asText then
        fillItems(id)
        empty:SetShown(next(lists.items(id)) == nil)
    end
end
