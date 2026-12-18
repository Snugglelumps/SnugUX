--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault's Storage tab
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- The details for a character linked for storage, under the network panel
-- (window.lua):
--   Its storage priority and keep free, with how many slots it has free to
--   use on the right.
--   Then Bags and Bank, each bag a box: a dot, its name and used/total, and a
--   square for each slot, lit where something is. Two rows of squares, or
--   more once that's wider than BAG_MOST_COLUMNS. A bag on the network is
--   tinted and edged teal. Click a bag to put it on the network, again to
--   take it off. Empty bag-bar slots are small squares after the bags.
--   Bank says to visit it when the character's bank hasn't been seen yet.
--   It scrolls when there's more than fits.

local BAGS_TOP = 92              -- the bags start this far down the details panel
local KEEP_FREE_NOTE_GAP = 34
local HINT_BOTTOM = 10
local HINT_AREA_HEIGHT = 28      -- kept clear at the bottom for the hint
local SECTION_LABEL_HEIGHT = 16
local SECTION_BOTTOM_GAP = 14
local SLOT_SIZE = 13
local SLOT_GAP = 2
local BAG_MOST_COLUMNS = 12
local BAG_BOX_PADDING = 6
local BAG_HEADER_HEIGHT = 16
local BAG_BOX_EXTRA_HEIGHT = 2
local BAG_BOX_MIN_CONTENT_WIDTH = 130
local BAG_DOT_SIZE = 6
local BAG_DOT_LEFT = 1           -- past the padding
local BAG_DOT_TOP = 2            -- past the padding
local BAG_NAME_GAP = 5           -- from the dot
local BAG_COUNT_ROOM = 46        -- kept clear of the name for the dot and used/total
local BAG_GAP = 6
local EMPTY_BAG_SLOT_SIZE = 24

local detail = S.vault.detailTab("Storage") -- its drawDetail is set at the bottom

local storagePriorityStepper = S.vault.makeStepper(detail, "Storage priority",
    function()
        S.network.stepPriority(S.vault.pickedName(), "storage", -1)
    end,
    function()
        S.network.stepPriority(S.vault.pickedName(), "storage", 1)
    end)
storagePriorityStepper:SetPoint("TOPLEFT", detail, "TOPLEFT", S.vault.DETAIL_INSET, -S.vault.DETAIL_FIRST_ROW_TOP)

local keepFreeStepper = S.vault.makeStepper(detail, "Keep free",
    function()
        S.network.stepKeepFree(S.vault.pickedName(), -1)
    end,
    function()
        S.network.stepKeepFree(S.vault.pickedName(), 1)
    end)
keepFreeStepper:SetPoint("TOPLEFT", storagePriorityStepper, "BOTTOMLEFT", 0, -S.vault.DETAIL_ROW_GAP)

local keepFreeNote = detail:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
keepFreeNote:SetPoint("LEFT", keepFreeStepper.valueText, "RIGHT", KEEP_FREE_NOTE_GAP, 0)
keepFreeNote:SetText("of the bags on the network")

local availText = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
availText:SetPoint("TOP", keepFreeStepper, "TOP", 0, -3)
availText:SetPoint("RIGHT", detail, "RIGHT", -S.vault.DETAIL_INSET, 0)

local hintText = detail:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hintText:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", S.vault.DETAIL_INSET, HINT_BOTTOM)
hintText:SetText("Click a bag to put it on the network. Click again to take it off.")

local scrollArea = S.vault.makeScrollArea(detail)

local bagsLabel = scrollArea.content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
local bankLabel = scrollArea.content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bag boxes
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function bagName(bagID, container)
    if container.bagItemID then
        return C_Item.GetItemNameByID(container.bagItemID) or "Bag"
    end
    if bagID == Enum.BagIndex.Backpack then
        return "Backpack"
    end
    if bagID == S.storage.bankBags()[1] then
        return "Bank"
    end
    return "Bank bag"
end

local function usedSlots(container)
    local count = 0
    for _ in pairs(container.items) do
        count = count + 1
    end
    return count
end

-- Bag boxes and empty-slot squares are made once and reused
local bagBoxes = {}
local emptySlotSquares = {}

