--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: lists
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- To-gather and to-do lists: named lists of items and how many you want.
-- Made in the Vault's Lists tab (vaultlists.lua). A craft's missing reagents
-- go on "To gather" when you press Start (vaultcraft.lua).
--
-- Have counts what the network holds (storagememory.lua), and what you carry
-- if you aren't on it.
--
-- A tracked list shows in the tracker dock, top left (trackerdock.lua): no
-- background, just the icon, the name, have / want and a thin line. One group
-- per tracked list, then Complete for the finished ones. Click a group's
-- header to open or fold it; lists start open, Complete folded, and it's
-- remembered. In a group, closest to done on top.
--
-- At the auction house the corner list goes away, and the same list hangs off
-- the auction house's right side. Click an item there to open its buy page
-- with what you're short already filled in. Close the auction house and the
-- corner list comes back; if you bought anything, the step line at the top
-- says to check the mail (storagesteps.lua).
--
-- Tradeoffs: an item can be on two lists; each counts the same "have". The
-- buy page takes a quantity only for things that stack (commodities); for
-- gear it opens the item's page.
--
-- SnugUXStorageDB.lists = { names[id], order = { id, ... },
--   items[id] = { [itemID] = count }, tracked[id] = true, nextID }
-- SnugUXStorageDB.listGroupsOpen[group key] = true or false, once clicked
-- SnugUXStorageDB.chars[name].auctionMail = true: bought something, mail unchecked

local WIDTH = 220
local ROW = 26
local ICON = 16
local GROUP = 18             -- a group's header
local LINE = WIDTH - ICON - 6 -- the progress line, under the name
local AUCTION_WIDTH = 240
local AUCTION_PAD = 8
local GATHER = "To gather"   -- the list a craft's missing reagents go on

local storage = S.storage

local lists = {}
S.lists = lists

local function db()
    return SnugUXStorageDB.lists
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The lists
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- { id, ... } as listed
function lists.all()
    return db().order
end

function lists.name(id)
    return db().names[id]
end

-- [itemID] = how many
function lists.items(id)
    return db().items[id]
end

function lists.isTracked(id)
    return db().tracked[id] == true
end

function lists.setTracked(id, on)
    db().tracked[id] = on or nil
    storage.changed()
end

-- A new one at the end, tracked. Returns its id.
function lists.create(name)
    local id = db().nextID
    db().nextID = id + 1
    db().names[id] = name
    db().items[id] = {}
    db().tracked[id] = true
    table.insert(db().order, id)
    storage.changed()
    return id
end

function lists.rename(id, name)
    db().names[id] = name
    storage.changed()
end

function lists.delete(id)
    db().names[id], db().items[id], db().tracked[id] = nil, nil, nil
    for index, listed in ipairs(db().order) do
        if listed == id then table.remove(db().order, index) end
    end
    storage.changed()
end

-- 0 takes it off
function lists.setCount(id, itemID, count)
    db().items[id][itemID] = count > 0 and count or nil
    storage.changed()
end

-- More of it, on top of what's there
function lists.add(id, itemID, count)
    lists.setCount(id, itemID, (db().items[id][itemID] or 0) + count)
end

-- The whole list at once: [itemID] = count
function lists.replace(id, items)
    db().items[id] = items
    storage.changed()
end

-- "To gather", made the first time it's needed
function lists.gather()
    for _, id in ipairs(db().order) do
        if db().names[id] == GATHER then return id end
    end
    return lists.create(GATHER)
end

-- What the network holds, and what you carry if you aren't on it:
-- [itemID] = count
function lists.haveAll()
    local have = storage.networkItems()
    if not S.network.isLinked(storage.me) then
        for itemID, count in pairs(storage.held(storage.me)) do have[itemID] = (have[itemID] or 0) + count end
    end
    return have
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Finding an item by what's typed
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- ForeverDB knows every item, even ones the game hasn't loaded. It loads on
-- first use.
local function inForeverDB(lower)
    C_AddOns.LoadAddOn("ForeverDB")
    if ForeverDB == nil or ForeverDB.item == nil then return nil end
    for itemID, entry in pairs(ForeverDB.item) do
        if type(entry[1]) == "string" and entry[1]:lower() == lower then return itemID end
    end
end

