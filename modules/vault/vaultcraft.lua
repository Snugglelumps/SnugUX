--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the craft preview
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Applied Energistics' crafting screen: pick how many, and see the whole plan
-- (recipes.lua's plan) before anything happens. Opened from Main
-- (vaultmain.lua), over the Vault.
--
-- One line per step, top down, each reagent under what it goes into:
--   "use 40"              taken from the network
--   "craft 5 · Stebben"   crafted, and by whom; a cooldown says how long
--   "missing 12"          in red: nobody has it and nobody can craft it
-- Along the bottom, whether it can all be done.
--
-- Start, with something missing, requests it (requests.lua): one request
-- group for no one, named after the craft, asking for what the network has
-- of each plus what's missing. Two crafts make two groups, so they gather
-- for both. The rest of Start is still to come: turning the plan into the
-- steps each character takes. Until then, with nothing missing, it stays
-- greyed.

local WIDTH = 440
local HEIGHT = 420
local ROW = 18
local ICON = 14
local INDENT = 14         -- per level deeper
local SCROLL_BAR = 22
local MAX_AMOUNT = 9999

local storage = S.storage

local itemID              -- what's being planned
local amount = 1
local missingItems = {}   -- [itemID] = count, in the plan as drawn

local window = CreateFrame("Frame", "SnugUXCraft", storage.vaultWindow, "PortraitFrameFlatTemplate")
window:SetSize(WIDTH, HEIGHT)
window:SetPoint("CENTER", storage.vaultWindow, "CENTER")
window:SetFrameStrata("DIALOG")
window:SetToplevel(true)
window:EnableMouse(true)
window:SetMovable(true)
window:SetClampedToScreen(true)
window:RegisterForDrag("LeftButton")
window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", window.StopMovingOrSizing)
window:Hide()
window:SetTitle("Craft")
table.insert(UISpecialFrames, "SnugUXCraft")

local name = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
name:SetPoint("TOPLEFT", 60, -34)
name:SetPoint("RIGHT", -12, 0)
name:SetJustifyH("LEFT")
name:SetWordWrap(false)

local draw -- below

-- How many: type it, or step it
local amountLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
amountLabel:SetPoint("TOPLEFT", 60, -60)
amountLabel:SetText("How many")

local amountBox = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
amountBox:SetSize(50, 20)
amountBox:SetPoint("LEFT", amountLabel, "RIGHT", 34, 0)
amountBox:SetAutoFocus(false)
amountBox:SetNumeric(true)
amountBox:SetMaxLetters(4)
amountBox:SetScript("OnEnterPressed", EditBox_ClearFocus)
amountBox:SetScript("OnTextChanged", function(self, typed)
    if not typed then return end
    amount = math.max(self:GetNumber(), 1)
    draw()
end)

local function stepAmount(step)
    amount = math.min(math.max(amount + step, 1), MAX_AMOUNT)
    amountBox:SetText(amount)
    draw()
end

local minus = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
minus:SetSize(20, 18)
minus:SetText("-")
minus:SetPoint("RIGHT", amountBox, "LEFT", -8, 0)
minus:SetScript("OnClick", function() stepAmount(-1) end)
local plus = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
plus:SetSize(20, 18)
plus:SetText("+")
plus:SetPoint("LEFT", amountBox, "RIGHT", 4, 0)
plus:SetScript("OnClick", function() stepAmount(1) end)

local box = storage.inset(window)
box:SetPoint("TOPLEFT", 10, -86)
box:SetPoint("BOTTOMRIGHT", -10, 64)
local scroll = storage.scrollFrame(box)
scroll:SetPoint("TOPLEFT", 6, -6)
scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR - 2, 6)
local list = CreateFrame("Frame", nil, scroll)
list:SetSize(WIDTH - 20 - SCROLL_BAR - 14, 1)
scroll:SetScrollChild(list)

local summary = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
summary:SetPoint("BOTTOMLEFT", 14, 40)
summary:SetPoint("RIGHT", -14, 0)
summary:SetJustifyH("LEFT")