local function getBagBox(boxIndex)
    if bagBoxes[boxIndex] then
        return bagBoxes[boxIndex]
    end
    local box = CreateFrame("Button", nil, scrollArea.content, "BackdropTemplate")
    S.vault.makeSoftBox(box, S.vault.COLOR_BOX_BACKGROUND, S.vault.COLOR_BOX_BORDER, S.vault.BOX_EDGE_SIZE)
    box.dot = box:CreateTexture(nil, "ARTWORK")
    box.nameText = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.nameText:SetPoint("LEFT", box.dot, "RIGHT", BAG_NAME_GAP, 0)
    box.nameText:SetJustifyH("LEFT")
    box.nameText:SetWordWrap(false)
    box.countText = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.slotTextures = {}

    -- box.characterName, box.bagID, box.bagName and box.isOnNetwork are set on every draw
    box:SetScript("OnClick", function(self)
        S.network.toggleBag(self.characterName, self.bagID)
    end)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.isOnNetwork then
            GameTooltip:SetText(self.bagName .. ": on the network")
            GameTooltip:AddLine("Click to take it off.", 1, 1, 1)
        else
            GameTooltip:SetText(self.bagName .. ": off the network")
            GameTooltip:AddLine("Click to put it on the network.", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", GameTooltip_Hide)
    S.vault.scrollWithWheel(box, scrollArea)

    bagBoxes[boxIndex] = box
    return box
end

local function getEmptySlotSquare(squareIndex)
    if emptySlotSquares[squareIndex] then
        return emptySlotSquares[squareIndex]
    end
    local square = CreateFrame("Frame", nil, scrollArea.content, "BackdropTemplate")
    S.vault.makeSoftBox(square, S.vault.COLOR_EMPTY_SLOT, S.vault.COLOR_BOX_BORDER, S.vault.SMALL_EDGE_SIZE)
    square:EnableMouse(true)
    square:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Empty bag slot")
        GameTooltip:Show()
    end)
    square:SetScript("OnLeave", GameTooltip_Hide)
    S.vault.scrollWithWheel(square, scrollArea)
    emptySlotSquares[squareIndex] = square
    return square
end

-- One bag's box and its grid of slots. Sizes, gaps and padding are all whole
-- screen pixels, so every square comes out the same size.
local function fillBagBox(box, characterName, bagID, container)
    local slotSize = S.vault.snap(SLOT_SIZE)
    local slotGap = S.vault.snapAtLeastOnePixel(SLOT_GAP)
    local padding = S.vault.snap(BAG_BOX_PADDING)
    local headerHeight = S.vault.snap(BAG_HEADER_HEIGHT)
    local dotSize = S.vault.snapAtLeastOnePixel(BAG_DOT_SIZE)
    local columns = math.min(math.ceil(container.size / 2), BAG_MOST_COLUMNS)
    local rows = math.ceil(container.size / columns)
    local gridWidth = columns * slotSize + (columns - 1) * slotGap
    local gridHeight = rows * slotSize + (rows - 1) * slotGap
    local boxWidth = math.max(gridWidth, S.vault.snap(BAG_BOX_MIN_CONTENT_WIDTH)) + padding * 2
    local boxHeight = headerHeight + gridHeight + padding * 2 + S.vault.snap(BAG_BOX_EXTRA_HEIGHT)

    box.characterName = characterName
    box.bagID = bagID
    box.bagName = bagName(bagID, container)
    box.isOnNetwork = S.network.isOnNetwork(characterName, bagID)
    box:SetSize(boxWidth, boxHeight)

    box.dot:SetSize(dotSize, dotSize)
    box.dot:ClearAllPoints()
    box.dot:SetPoint("TOPLEFT", box, "TOPLEFT", padding + S.vault.snap(BAG_DOT_LEFT), -(padding + S.vault.snap(BAG_DOT_TOP)))
    box.countText:ClearAllPoints()
    box.countText:SetPoint("TOPRIGHT", box, "TOPRIGHT", -padding, -padding)
    box.nameText:SetText(box.bagName)
    box.nameText:SetWidth(boxWidth - padding * 2 - BAG_COUNT_ROOM)
    box.countText:SetText(usedSlots(container) .. "/" .. container.size)

    if box.isOnNetwork then
        S.vault.setBackgroundColor(box, S.vault.COLOR_ON_NETWORK_BACKGROUND)
        S.vault.setBorderColor(box, S.vault.COLOR_ON_NETWORK_BORDER)
        box.dot:SetColorTexture(S.vault.COLOR_ON_NETWORK_BORDER[1], S.vault.COLOR_ON_NETWORK_BORDER[2], S.vault.COLOR_ON_NETWORK_BORDER[3], 1)
        box.nameText:SetTextColor(1, 1, 1)
    else
        S.vault.setBackgroundColor(box, S.vault.COLOR_BOX_BACKGROUND)
        S.vault.setBorderColor(box, S.vault.COLOR_BOX_BORDER)
        box.dot:SetColorTexture(S.vault.COLOR_DOT_OFF[1], S.vault.COLOR_DOT_OFF[2], S.vault.COLOR_DOT_OFF[3], 1)
        box.nameText:SetTextColor(S.vault.COLOR_TEXT_MUTED[1], S.vault.COLOR_TEXT_MUTED[2], S.vault.COLOR_TEXT_MUTED[3])
    end

    for _, slotTexture in ipairs(box.slotTextures) do
        slotTexture:Hide()
    end
    for slotIndex = 1, container.size do
        local slotTexture = box.slotTextures[slotIndex]
        if slotTexture == nil then
            slotTexture = box:CreateTexture(nil, "ARTWORK")
            box.slotTextures[slotIndex] = slotTexture
        end
        local column = (slotIndex - 1) % columns
        local row = math.floor((slotIndex - 1) / columns)
        slotTexture:SetSize(slotSize, slotSize)
        slotTexture:ClearAllPoints()
        slotTexture:SetPoint("TOPLEFT", box, "TOPLEFT",
            padding + column * (slotSize + slotGap),
            -(padding + headerHeight + row * (slotSize + slotGap)))
        if container.items[slotIndex] then
            slotTexture:SetColorTexture(S.vault.COLOR_FILLED_SLOT[1], S.vault.COLOR_FILLED_SLOT[2], S.vault.COLOR_FILLED_SLOT[3], 1)
        else
            slotTexture:SetColorTexture(S.vault.COLOR_EMPTY_SLOT[1], S.vault.COLOR_EMPTY_SLOT[2], S.vault.COLOR_EMPTY_SLOT[3], 1)
        end
        slotTexture:Show()
    end
