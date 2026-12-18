--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault's Recipes tab
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- The details for a character linked as a crafter, under the network panel
-- (window.lua):
--   Its crafting priority.
--   A chip for each profession it has recipes registered in (recipes.lua),
--   with its skill. Pick one to list its recipes. Beside them, when its
--   recipes were last read, which is the last time that profession's window
--   was open on that character.
--   A search box, by recipe name.
--   The list, under the profession window's own categories, each folding
--   open and shut (all open while searching). A category's "Add all" puts
--   every recipe under it on the network, or "Take all off" when they all
--   are. A recipe on the network is tinted teal with a teal bar; off it,
--   it's greyed. Click a recipe to put it on or take it off. On the right, a
--   cooldown's time left, and, when more than one crafter has it on, this
--   crafter's place in the crafting order (1st, 2nd...). Hovering one shows
--   its reagents against what the network holds (red when short), its
--   cooldown, and the crafting order.
--   It scrolls when there's more than fits.

local PROFESSION_CHIPS_TOP = 66
local PROFESSION_CHIP_HEIGHT = 22
local PROFESSION_CHIP_PADDING = 10
local PROFESSION_CHIP_GAP = 6
local SCANNED_TEXT_GAP = 10
local SEARCH_BOX_TOP = 67
local SEARCH_BOX_WIDTH = 170
local SEARCH_BOX_HEIGHT = 20
local SEARCH_PLACEHOLDER_INSET = 2
local RECIPE_LIST_TOP = 100
local RECIPE_HEADER_HEIGHT = 20
local RECIPE_HEADER_GAP = 6
local RECIPE_ROW_HEIGHT = 20
local RECIPE_ROW_GAP = 2
local RECIPE_ROW_INSET = 6
local RECIPE_ON_BAR_WIDTH = 2
local RECIPE_ICON_SIZE = 14
local RECIPE_ICON_GAP = 6
local TOGGLE_ICON_SIZE = 14
local TOGGLE_ICON_GAP = 4
local COOLDOWN_ICON_SIZE = 12
local COOLDOWN_ICON_GAP = 4
local COOLDOWN_TO_RANK_GAP = 8
local RANK_COLUMN_WIDTH = 30
local ICON_EDGE_CROP = 0.08      -- trimmed off each side of an icon, to hide its border
local DIMMED_ICON_ALPHA = 0.6
local COOLDOWN_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local SECONDS_PER_MINUTE = 60
local SECONDS_PER_HOUR = 3600
local SECONDS_PER_DAY = 86400

-- For this sitting
local selectedProfession = {} -- [crafter] = profession name
local collapsedCategories = {} -- ["crafter:profession:category"] = true
local searchText = ""

local detail = S.vault.detailTab("Recipes") -- its drawDetail is set at the bottom

local craftingPriorityStepper = S.vault.makeStepper(detail, "Crafting priority",
    function()
        S.network.stepPriority(S.vault.pickedName(), "crafting", -1)
    end,
    function()
        S.network.stepPriority(S.vault.pickedName(), "crafting", 1)
    end)
craftingPriorityStepper:SetPoint("TOPLEFT", detail, "TOPLEFT", S.vault.DETAIL_INSET, -S.vault.DETAIL_FIRST_ROW_TOP)

local scannedText = detail:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

local searchBox = CreateFrame("EditBox", nil, detail, "InputBoxTemplate")
searchBox:SetAutoFocus(false)
searchBox:SetFontObject("GameFontHighlightSmall")
local searchPlaceholder = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
searchPlaceholder:SetPoint("LEFT", searchBox, "LEFT", SEARCH_PLACEHOLDER_INSET, 0)
searchPlaceholder:SetText("Search recipes")
searchBox:SetScript("OnTextChanged", function(self)
    searchText = self:GetText():lower()
    searchPlaceholder:SetShown(self:GetText() == "")
    S.vault.draw()
end)
searchBox:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
end)
searchBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
end)

