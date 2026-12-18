--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault's Main tab
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Every item on the network (network.lua), you included, and, as in Applied
-- Energistics, everything a linked crafter can make (recipes.lua): with none
-- on hand it says "Craft". No network area here (vault.lua): the items get
-- the room.
--
-- As in Applied Energistics, one grid of slots, filling the box, empty ones
-- showing. Search matches the name or the kind of item ("cloth", "herb",
-- "potion").
--
-- With Categories on, the items sit under a heading per category
-- (categories.lua) instead: yours first, as made, then the game's. A heading
-- says how many are under it; the toggle at its left folds it, and that's
-- remembered. Yours show even with nothing in them, so there's somewhere to
-- drop things. Searching hides the groups with nothing found.
-- Hovering an item says who holds how many, and where: who to log into.
--
-- Categories are made here, with them on: "+ New category" by the search box. Click one of
-- yours to change it, in a small card under its heading: its name, the words
-- that also catch items, and Delete, which asks for a second click. Boxes
-- save on Enter or clicking away; Escape puts them back and closes it, and
-- so does clicking anywhere else. The game's own only fold.
-- Drag an item onto one of your headings to put it there.
--
-- Click a "Craft" item, or right-click any craftable one, to open the craft
-- preview (vaultcraft.lua).
-- Right-click an item:
--   Ask for a stack, or for how many (the box the game uses to split a
--   stack). Asking adds to what you'd asked for, up to what your other linked
--   characters hold. Only when they hold some.
--   Craft...: when a linked crafter can make it.
--   Stow at: its own stow rule (routes.lua), straight to that character.
--   Category: put it in one of yours, or back in the game's own.
-- Your requests, along the bottom: click one to take it back. An item dropped
-- there, from your bags or the grid, asks for a stack.
-- Under them, the postage your linked characters have paid each other.
--
-- Down the window's left edge, outside it, as in Applied Energistics,
-- buttons that step through their modes (click: next, right-click: back):
--   View: stored and craftable, only stored, only craftable.
--   Sort by: name, amount or quality (inside each category, with them on).
--   Direction: up or down.
--   Categories: off, or a heading per category.
-- Items show in slots, bordered in their quality's colour from green up.
-- Craftable ones with none on hand are greyed, with "Craft".
--
-- Tradeoff: an item shows once, under its one category, even when a keyword
-- of another of yours would also catch it.
--
-- SnugUXStorageDB.mainFolded[category key] = true
-- SnugUXStorageDB.mainView = { show, sortBy, descending, grouped }

local ICON = 32           -- a slot; the icon sits inside it, INSET in
local INSET = 3
local GAP = 4             -- between slots: wide enough to read at any scale
local HEADING = 22
local GROUP_GAP = 6       -- under a group's last row
local FOLD = 14           -- the fold toggle
local SEARCH = 22         -- the search box's row
local NEW = 110           -- "+ New category"
local REQUEST_TITLE = 18  -- "Your requests" and the postage
local REQUESTS = 44       -- one row of icons
local SCROLL_BAR = 22
local COLUMNS = math.floor((S.storage.VAULT_WIDTH - SCROLL_BAR - 12) / (ICON + GAP)) -- as many as fit
local SIDE = 34           -- a mode button, down the left edge
local SIDE_GAP = 8
local SIDE_TOP = 64       -- from the window's top
local SLOT_BG = { 0.07, 0.07, 0.08 } -- a slot, darker than the box (vault.lua)
local EDITOR_WIDTH = 300
local EDITOR_HEIGHT = 96
local LABEL = 110         -- a setting's name, to its box

local storage = S.storage
local routes = S.routes
local categories = S.categories

local page, search, grid, gridScroll, requestBox, requestItems, postage
local new -- "+ New category", made below
local gridButtons, requestButtons, headings, emptySlots = {}, {}, {}, {}
local openEditor -- below

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Asking
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Adds count to what you've asked for, up to what your other characters hold
local function askFor(itemID, count)
    local wanted = storage.wants()[itemID] or 0
    storage.want(itemID, math.min(wanted + count, storage.others(itemID)))
    storage.changed()
end

local function stackOf(itemID)
    return C_Item.GetItemMaxStackSizeByID(itemID) or 1
end