-- An item's ID from its ID, or its name in any case: the game first, then
-- anything you hold or have listed, then ForeverDB. Nil when nothing knows it.
function lists.findItem(text)
    text = strtrim(text)
    if text == "" then return nil end
    if tonumber(text) then return tonumber(text) end
    local itemID = C_Item.GetItemInfoInstant(text)
    if itemID then return itemID end
    local lower = text:lower()
    local known = lists.haveAll()
    for _, id in ipairs(db().order) do
        for listed in pairs(db().items[id]) do known[listed] = known[listed] or 0 end
    end
    for itemID_ in pairs(known) do
        if (C_Item.GetItemNameByID(itemID_) or ""):lower() == lower then return itemID_ end
    end
    return inForeverDB(lower)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing a list view: the corner, or the auction house's side
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function isOpen(key)
    local open = SnugUXStorageDB.listGroupsOpen[key]
    if open == nil then return key ~= "complete" end
    return open
end

-- { { key, name, entries = { { itemID, have, want } } } }: one group per
-- tracked list with what's short, closest to done first, then Complete
local function groups(have)
    local result, complete = {}, { key = "complete", name = "Complete", entries = {} }
    for _, id in ipairs(db().order) do
        if db().tracked[id] then
            local group = { key = "list:" .. id, name = db().names[id], entries = {} }
            for itemID, want in pairs(db().items[id]) do
                local entry = { itemID = itemID, have = have[itemID] or 0, want = want }
                if entry.have >= want then
                    table.insert(complete.entries, entry)
                else
                    table.insert(group.entries, entry)
                end
            end
            table.sort(group.entries, function(a, b) return a.have / a.want > b.have / b.want end)
            if #group.entries > 0 then table.insert(result, group) end
        end
    end
    if #complete.entries > 0 then table.insert(result, complete) end
    return result
end

local function makeHeader(view)
    local header = CreateFrame("Button", nil, view.frame)
    header:SetSize(WIDTH, GROUP)
    header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header.text:SetPoint("LEFT")
    header:SetScript("OnClick", function(self)
        SnugUXStorageDB.listGroupsOpen[self.key] = not isOpen(self.key)
        storage.changed()
    end)
    return header
end