local noRecipesText = detail:CreateFontString(nil, "OVERLAY", "GameFontDisable")
noRecipesText:SetPoint("CENTER")

local scrollArea = S.vault.makeScrollArea(detail)

local noMatchText = scrollArea.content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
noMatchText:SetPoint("TOPLEFT", scrollArea.content, "TOPLEFT", 0, 0)
noMatchText:SetText("No recipes match.")

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Lookups
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- 1 -> "1st", 2 -> "2nd", 3 -> "3rd", 4 -> "4th", 11 -> "11th", 21 -> "21st"
local function ordinal(number)
    local lastTwoDigits = number % 100
    local lastDigit = number % 10
    if lastTwoDigits >= 11 and lastTwoDigits <= 13 then
        return number .. "th"
    elseif lastDigit == 1 then
        return number .. "st"
    elseif lastDigit == 2 then
        return number .. "nd"
    elseif lastDigit == 3 then
        return number .. "rd"
    end
    return number .. "th"
end

-- "just now", "1 minute ago", "3 hours ago", "2 days ago"
local function timeAgo(seconds)
    local units = {
        { name = "day", seconds = SECONDS_PER_DAY },
        { name = "hour", seconds = SECONDS_PER_HOUR },
        { name = "minute", seconds = SECONDS_PER_MINUTE },
    }
    for _, unit in ipairs(units) do
        local count = math.floor(seconds / unit.seconds)
        if count == 1 then
            return "1 " .. unit.name .. " ago"
        elseif count > 1 then
            return count .. " " .. unit.name .. "s ago"
        end
    end
    return "just now"
end

-- The professions it has recipes registered in, by name
local function professionsWithRecipes(crafter)
    local seen = {}
    local professionNames = {}
    for _, recipe in pairs(S.recipes.of(crafter)) do
        if seen[recipe.profession] == nil then
            seen[recipe.profession] = true
            table.insert(professionNames, recipe.profession)
        end
    end
    table.sort(professionNames)
    return professionNames
end

-- Its skill in a profession as of its last login, or nil
local function skillIn(crafter, professionName)
    for _, profession in ipairs(S.network.professions(crafter)) do
        if profession.name == professionName then
            return profession.skill
        end
    end
    return nil
end

-- Every linked crafter with it on the network, by crafting priority
local function craftersWithItOn(itemID)
    local crafters = {}
    for _, crafter in ipairs(S.network.withRole("crafting")) do
        if S.recipes.of(crafter)[itemID] ~= nil and not S.recipes.isRemoved(crafter, itemID) then
            table.insert(crafters, crafter)
        end
    end
    return crafters
end

-- The profession's recipes that match the search, by category:
-- { { name, itemIDs = { itemID, ... } }, ... }, both sorted by name
local function recipeCategories(crafter, professionName)
    local recipesOfCrafter = S.recipes.of(crafter)
    local categoryByName = {}
    local categoryList = {}
    for itemID, recipe in pairs(recipesOfCrafter) do
        local matches = searchText == "" or recipe.name:lower():find(searchText, 1, true) ~= nil
        if recipe.profession == professionName and matches then
            local categoryName = recipe.category or "Other"
            if categoryByName[categoryName] == nil then
                categoryByName[categoryName] = { name = categoryName, itemIDs = {} }
                table.insert(categoryList, categoryByName[categoryName])
            end
            table.insert(categoryByName[categoryName].itemIDs, itemID)
        end
    end
    table.sort(categoryList, function(first, second)
        return first.name < second.name
    end)
    for _, category in ipairs(categoryList) do
        table.sort(category.itemIDs, function(first, second)
            return recipesOfCrafter[first].name < recipesOfCrafter[second].name
        end)
    end
    return categoryList
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Profession chips
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local professionChips = {}