end

-- One section, Bags or Bank, as a wrapping row: bag boxes first, then empty
-- bag slots. Returns where the next section starts, and the next box's and
-- square's index.
local function layOutSection(characterName, title, bagIDs, label, top, boxIndex, squareIndex)
    local containers = S.storage.character(characterName).containers
    local sectionWidth = S.vault.snap(S.vault.CONTENT_WIDTH - S.vault.DETAIL_INSET * 2 - S.vault.SCROLL_BAR_SPACE)
    local gap = S.vault.snap(BAG_GAP)
    local squareSize = S.vault.snap(EMPTY_BAG_SLOT_SIZE)

    local seenAny = false
    for _, bagID in ipairs(bagIDs) do
        if containers[bagID] then
            seenAny = true
        end
    end
    if seenAny then
        label:SetText(title)
    else
        label:SetText(title .. "  |cff8a8a8aVisit the " .. title:lower() .. " on " .. characterName .. " to see it.|r")
    end
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", scrollArea.content, "TOPLEFT", 0, -top)

    local x = 0
    local y = top + S.vault.snap(SECTION_LABEL_HEIGHT)
    local rowHeight = 0

    for _, bagID in ipairs(bagIDs) do
        local container = containers[bagID]
        if container and container.size > 0 then
            local box = getBagBox(boxIndex)
            fillBagBox(box, characterName, bagID, container)
            if x > 0 and x + box:GetWidth() > sectionWidth then
                x = 0
                y = y + rowHeight + gap
                rowHeight = 0
            end
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", scrollArea.content, "TOPLEFT", x, -y)
            box:Show()
            x = x + box:GetWidth() + gap
            rowHeight = math.max(rowHeight, box:GetHeight())
            boxIndex = boxIndex + 1
        end
    end

    for _, bagID in ipairs(bagIDs) do
        local container = containers[bagID]
        if container and container.size == 0 then
            local square = getEmptySlotSquare(squareIndex)
            square:SetSize(squareSize, squareSize)
            if x > 0 and x + squareSize > sectionWidth then
                x = 0
                y = y + rowHeight + gap
                rowHeight = 0
            end
            square:ClearAllPoints()
            square:SetPoint("TOPLEFT", scrollArea.content, "TOPLEFT", x, -y)
            square:Show()
            x = x + squareSize + gap
            rowHeight = math.max(rowHeight, squareSize)
            squareIndex = squareIndex + 1
        end
    end

    return y + rowHeight + S.vault.snap(SECTION_BOTTOM_GAP), boxIndex, squareIndex
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function drawStorage(characterName)
    storagePriorityStepper.valueText:SetText(S.network.priority(characterName, "storage"))
    keepFreeStepper.valueText:SetText(S.network.keepFree(characterName))
    availText:SetText("|cff73d9b8" .. S.network.slotsAvail(characterName) .. "|r avail.")

    local inset = S.vault.snap(S.vault.DETAIL_INSET)
    local sectionWidth = S.vault.snap(S.vault.CONTENT_WIDTH - S.vault.DETAIL_INSET * 2 - S.vault.SCROLL_BAR_SPACE)
    scrollArea:ClearAllPoints()
    scrollArea:SetPoint("TOPLEFT", detail, "TOPLEFT", inset, -S.vault.snap(BAGS_TOP))
    scrollArea:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", inset, S.vault.snap(HINT_AREA_HEIGHT))
    scrollArea:SetWidth(sectionWidth)

    for _, box in ipairs(bagBoxes) do
        box:Hide()
    end
    for _, square in ipairs(emptySlotSquares) do
        square:Hide()
    end

    local carriedBags = {}
    for bagID = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        table.insert(carriedBags, bagID)
    end
    local bankTop, boxIndex, squareIndex = layOutSection(characterName, "Bags", carriedBags, bagsLabel, 0, 1, 1)
    local bottom = layOutSection(characterName, "Bank", S.storage.bankBags(), bankLabel, bankTop, boxIndex, squareIndex)
    scrollArea.content:SetSize(sectionWidth, bottom)
    S.vault.updateScrollBar(scrollArea)
end

detail.drawDetail = drawStorage