-- The split box calls this with the number you picked
local function splitStack(button, count)
    askFor(button.itemID, count)
end

local function askHowMany(button)
    local left = storage.others(button.itemID) - (storage.wants()[button.itemID] or 0)
    if left <= 0 then return end
    button.SplitStack = splitStack
    StackSplitFrame:OpenStackSplitFrame(left, button, "BOTTOMLEFT", "TOPLEFT")
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The right-click menu
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function addStowMenu(menu, itemID)
    local key = routes.itemKey(itemID)
    local stowAt = menu:CreateButton("Stow at")
    stowAt:CreateRadio("No rule of its own", function() return routes.of(key) == nil end,
        function() routes.clear(key) end)
    for _, name in ipairs(S.network.withRole("storage")) do
        stowAt:CreateRadio(name, function() return routes.of(key) == name end,
            function() routes.set(key, name) end)
    end
end

local function addCategoryMenu(menu, itemID)
    local category = menu:CreateButton("Category")
    category:CreateRadio("The game's own", function() return not categories.byHand(itemID) end,
        function() categories.put(itemID, "class:0") end)
    for _, key in ipairs(categories.list()) do
        if categories.isCustom(key) then
            category:CreateRadio(categories.name(key), function() return categories.of(itemID) == key end,
                function() categories.put(itemID, key) end)
        end
    end
end

local function onItemClick(button, mouseButton)
    local itemID = button.itemID
    if mouseButton == "LeftButton" and button.amount == 0 then
        storage.openCraft(itemID)
        return
    end
    if mouseButton ~= "RightButton" then return end
    MenuUtil.CreateContextMenu(button, function(_, menu)
        menu:CreateTitle(C_Item.GetItemNameByID(itemID) or "")
        if storage.others(itemID) > 0 then
            menu:CreateButton("Ask for a stack (" .. stackOf(itemID) .. ")", function() askFor(itemID, stackOf(itemID)) end)
            menu:CreateButton("Ask for how many...", function() askHowMany(button) end)
        end
        if button.craftable then
            menu:CreateButton("Craft...", function() storage.openCraft(itemID) end)
        end
        menu:CreateDivider()
        addStowMenu(menu, itemID)
        addCategoryMenu(menu, itemID)
    end)
end

local function takeBack(button)
    storage.want(button.itemID, 0)
    storage.changed()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The icons
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- "bags 10, mail 20", leaving out the places with none
local function placesText(places, itemID)
    local parts = {}
    for _, place in ipairs({ "bags", "bank", "mail" }) do
        local count = places[place][itemID]
        if count then table.insert(parts, place .. " " .. count) end
    end
    return table.concat(parts, ", ")
end

-- Most first. You in green, the others in gold.
local function addOwners(itemID)
    local owners = {}
    for _, name in ipairs(S.network.linked()) do
        local places = storage.character(name)
        local count = (places.bags[itemID] or 0) + (places.bank[itemID] or 0) + (places.mail[itemID] or 0)
        if count > 0 then table.insert(owners, { name = name, count = count }) end
    end
    table.sort(owners, function(a, b) return a.count > b.count end)

    if #owners > 0 then GameTooltip:AddLine(" ") end
    for _, owner in ipairs(owners) do
        local r, g, b = 1, 0.82, 0
        if owner.name == storage.me then r, g, b = 0.5, 1, 0.5 end
        GameTooltip:AddDoubleLine(owner.name,
            owner.count .. "  |cff8a8a8a" .. placesText(storage.character(owner.name), itemID) .. "|r",
            r, g, b, 1, 1, 1)
    end
end