local function getProfessionChip(chipIndex)
    if professionChips[chipIndex] then
        return professionChips[chipIndex]
    end
    local chip = CreateFrame("Button", nil, detail, "BackdropTemplate")
    S.vault.makeSoftBox(chip, S.vault.COLOR_BOX_BACKGROUND, S.vault.COLOR_BOX_BORDER, S.vault.BOX_EDGE_SIZE)
    chip.label = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    chip.label:SetPoint("CENTER")
    -- chip.crafter, chip.professionName and chip.scannedWords are set on every draw
    chip:SetScript("OnClick", function(self)
        selectedProfession[self.crafter] = self.professionName
        S.vault.draw()
    end)
    chip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Recipes as of the last time " .. self.crafter .. " opened " .. self.professionName
            .. " (" .. self.scannedWords .. ").", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    chip:SetScript("OnLeave", GameTooltip_Hide)
    professionChips[chipIndex] = chip
    return chip
end

-- "2 days ago", or "not yet" when it's never been read
local function scannedWords(crafter, professionName)
    local readAt = S.recipes.readAt(crafter, professionName)
    if readAt == nil then
        return "not yet"
    end
    return timeAgo(time() - readAt)
end

-- Returns how far right the chips reach
local function drawProfessionChips(crafter, professionNames)
    local chipsTop = S.vault.snap(PROFESSION_CHIPS_TOP)
    local chipHeight = S.vault.snap(PROFESSION_CHIP_HEIGHT)
    local chipPadding = S.vault.snap(PROFESSION_CHIP_PADDING)
    local chipGap = S.vault.snap(PROFESSION_CHIP_GAP)
    local chipLeft = S.vault.snap(S.vault.DETAIL_INSET)

    for _, chip in ipairs(professionChips) do
        chip:Hide()
    end
    for chipIndex, professionName in ipairs(professionNames) do
        local chip = getProfessionChip(chipIndex)
        chip.crafter = crafter
        chip.professionName = professionName
        chip.scannedWords = scannedWords(crafter, professionName)
        local skill = skillIn(crafter, professionName)
        if skill ~= nil then
            chip.label:SetText(professionName .. "  |cffa0a0a0" .. skill .. "|r")
        else
            chip.label:SetText(professionName)
        end
        local chipWidth = S.vault.snap(chip.label:GetStringWidth() + chipPadding * 2)
        chip:SetSize(chipWidth, chipHeight)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", detail, "TOPLEFT", chipLeft, -chipsTop)
        if selectedProfession[crafter] == professionName then
            S.vault.setBorderColor(chip, S.vault.COLOR_SELECTED_BORDER)
        else
            S.vault.setBorderColor(chip, S.vault.COLOR_BOX_BORDER)
        end
        chip:Show()
        chipLeft = chipLeft + chipWidth + chipGap
    end
    return chipLeft
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The list
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local categoryRows = {}
local recipeRows = {}

local function getCategoryRow(rowIndex)
    if categoryRows[rowIndex] then
        return categoryRows[rowIndex]
    end
    local categoryRow = CreateFrame("Button", nil, scrollArea.content)
    categoryRow.toggleIcon = categoryRow:CreateTexture(nil, "ARTWORK")
    categoryRow.toggleIcon:SetPoint("LEFT", categoryRow, "LEFT", 0, 0)
    categoryRow.nameText = categoryRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    categoryRow.nameText:SetPoint("LEFT", categoryRow.toggleIcon, "RIGHT", TOGGLE_ICON_GAP, 0)
    categoryRow.addAllLink = S.vault.makeTextLink(categoryRow)
    categoryRow.addAllLink:SetPoint("RIGHT", categoryRow, "RIGHT", 0, 0)

    -- categoryRow.collapseKey, .crafter, .itemIDs and .allOnNetwork are set on every draw
    categoryRow:SetScript("OnClick", function(self)
        if collapsedCategories[self.collapseKey] then
            collapsedCategories[self.collapseKey] = nil
        else
            collapsedCategories[self.collapseKey] = true
        end
        S.vault.draw()
    end)
    categoryRow.addAllLink:SetScript("OnClick", function(self)
        local row = self:GetParent()
        for _, itemID in ipairs(row.itemIDs) do
            S.recipes.setRemoved(row.crafter, itemID, row.allOnNetwork)
        end
    end)
    S.vault.scrollWithWheel(categoryRow, scrollArea)
    S.vault.scrollWithWheel(categoryRow.addAllLink, scrollArea)

    categoryRows[rowIndex] = categoryRow
    return categoryRow