local start = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
start:SetSize(100, 22)
start:SetPoint("BOTTOMRIGHT", -12, 10)
start:SetText("Start")
start:SetMotionScriptsWhileDisabled(true)
start:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Start")
    if self:IsEnabled() then
        GameTooltip:AddLine("Requests what's missing.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine("The crafting steps themselves aren't built yet.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
start:SetScript("OnClick", function()
    local name = (C_Item.GetItemNameByID(itemID) or ("Item " .. itemID)) .. " x" .. amount
    local groupID = S.requests.createGroup(name, {})
    local onNetwork = storage.networkItems()
    for missingID, count in pairs(missingItems) do
        S.requests.add(missingID, (onNetwork[missingID] or 0) + count, groupID)
    end
    print("|cffffd100SnugUX:|r what's missing is requested.")
    window:Hide()
end)
start:SetScript("OnLeave", GameTooltip_Hide)

local cancel = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
cancel:SetSize(100, 22)
cancel:SetPoint("RIGHT", start, "LEFT", -6, 0)
cancel:SetText("Cancel")
cancel:SetScript("OnClick", function() window:Hide() end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The plan's lines
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local rows = {}

local function makeRow()
    local row = CreateFrame("Frame", nil, list)
    row:SetHeight(ROW)
    row:SetPoint("LEFT")
    row:SetPoint("RIGHT")
    row:EnableMouse(true)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.what = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.what:SetPoint("RIGHT", -4, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.what, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- "use 40, craft 5 · Stebben (2 Hr), missing 12", leaving out what's 0
local function whatText(line)
    local parts = {}
    if line.use > 0 then table.insert(parts, "|cffccccccuse " .. line.use .. "|r") end
    if line.crafts > 0 then
        local craft = "|cff66ccffcraft " .. line.crafts .. " · " .. line.crafter
        local left = S.recipes.cooldownLeft(line.recipe)
        if left > 0 then craft = craft .. " (" .. SecondsToTime(left, true) .. ")" end
        table.insert(parts, craft .. "|r")
    end
    if line.missing > 0 then table.insert(parts, "|cffff4040missing " .. line.missing .. "|r") end
    return table.concat(parts, ", ")
end

draw = function()
    if itemID == nil then return end
    local lines = S.recipes.plan(itemID, amount)
    local missing = 0
    missingItems = {}
    for i, line in ipairs(lines) do
        rows[i] = rows[i] or makeRow()
        local row = rows[i]
        row.itemID = line.itemID
        row:SetPoint("TOP", 0, -(i - 1) * ROW)
        row.icon:SetPoint("LEFT", 4 + line.depth * INDENT, 0)
        row.icon:SetTexture(C_Item.GetItemIconByID(line.itemID))
        row.name:SetText(line.count .. " " .. (C_Item.GetItemNameByID(line.itemID) or ("item " .. line.itemID)))
        row.what:SetText(whatText(line))
        row:Show()
        if line.missing > 0 then
            missing = missing + 1
            missingItems[line.itemID] = (missingItems[line.itemID] or 0) + line.missing
        end
    end
    for i = #lines + 1, #rows do rows[i]:Hide() end
    list:SetHeight(math.max(1, #lines * ROW))

    if missing > 0 then
        summary:SetText("|cffff4040" .. missing .. (missing == 1 and " thing is" or " things are") .. " missing.|r")
    else
        summary:SetText("|cff55ee55The network has or can craft all of it.|r")
    end
    start:SetEnabled(missing > 0)
end

S.storage.onChange(function()
    if window:IsShown() then draw() end
end)

-- Opens the preview for one of it, or one craft's worth
function storage.openCraft(item)
    itemID = item
    local _, recipe = S.recipes.crafterFor(item)
    amount = recipe and recipe.makes or 1
    amountBox:SetText(amount)
    window:SetPortraitToAsset(C_Item.GetItemIconByID(item))
    name:SetText(C_Item.GetItemNameByID(item) or ("item " .. item))
    window:Show()
    draw()
end