local function makeIcon(parent, inGrid)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(ICON, ICON)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.slot = storage.backing(button)
    button.slot:SetColorTexture(SLOT_BG[1], SLOT_BG[2], SLOT_BG[3], 1)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", INSET, -INSET)
    button.icon:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    storage.soften(button.icon)
    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetPoint("TOPLEFT", INSET - 1, -INSET + 1)
    button.border:SetPoint("BOTTOMRIGHT", -INSET + 1, INSET - 1)
    storage.soften(button.border)
    button.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    button.craft = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.craft:SetPoint("BOTTOM", 0, 2)
    button.craft:SetText("Craft")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        if inGrid then
            addOwners(self.itemID)
            local crafter = S.recipes.crafterFor(self.itemID)
            if crafter then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Crafted by " .. crafter, 0.4, 0.8, 1)
            end
            GameTooltip:AddLine(" ")
            if self.amount == 0 then GameTooltip:AddLine("Click: craft", 0.5, 0.5, 0.5) end
            GameTooltip:AddLine("Right-click: ask for some, craft, stow or categorize", 0.5, 0.5, 0.5)
            GameTooltip:AddLine("Drag onto a category of yours to put it there", 0.5, 0.5, 0.5)
        else
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: take back", 0.5, 0.5, 0.5)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    if inGrid then
        button:SetScript("OnClick", onItemClick)
        -- Picks up the item itself, as if from a link, for Your requests or a
        -- heading. Nothing in your bags is touched.
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnDragStart", function(self) C_Item.PickupItem(self.itemID) end)
    else
        button:SetScript("OnClick", takeBack)
    end
    return button
end

-- 1 shows nothing, 1000 and up as 1k, 1.2k, 15k
local function shortCount(count)
    if count == 1 then return "" end
    if count < 1000 then return count end
    local short = ("%.1fk"):format(count / 1000):gsub("%.0k", "k")
    return short
end

local function showIcon(button, item, craftable)
    button.itemID = item.itemID
    button.icon:SetTexture(C_Item.GetItemIconByID(item.itemID))
    button.icon:SetDesaturated(item.count == 0)
    local color = ITEM_QUALITY_COLORS[item.quality]
    button.border:SetShown(item.quality >= 2 and color ~= nil)
    if color then button.border:SetVertexColor(color.r, color.g, color.b) end
    button.amount = item.count
    button.craftable = craftable ~= nil and craftable[item.itemID] == true
    button.count:SetText(item.count > 0 and shortCount(item.count) or "")
    button.craft:SetShown(item.count == 0)
    button:Show()
end