end

-- Recipe rows are plain lines: no border. On the network they get a faint
-- teal tint and a slim teal bar at the left; off it, nothing.
local function getRecipeRow(rowIndex)
    if recipeRows[rowIndex] then
        return recipeRows[rowIndex]
    end
    local recipeRow = CreateFrame("Button", nil, scrollArea.content)
    recipeRow.onTint = recipeRow:CreateTexture(nil, "BACKGROUND")
    recipeRow.onTint:SetAllPoints(recipeRow)
    recipeRow.onTint:SetColorTexture(S.vault.COLOR_ON_NETWORK_BACKGROUND[1], S.vault.COLOR_ON_NETWORK_BACKGROUND[2],
        S.vault.COLOR_ON_NETWORK_BACKGROUND[3], S.vault.COLOR_ON_NETWORK_BACKGROUND[4])
    recipeRow.onBar = recipeRow:CreateTexture(nil, "ARTWORK")
    recipeRow.onBar:SetColorTexture(S.vault.COLOR_ON_NETWORK_BORDER[1], S.vault.COLOR_ON_NETWORK_BORDER[2], S.vault.COLOR_ON_NETWORK_BORDER[3], 1)
    recipeRow.hoverTint = recipeRow:CreateTexture(nil, "HIGHLIGHT")
    recipeRow.hoverTint:SetAllPoints(recipeRow)
    recipeRow.hoverTint:SetColorTexture(S.vault.COLOR_ROW_HOVER[1], S.vault.COLOR_ROW_HOVER[2], S.vault.COLOR_ROW_HOVER[3], S.vault.COLOR_ROW_HOVER[4])
    recipeRow.icon = recipeRow:CreateTexture(nil, "ARTWORK")
    recipeRow.icon:SetTexCoord(ICON_EDGE_CROP, 1 - ICON_EDGE_CROP, ICON_EDGE_CROP, 1 - ICON_EDGE_CROP)
    recipeRow.nameText = recipeRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    recipeRow.nameText:SetJustifyH("LEFT")
    recipeRow.cooldownIcon = recipeRow:CreateTexture(nil, "ARTWORK")
    recipeRow.cooldownIcon:SetTexture(COOLDOWN_ICON)
    recipeRow.cooldownIcon:SetTexCoord(ICON_EDGE_CROP, 1 - ICON_EDGE_CROP, ICON_EDGE_CROP, 1 - ICON_EDGE_CROP)
    recipeRow.cooldownText = recipeRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    recipeRow.cooldownText:SetTextColor(S.vault.COLOR_TEXT_FULL[1], S.vault.COLOR_TEXT_FULL[2], S.vault.COLOR_TEXT_FULL[3])
    recipeRow.rankText = recipeRow:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    recipeRow.rankText:SetJustifyH("RIGHT")

    -- recipeRow.crafter, .itemID, .recipe, .isOnNetwork and .craftersWithIt are set on every draw
    recipeRow:SetScript("OnClick", function(self)
        S.recipes.setRemoved(self.crafter, self.itemID, self.isOnNetwork)
    end)
    recipeRow:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.recipe.name)
        local networkItems = S.storage.networkItems()
        for reagentID, need in pairs(self.recipe.reagents) do
            local reagentName = C_Item.GetItemNameByID(reagentID) or ("Item " .. reagentID)
            local have = networkItems[reagentID] or 0
            if have >= need then
                GameTooltip:AddDoubleLine(reagentName, have .. " / " .. need, 1, 1, 1, 1, 1, 1)
            else
                GameTooltip:AddDoubleLine(reagentName, have .. " / " .. need, 1, 1, 1, 1, 0.3, 0.3)
            end
        end
        local cooldownLeft = S.recipes.cooldownLeft(self.recipe)
        if cooldownLeft > 0 then
            GameTooltip:AddLine("Cooldown: ready in " .. SecondsToTime(cooldownLeft, true),
                S.vault.COLOR_TEXT_FULL[1], S.vault.COLOR_TEXT_FULL[2], S.vault.COLOR_TEXT_FULL[3])
        end
        if #self.craftersWithIt > 1 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Crafting order", S.vault.COLOR_TOOLTIP_HEADING[1], S.vault.COLOR_TOOLTIP_HEADING[2], S.vault.COLOR_TOOLTIP_HEADING[3])
            for place, crafter in ipairs(self.craftersWithIt) do
                if crafter == self.crafter then
                    GameTooltip:AddLine(ordinal(place) .. "  " .. crafter, S.vault.COLOR_TEXT_AVAIL[1], S.vault.COLOR_TEXT_AVAIL[2], S.vault.COLOR_TEXT_AVAIL[3])
                else
                    GameTooltip:AddLine(ordinal(place) .. "  " .. crafter, 1, 1, 1)
                end
            end
        end
        if self.isOnNetwork then
            GameTooltip:AddLine("Click to take it off the network.", S.vault.COLOR_TEXT_MUTED[1], S.vault.COLOR_TEXT_MUTED[2], S.vault.COLOR_TEXT_MUTED[3])
        else
            GameTooltip:AddLine("Click to put it on the network.", S.vault.COLOR_TEXT_MUTED[1], S.vault.COLOR_TEXT_MUTED[2], S.vault.COLOR_TEXT_MUTED[3])
        end
        GameTooltip:Show()
    end)
    recipeRow:SetScript("OnLeave", GameTooltip_Hide)
    S.vault.scrollWithWheel(recipeRow, scrollArea)

    recipeRows[rowIndex] = recipeRow
    return recipeRow