local function makeRow(view)
    local row = CreateFrame("Button", nil, view.frame)
    row:SetSize(WIDTH, ROW)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("TOPLEFT", 0, -2)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("TOPRIGHT", 0, -4)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -2)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.track = row:CreateTexture(nil, "ARTWORK")
    row.track:SetColorTexture(1, 1, 1, 0.15)
    row.track:SetPoint("TOPLEFT", ICON + 6, -20)
    row.track:SetSize(LINE, 2)
    row.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.fill:SetPoint("TOPLEFT", row.track)
    row.fill:SetHeight(2)
    storage.soften(row.track)
    storage.soften(row.fill)
    if view.onClick then
        row:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        row:SetScript("OnClick", view.onClick)
    end
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        if view.onClick then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: open its buy page for the " .. self.short .. " you're short", 0.5, 0.5, 0.5)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- Lays the groups out top down from y, and returns where it ended
local function drawView(view, y)
    local have = lists.haveAll()
    local headersUsed, rowsUsed = 0, 0
    for _, group in ipairs(groups(have)) do
        headersUsed = headersUsed + 1
        view.headers[headersUsed] = view.headers[headersUsed] or makeHeader(view)
        local header = view.headers[headersUsed]
        local open = isOpen(group.key)
        header.key = group.key
        header:SetPoint("TOPLEFT", view.left, -y)
        header.text:SetText((open and "- " or "+ ") .. group.name .. "  |cff8a8a8a" .. #group.entries .. "|r")
        header:Show()
        y = y + GROUP
        if open then
            for _, entry in ipairs(group.entries) do
                rowsUsed = rowsUsed + 1
                view.rows[rowsUsed] = view.rows[rowsUsed] or makeRow(view)
                local row = view.rows[rowsUsed]
                row.itemID = entry.itemID
                row.short = math.max(entry.want - entry.have, 0)
                row:SetPoint("TOPLEFT", view.left, -y)
                row.icon:SetTexture(C_Item.GetItemIconByID(entry.itemID))
                row.name:SetText(C_Item.GetItemNameByID(entry.itemID) or ("item " .. entry.itemID))
                row.count:SetText(entry.have .. " / " .. entry.want)
                local part = math.min(entry.have / entry.want, 1)
                row.fill:SetWidth(math.max(1, LINE * part))
                if part == 1 then
                    row.fill:SetColorTexture(0.5, 1, 0.5, 1)
                else
                    row.fill:SetColorTexture(1, 0.82, 0, 1)
                end
                row:Show()
                y = y + ROW
            end
        end
    end
    for i = headersUsed + 1, #view.headers do view.headers[i]:Hide() end
    for i = rowsUsed + 1, #view.rows do view.rows[i]:Hide() end
    return y, headersUsed
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The corner
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local corner = CreateFrame("Frame", nil, UIParent)
corner:SetSize(WIDTH, 1)
corner:Hide()
local cornerTitle = corner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
cornerTitle:SetPoint("TOPLEFT")
cornerTitle:SetText("Lists")
local cornerView = { frame = corner, left = 0, headers = {}, rows = {} }

local atAuctions = false

local function drawCorner()
    local height, groupCount = drawView(cornerView, GROUP + 2)
    corner:SetHeight(height)
    corner:SetShown(groupCount > 0 and not atAuctions)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The auction house's side
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local auctionPanel, auctionView
local pendingBuy -- { itemID, count }: the quantity to put in once results load

-- Both halves of the buy page follow this event; setting the box alone gets
-- reset to 1 when the results load (found by CraftShuffle)
local function applyQuantity()
    if pendingBuy == nil then return end
    AuctionHouseFrame:TriggerEvent(AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged, pendingBuy.count)
end

local function buy(row)
    pendingBuy = { itemID = row.itemID, count = math.max(row.short, 1) }
    AuctionHouseFrame:SelectBrowseResult({ itemKey = C_AuctionHouse.MakeItemKey(row.itemID) })
    applyQuantity()
end

local function makeAuctionPanel()
    auctionPanel = CreateFrame("Frame", nil, AuctionHouseFrame, "InsetFrameTemplate")
    auctionPanel:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 2, -24)
    auctionPanel:SetPoint("BOTTOMLEFT", AuctionHouseFrame, "BOTTOMRIGHT", 2, 0)
    auctionPanel:SetWidth(AUCTION_WIDTH)
    local title = auctionPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", AUCTION_PAD, -AUCTION_PAD)
    title:SetText("Lists")
    auctionView = { frame = auctionPanel, left = AUCTION_PAD, headers = {}, rows = {}, onClick = buy }
end

local function drawAuctionPanel()
    if auctionPanel == nil then return end
    local _, groupCount = drawView(auctionView, AUCTION_PAD + GROUP + 2)
    auctionPanel:SetShown(groupCount > 0)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function draw()
    drawCorner()
    drawAuctionPanel()
end

S.register.playerLogin(function()
    SnugUXStorageDB.lists = SnugUXStorageDB.lists or { names = {}, order = {}, items = {}, tracked = {}, nextID = 1 }
    SnugUXStorageDB.listGroupsOpen = SnugUXStorageDB.listGroupsOpen or {}
    if not S.dock.add(corner, 20) then corner:SetPoint("TOPLEFT", 12, -12) end
    storage.onChange(draw)
    EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", makeAuctionPanel)
    draw()
end)

S.register.event("AUCTION_HOUSE_SHOW", function()
    atAuctions = true
    draw()
end)
S.register.event("AUCTION_HOUSE_CLOSED", function()
    atAuctions = false
    pendingBuy = nil
    draw()
end)
-- After Blizzard's own handler, which puts the quantity back to 1
-- Only for the item clicked, not one you searched yourself
S.register.event("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
    if pendingBuy and pendingBuy.itemID == itemID then C_Timer.After(0, applyQuantity) end
end)

local function bought()
    pendingBuy = nil
    storage.character(storage.me).auctionMail = true
    storage.changed()
end
S.register.event("COMMODITY_PURCHASE_SUCCEEDED", bought)
S.register.event("AUCTION_HOUSE_PURCHASE_COMPLETED", bought)
S.register.event("MAIL_SHOW", function()
    storage.character(storage.me).auctionMail = nil
    storage.changed()
end)
S.register.event("GET_ITEM_INFO_RECEIVED", function() draw() end)