-- By name, then ID, so the order never shuffles between draws
local function byName(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
end

local function entry(itemID, count)
    return { itemID = itemID, count = count, name = C_Item.GetItemNameByID(itemID) or "",
        quality = C_Item.GetItemQualityByID(itemID) or 1 }
end

-- The Sort by and Direction buttons' order; ties by name
local function viewOrder()
    local view = SnugUXStorageDB.mainView
    return function(a, b)
        local x, y = a[view.sortBy], b[view.sortBy]
        if x == y then return byName(a, b) end
        if view.descending then return x > y end
        return x < y
    end
end

-- Your requests, by name, in rows
local function fillRequests(wants)
    local items = {}
    for itemID, count in pairs(wants) do table.insert(items, entry(itemID, count)) end
    table.sort(items, byName)
    for i, item in ipairs(items) do
        requestButtons[i] = requestButtons[i] or makeIcon(requestItems, false)
        local row, column = math.floor((i - 1) / COLUMNS), (i - 1) % COLUMNS
        requestButtons[i]:SetPoint("TOPLEFT", column * (ICON + GAP), -row * (ICON + GAP))
        showIcon(requestButtons[i], item)
    end
    for i = #items + 1, #requestButtons do requestButtons[i]:Hide() end
    requestItems:SetHeight(math.max(1, math.ceil(#items / COLUMNS) * (ICON + GAP)))
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The headings
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function isFolded(key)
    return SnugUXStorageDB.mainFolded[key] == true
end

local function toggleFold(key)
    SnugUXStorageDB.mainFolded[key] = not isFolded(key) or nil
    storage.changed()
end

-- With an item on the cursor, it goes in; else yours opens its card and the
-- game's folds
local function headingClicked(heading)
    local what, itemID = GetCursorInfo()
    if what == "item" then
        if not categories.isCustom(heading.key) then return end
        ClearCursor()
        categories.put(itemID, heading.key)
        return
    end
    if categories.isCustom(heading.key) then
        openEditor(heading)
    else
        toggleFold(heading.key)
    end
end

local function makeHeading()
    local heading = CreateFrame("Button", nil, grid)
    heading:SetSize(COLUMNS * (ICON + GAP), HEADING)
    local hover = heading:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetAtlas("auctionhouse-ui-row-highlight")
    hover:SetBlendMode("ADD")
    heading.fold = CreateFrame("Button", nil, heading)
    heading.fold:SetSize(FOLD, FOLD)
    heading.fold:SetPoint("LEFT", 2, 0)
    heading.fold:SetScript("OnClick", function(self) toggleFold(self:GetParent().key) end)
    heading.text = heading:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading.text:SetPoint("LEFT", heading.fold, "RIGHT", 6, 0)
    heading.count = heading:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    heading.count:SetPoint("LEFT", heading.text, "RIGHT", 8, 0)
    local band = storage.backing(heading)
    band:SetColorTexture(1, 1, 1, 0.05)
    heading:SetScript("OnClick", headingClicked)
    heading:SetScript("OnReceiveDrag", headingClicked)
    heading:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(categories.name(self.key))
        if categories.isCustom(self.key) then
            GameTooltip:AddLine("Click: change it", 0.5, 0.5, 0.5)
            GameTooltip:AddLine("Drop an item here to put it in", 0.5, 0.5, 0.5)
        else
            GameTooltip:AddLine("The game's own. Click: fold", 0.5, 0.5, 0.5)
        end
        GameTooltip:Show()
    end)
    heading:SetScript("OnLeave", GameTooltip_Hide)
    return heading
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  What's listed
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The name, or the kind of item: "Cloth" is Runecloth's kind, "Trade Goods" its class
local function matches(itemID, typed)
    local name = C_Item.GetItemNameByID(itemID) or ""
    if name:lower():find(typed, 1, true) then return true end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    local kind = classID and C_Item.GetItemSubClassInfo(classID, subclassID) or ""
    local class = classID and C_Item.GetItemClassInfo(classID) or ""
    return kind:lower():find(typed, 1, true) or class:lower():find(typed, 1, true)
end

local function searched(counts)
    local typed = search:GetText():lower()
    local found = {}
    for itemID, count in pairs(counts) do
        if typed == "" or matches(itemID, typed) then found[itemID] = count end
    end
    return found
end

-- What the View button says: the network's items, what can be crafted (with
-- none on hand as 0), or both
local function viewed(craftable)
    local show = SnugUXStorageDB.mainView.show
    local stored = storage.networkItems()
    if show == "stored" then return stored end
    local counts = show == "both" and stored or {}
    for itemID in pairs(craftable) do counts[itemID] = stored[itemID] or 0 end
    return counts
end

-- { { key, items = { entry, ... } }, ... } in category order. Yours show
-- empty too, unless you're searching. Categories off: one group, no key.
local function groups(counts)
    local grouped = SnugUXStorageDB.mainView.grouped
    local byKey = {}
    for itemID, count in pairs(counts) do
        local key = grouped and categories.of(itemID) or "all"
        byKey[key] = byKey[key] or {}
        table.insert(byKey[key], entry(itemID, count))
    end
    if grouped and search:GetText() == "" then
        for _, key in ipairs(categories.list()) do
            if categories.isCustom(key) then byKey[key] = byKey[key] or {} end
        end
    end
    local list = {}
    local order = viewOrder()
    for key, items in pairs(byKey) do
        table.sort(items, order)
        table.insert(list, { key = grouped and key or nil, items = items })
    end
    if not grouped then return list end
    table.sort(list, function(a, b) return categories.rank(a.key) < categories.rank(b.key) end)
    return list
end

-- A dark square where no item is
local function placeEmpty(index, x, y)
    if emptySlots[index] == nil then
        emptySlots[index] = grid:CreateTexture(nil, "BACKGROUND")
        storage.soften(emptySlots[index])
    end
    local slot = emptySlots[index]
    slot:SetSize(ICON, ICON)
    slot:SetPoint("TOPLEFT", x, -y)
    slot:SetColorTexture(SLOT_BG[1], SLOT_BG[2], SLOT_BG[3], 1)
    slot:Show()
end

-- A category's heading at y, folded or not
local function placeHeading(index, key, count, y)
    headings[index] = headings[index] or makeHeading()
    local heading = headings[index]
    heading.key = key
    heading.y = y
    heading:SetPoint("TOPLEFT", 0, -y)
    heading.fold:SetNormalTexture(isFolded(key) and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    heading.text:SetText(categories.name(key))
    heading.count:SetText(count > 0 and count or "empty: drag items here")
    heading:Show()
end

-- Returns how many items it shows
local function fillGrid(counts, craftable)
    local y, headingsUsed, iconsUsed, emptyUsed, itemCount = 0, 0, 0, 0, 0
    local visibleRows = math.floor(gridScroll:GetHeight() / (ICON + GAP))
    for _, group in ipairs(groups(counts)) do
        if group.key then
            headingsUsed = headingsUsed + 1
            placeHeading(headingsUsed, group.key, #group.items, y)
            y = y + HEADING + GAP
        end
        if group.key == nil or not isFolded(group.key) then
            -- Whole rows of slots; one grid fills the box
            local rows = math.ceil(#group.items / COLUMNS)
            if group.key == nil then rows = math.max(rows, visibleRows) end
            for i = 1, rows * COLUMNS do
                local row, column = math.floor((i - 1) / COLUMNS), (i - 1) % COLUMNS
                local x, top = column * (ICON + GAP), y + row * (ICON + GAP)
                local item = group.items[i]
                if item then
                    iconsUsed = iconsUsed + 1
                    gridButtons[iconsUsed] = gridButtons[iconsUsed] or makeIcon(grid, true)
                    gridButtons[iconsUsed]:SetPoint("TOPLEFT", x, -top)
                    showIcon(gridButtons[iconsUsed], item, craftable)
                else
                    emptyUsed = emptyUsed + 1
                    placeEmpty(emptyUsed, x, top)
                end
            end
            y = y + rows * (ICON + GAP)
        end
        if group.key then y = y + GROUP_GAP end
        itemCount = itemCount + #group.items
    end
    for i = headingsUsed + 1, #headings do headings[i]:Hide() end
    for i = iconsUsed + 1, #gridButtons do gridButtons[i]:Hide() end
    for i = emptyUsed + 1, #emptySlots do emptySlots[i]:Hide() end
    grid:SetHeight(math.max(1, y))
    return itemCount
end

local function draw()
    local craftable = S.recipes.craftable()
    local shown = searched(viewed(craftable))
    local wants = storage.wants()
    local grouped = SnugUXStorageDB.mainView.grouped
    new:SetShown(grouped)
    search:SetPoint("TOPRIGHT", grouped and -NEW - 8 or 0, 0)
    local itemCount = fillGrid(shown, craftable)
    fillRequests(wants)
    grid.empty:SetText(search:GetText() ~= "" and "Nothing found" or "Nothing on the network yet")
    grid.empty:SetShown(itemCount == 0 and not grouped)
    requestItems.empty:SetShown(next(wants) == nil)
    postage:SetText("Postage paid: " .. GetMoneyString(storage.postage()))
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The page
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

page = storage.page("Main", draw)

-- A sunken box with icons that scroll in it. Returns the frame the icons go
-- on, and its scroll frame.
local function makeBox(emptyText)
    local box = storage.inset(page)
    local scroll = storage.scrollFrame(box)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR - 2, 6)
    local items = CreateFrame("Frame", nil, scroll)
    items:SetSize(COLUMNS * (ICON + GAP), 1)
    scroll:SetScrollChild(items)
    items.box = box
    items.empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    items.empty:SetPoint("CENTER")
    items.empty:SetText(emptyText)
    return items, scroll
end

search = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
search:SetHeight(20)
search:SetPoint("TOPLEFT", 6, 0)
search:HookScript("OnTextChanged", function() storage.changed() end)
search:SetScript("OnEnterPressed", EditBox_ClearFocus)

requestItems = makeBox("Nothing asked for: drop items here")
requestBox = requestItems.box
requestBox:SetPoint("BOTTOMLEFT", 0, REQUEST_TITLE)
requestBox:SetPoint("BOTTOMRIGHT", 0, REQUEST_TITLE)
requestBox:SetHeight(REQUESTS)

local requestTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
requestTitle:SetPoint("BOTTOMLEFT", requestBox, "TOPLEFT", 4, 3)
requestTitle:SetText("Your requests")

postage = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
postage:SetPoint("BOTTOMRIGHT", -4, 3)

grid, gridScroll = makeBox("Nothing found")
-- The empty slots fill the box, so they follow its size
gridScroll:HookScript("OnSizeChanged", draw)
grid.box:SetPoint("TOPLEFT", 0, -SEARCH)
grid.box:SetPoint("BOTTOMRIGHT", requestBox, "TOPRIGHT", 0, REQUEST_TITLE)

-- Over the request strip while an item's on the cursor, lit, so it takes the
-- drop anywhere on it: a stack of it, asked for
local catcher = CreateFrame("Button", nil, requestBox)
catcher:SetAllPoints()
catcher:SetFrameLevel(requestBox:GetFrameLevel() + 20)
local glow = catcher:CreateTexture(nil, "BACKGROUND")
glow:SetAllPoints()
glow:SetColorTexture(1, 0.82, 0, 0.08)
local glowHover = catcher:CreateTexture(nil, "HIGHLIGHT")
glowHover:SetAllPoints()
glowHover:SetColorTexture(1, 0.82, 0, 0.18)
catcher:Hide()
local function dropAsk()
    local what, itemID = GetCursorInfo()
    if what ~= "item" then return end
    ClearCursor()
    askFor(itemID, stackOf(itemID))
end
catcher:SetScript("OnReceiveDrag", dropAsk)
catcher:SetScript("OnClick", dropAsk)
S.register.event("CURSOR_CHANGED", function()
    catcher:SetShown(GetCursorInfo() == "item")
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  A category of yours: the card under its heading
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local editor = CreateFrame("Frame", nil, page, "TooltipBackdropTemplate")
editor:SetSize(EDITOR_WIDTH, EDITOR_HEIGHT)
editor:SetFrameLevel(page:GetFrameLevel() + 50)
editor:EnableMouse(true)
editor:Hide()

local editing -- the category key the card is for
local armed   -- Delete was clicked once

-- Saves with commit(text) on Enter or clicking away; Escape puts it back and
-- closes the card
local function editorBox(commit)
    local box = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    box:SetSize(EDITOR_WIDTH - LABEL - 24, 20)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", EditBox_ClearFocus)
    box:SetScript("OnEscapePressed", function(self)
        self.cancelled = true
        editor:Hide()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if self.cancelled then
            self.cancelled = nil
            return
        end
        -- Deleted while you typed: nothing to save to
        if editing == nil or categories.name(editing) == nil then return end
        commit(strtrim(self:GetText()))
    end)
    return box
end

local nameLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
nameLabel:SetPoint("TOPLEFT", 12, -16)
nameLabel:SetText("Name")
local nameBox = editorBox(function(text)
    if text ~= "" then categories.rename(editing, text) end
end)
nameBox:SetPoint("TOPLEFT", 12 + LABEL, -10)

local keywordsLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
keywordsLabel:SetPoint("TOPLEFT", 12, -40)
keywordsLabel:SetText("Also catch items named")
local keywordsBox = editorBox(function(text)
    categories.setKeyword(editing, text)
end)
keywordsBox:SetPoint("TOPLEFT", 12 + LABEL, -34)

local hint = editor:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hint:SetPoint("BOTTOMLEFT", 12, 12)
hint:SetText("Several: a;b")

local deleteButton = CreateFrame("Button", nil, editor)
deleteButton:SetSize(160, 16)
deleteButton:SetPoint("BOTTOMRIGHT", -12, 10)
deleteButton:SetNormalFontObject("GameFontNormalSmall")
deleteButton:SetHighlightFontObject("GameFontHighlightSmall")
deleteButton:SetText("Delete category")
deleteButton:GetFontString():SetPoint("RIGHT")
deleteButton:SetScript("OnClick", function(self)
    if not armed then
        armed = true
        self:SetText("|cffff5555Click again to delete|r")
        return
    end
    local key = editing
    editing = nil
    editor:Hide()
    categories.delete(key)
end)

-- Typing ends with the card: what's typed saves, unless it was Escape
editor:SetScript("OnHide", function()
    nameBox:ClearFocus()
    keywordsBox:ClearFocus()
end)

openEditor = function(heading)
    editing, armed = heading.key, false
    editor:ClearAllPoints()
    editor:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", FOLD + 8, -2)
    nameBox:SetText(categories.name(editing))
    keywordsBox:SetText(categories.keyword(editing) or "")
    deleteButton:SetText("Delete category")
    editor:Show()
end

-- Clicking anywhere else closes it
S.register.event("GLOBAL_MOUSE_DOWN", function()
    if editor:IsShown() and not editor:IsMouseOver() then editor:Hide() end
end)

-- Made, shown, scrolled to and open, with its name ready to type over
new = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
new:SetSize(NEW, 20)
new:SetPoint("TOPRIGHT", 0, 0)
new:SetText("+ New category")
new:SetScript("OnClick", function()
    search:SetText("")
    local key = categories.create("New category")
    for _, heading in ipairs(headings) do
        if heading:IsShown() and heading.key == key then
            gridScroll:SetVerticalScroll(math.min(heading.y, gridScroll:GetVerticalScrollRange()))
            openEditor(heading)
            nameBox:SetFocus()
            nameBox:HighlightText()
        end
    end
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  View and sort, down the left edge
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Each: its setting, its title, and its modes in order
local MODE_BUTTONS = {
    { setting = "show", title = "View", modes = {
        { value = "both", text = "Stored and craftable", icon = "Interface\\Icons\\INV_Misc_Bag_08" },
        { value = "stored", text = "Only stored", icon = "Interface\\Icons\\INV_Box_02" },
        { value = "craftable", text = "Only craftable", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    } },
    { setting = "sortBy", title = "Sort by", modes = {
        { value = "name", text = "Name", icon = "Interface\\Icons\\INV_Misc_Note_01" },
        { value = "count", text = "Amount", icon = "Interface\\Icons\\INV_Misc_Coin_02" },
        { value = "quality", text = "Quality", icon = "Interface\\Icons\\INV_Misc_Gem_01" },
    } },
    { setting = "descending", title = "Direction", modes = {
        { value = false, text = "Up: A to Z, fewest first", icon = "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up" },
        { value = true, text = "Down: Z to A, most first", icon = "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up" },
    } },
    { setting = "grouped", title = "Categories", modes = {
        { value = false, text = "Off: one grid", icon = "Interface\\Icons\\INV_Misc_Bag_10" },
        { value = true, text = "On: a heading per category", icon = "Interface\\Icons\\INV_Misc_Book_09" },
    } },
}

local function modeIndex(spec)
    for index, mode in ipairs(spec.modes) do
        if mode.value == SnugUXStorageDB.mainView[spec.setting] then return index end
    end
    return 1
end

local function showMode(button)
    local mode = button.spec.modes[modeIndex(button.spec)]
    button.icon:SetTexture(mode.icon)
end

local function modeTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(button.spec.title)
    for index, mode in ipairs(button.spec.modes) do
        if index == modeIndex(button.spec) then
            GameTooltip:AddLine("> " .. mode.text, 1, 1, 1)
        else
            GameTooltip:AddLine("   " .. mode.text, 0.5, 0.5, 0.5)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: next    Right-click: back", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local modeButtons = {}
for i, spec in ipairs(MODE_BUTTONS) do
    local button = CreateFrame("Button", nil, page)
    button:SetSize(SIDE, SIDE)
    button:SetPoint("TOPRIGHT", storage.vaultWindow, "TOPLEFT", -4, -SIDE_TOP - (i - 1) * (SIDE + SIDE_GAP))
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.spec = spec
    local back = storage.backing(button)
    back:SetColorTexture(SLOT_BG[1], SLOT_BG[2], SLOT_BG[3], 0.9)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", INSET, -INSET)
    button.icon:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    storage.soften(button.icon)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", function(self, mouseButton)
        local count = #self.spec.modes
        local step = mouseButton == "RightButton" and -1 or 1
        local index = (modeIndex(self.spec) - 1 + step) % count + 1
        SnugUXStorageDB.mainView[self.spec.setting] = self.spec.modes[index].value
        showMode(self)
        modeTooltip(self)
        storage.changed()
    end)
    button:SetScript("OnEnter", modeTooltip)
    button:SetScript("OnLeave", GameTooltip_Hide)
    modeButtons[i] = button
end

S.register.playerLogin(function()
    SnugUXStorageDB.mainFolded = SnugUXStorageDB.mainFolded or {}
    SnugUXStorageDB.mainView = SnugUXStorageDB.mainView or { show = "both", sortBy = "name", descending = false, grouped = false }
    for _, button in ipairs(modeButtons) do showMode(button) end
end)