end

local function fillRecipeRow(recipeRow, crafter, itemID)
    local rowInset = S.vault.snap(RECIPE_ROW_INSET)
    local iconSize = S.vault.snap(RECIPE_ICON_SIZE)
    local barWidth = S.vault.snapAtLeastOnePixel(RECIPE_ON_BAR_WIDTH)
    local cooldownIconSize = S.vault.snap(COOLDOWN_ICON_SIZE)
    local recipe = S.recipes.of(crafter)[itemID]

    recipeRow.crafter = crafter
    recipeRow.itemID = itemID
    recipeRow.recipe = recipe
    recipeRow.isOnNetwork = not S.recipes.isRemoved(crafter, itemID)
    recipeRow.craftersWithIt = craftersWithItOn(itemID)

    recipeRow.onBar:SetSize(barWidth, recipeRow:GetHeight())
    recipeRow.onBar:ClearAllPoints()
    recipeRow.onBar:SetPoint("TOPLEFT", recipeRow, "TOPLEFT", 0, 0)

    recipeRow.icon:SetSize(iconSize, iconSize)
    recipeRow.icon:ClearAllPoints()
    recipeRow.icon:SetPoint("LEFT", recipeRow, "LEFT", rowInset, 0)
    recipeRow.icon:SetTexture(C_Item.GetItemIconByID(itemID))
    recipeRow.nameText:ClearAllPoints()
    recipeRow.nameText:SetPoint("LEFT", recipeRow.icon, "RIGHT", S.vault.snap(RECIPE_ICON_GAP), 0)
    recipeRow.nameText:SetText(recipe.name)

    -- Its place among the crafters with it on, only when there's more than one
    local place = nil
    for crafterIndex, crafterWithIt in ipairs(recipeRow.craftersWithIt) do
        if crafterWithIt == crafter then
            place = crafterIndex
        end
    end
    recipeRow.rankText:SetWidth(S.vault.snap(RANK_COLUMN_WIDTH))
    recipeRow.rankText:ClearAllPoints()
    recipeRow.rankText:SetPoint("RIGHT", recipeRow, "RIGHT", -rowInset, 0)
    if place ~= nil and #recipeRow.craftersWithIt > 1 then
        recipeRow.rankText:SetText(ordinal(place))
    else
        recipeRow.rankText:SetText("")
    end

    -- A cooldown shows only while it's counting down
    recipeRow.cooldownText:ClearAllPoints()
    recipeRow.cooldownText:SetPoint("RIGHT", recipeRow.rankText, "LEFT", -S.vault.snap(COOLDOWN_TO_RANK_GAP), 0)
    recipeRow.cooldownIcon:SetSize(cooldownIconSize, cooldownIconSize)
    recipeRow.cooldownIcon:ClearAllPoints()
    recipeRow.cooldownIcon:SetPoint("RIGHT", recipeRow.cooldownText, "LEFT", -S.vault.snap(COOLDOWN_ICON_GAP), 0)
    local cooldownLeft = S.recipes.cooldownLeft(recipe)
    if cooldownLeft > 0 then
        recipeRow.cooldownText:SetText(SecondsToTime(cooldownLeft, true))
        recipeRow.cooldownText:Show()
        recipeRow.cooldownIcon:Show()
    else
        recipeRow.cooldownText:Hide()
        recipeRow.cooldownIcon:Hide()
    end

    if recipeRow.isOnNetwork then
        recipeRow.onTint:Show()
        recipeRow.onBar:Show()
        recipeRow.nameText:SetTextColor(1, 1, 1)
        recipeRow.icon:SetDesaturated(false)
        recipeRow.icon:SetAlpha(1)
    else
        recipeRow.onTint:Hide()
        recipeRow.onBar:Hide()
        recipeRow.nameText:SetTextColor(S.vault.COLOR_TEXT_MUTED[1], S.vault.COLOR_TEXT_MUTED[2], S.vault.COLOR_TEXT_MUTED[3])
        recipeRow.icon:SetDesaturated(true)
        recipeRow.icon:SetAlpha(DIMMED_ICON_ALPHA)
    end
end

-- Category rows and recipe rows, top to bottom
local function drawRecipeList(crafter, professionName, listWidth)
    for _, categoryRow in ipairs(categoryRows) do
        categoryRow:Hide()
    end
    for _, recipeRow in ipairs(recipeRows) do
        recipeRow:Hide()
    end

    local categoryHeight = S.vault.snap(RECIPE_HEADER_HEIGHT)
    local rowHeight = S.vault.snap(RECIPE_ROW_HEIGHT)
    local rowGap = S.vault.snapAtLeastOnePixel(RECIPE_ROW_GAP)
    local toggleIconSize = S.vault.snap(TOGGLE_ICON_SIZE)
    local y = 0
    local categoryIndex = 1
    local recipeIndex = 1

    local categoryList = recipeCategories(crafter, professionName)
    for _, category in ipairs(categoryList) do
        local collapseKey = crafter .. ":" .. professionName .. ":" .. category.name
        local isCollapsed = collapsedCategories[collapseKey] == true and searchText == ""

        local categoryRow = getCategoryRow(categoryIndex)
        categoryRow.collapseKey = collapseKey
        categoryRow.crafter = crafter
        categoryRow.itemIDs = category.itemIDs
        categoryRow.allOnNetwork = true
        for _, itemID in ipairs(category.itemIDs) do
            if S.recipes.isRemoved(crafter, itemID) then
                categoryRow.allOnNetwork = false
            end
        end
        categoryRow:SetSize(listWidth, categoryHeight)
        categoryRow:ClearAllPoints()
        categoryRow:SetPoint("TOPLEFT", scrollArea.content, "TOPLEFT", 0, -y)
        categoryRow.toggleIcon:SetSize(toggleIconSize, toggleIconSize)
        if isCollapsed then
            categoryRow.toggleIcon:SetTexture("Interface\\Buttons\\UI-PlusButton-Up")
        else
            categoryRow.toggleIcon:SetTexture("Interface\\Buttons\\UI-MinusButton-Up")
        end
        categoryRow.nameText:SetText(category.name)
        if categoryRow.allOnNetwork then
            S.vault.setTextLink(categoryRow.addAllLink, "Take all off", categoryHeight)
        else
            S.vault.setTextLink(categoryRow.addAllLink, "Add all", categoryHeight)
        end
        categoryRow:Show()
        categoryIndex = categoryIndex + 1
        y = y + categoryHeight + rowGap

        if not isCollapsed then
            for _, itemID in ipairs(category.itemIDs) do
                local recipeRow = getRecipeRow(recipeIndex)
                recipeRow:SetSize(listWidth, rowHeight)
                recipeRow:ClearAllPoints()
                recipeRow:SetPoint("TOPLEFT", scrollArea.content, "TOPLEFT", 0, -y)
                fillRecipeRow(recipeRow, crafter, itemID)
                recipeRow:Show()
                recipeIndex = recipeIndex + 1
                y = y + rowHeight + rowGap
            end
        end
        y = y + S.vault.snap(RECIPE_HEADER_GAP)
    end

    noMatchText:SetShown(#categoryList == 0)
    scrollArea.content:SetSize(listWidth, math.max(y, rowHeight))
    S.vault.updateScrollBar(scrollArea)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function drawRecipes(crafter)
    craftingPriorityStepper.valueText:SetText(S.network.priority(crafter, "crafting"))

    local professionNames = professionsWithRecipes(crafter)
    local hasRecipes = #professionNames > 0
    noRecipesText:SetShown(not hasRecipes)
    noRecipesText:SetText("Open each profession on " .. crafter .. " to register its recipes.")
    scannedText:SetShown(hasRecipes)
    searchBox:SetShown(hasRecipes)
    scrollArea:SetShown(hasRecipes)
    if not hasRecipes then
        for _, chip in ipairs(professionChips) do
            chip:Hide()
        end
        scrollArea.track:Hide()
        scrollArea.thumb:Hide()
        return
    end

    -- The first profession until another's picked, or when the picked one's gone
    local pickedIsThere = false
    for _, professionName in ipairs(professionNames) do
        if professionName == selectedProfession[crafter] then
            pickedIsThere = true
        end
    end
    if not pickedIsThere then
        selectedProfession[crafter] = professionNames[1]
    end

    local chipsRight = drawProfessionChips(crafter, professionNames)
    local chipsMiddle = S.vault.snap(PROFESSION_CHIPS_TOP) + S.vault.snap(PROFESSION_CHIP_HEIGHT) / 2
    scannedText:ClearAllPoints()
    scannedText:SetPoint("LEFT", detail, "TOPLEFT", chipsRight + S.vault.snap(SCANNED_TEXT_GAP), -chipsMiddle)
    scannedText:SetText("Scanned " .. scannedWords(crafter, selectedProfession[crafter]))

    searchBox:SetSize(S.vault.snap(SEARCH_BOX_WIDTH), S.vault.snap(SEARCH_BOX_HEIGHT))
    searchBox:ClearAllPoints()
    searchBox:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -S.vault.snap(S.vault.DETAIL_INSET), -S.vault.snap(SEARCH_BOX_TOP))

    local inset = S.vault.snap(S.vault.DETAIL_INSET)
    local listWidth = S.vault.snap(S.vault.CONTENT_WIDTH - S.vault.DETAIL_INSET * 2 - S.vault.SCROLL_BAR_SPACE)
    scrollArea:ClearAllPoints()
    scrollArea:SetPoint("TOPLEFT", detail, "TOPLEFT", inset, -S.vault.snap(RECIPE_LIST_TOP))
    scrollArea:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", inset, inset)
    scrollArea:SetWidth(listWidth)
    drawRecipeList(crafter, selectedProfession[crafter], listWidth)
end

detail.drawDetail = drawRecipes
