--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags: the vendor check
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("bags")

-- A tool on the Utilities page (utilities.lua): the items in your bags that
-- aren't worth the trip to the Auction House, by Auctionator's last scan.
-- The button puts them all on Sort's To vendor list (bagsort.lua). Nothing is
-- sold until you press Sell at a merchant. Right-click a row to leave that
-- item out, until the tool next opens.
--
-- The rule, on everything of the item you carry (all in silver):
--   auction if  0.95 x AH - vendor  >  min(vendor, 10 x sqrt(vendor))
-- 0.95 is the Auction House's cut. The right side is how much you'll give up
-- to skip the hassle: on cheap things up to their whole vendor price, so the
-- AH has to pay about double; on dear things less and less, 3% at 1000g.
-- Soulbound can't be auctioned, so it's always vendor.
-- Left alone: no vendor price, no Auctionator price, already on a list or
-- grey (those go on To vendor as they come in, or you took them off), set
-- gear, and items locked in a bag spot.

local HEADER = 24       -- the line above the list, like Sort's
local WIDTH = 284
local AH_CUT = 0.95     -- what you keep of a sale
local HASSLE = 10       -- times the square root of the vendor price, in silver

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The rule
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Prices in copper, for everything of the item you carry
local function worthAuctioning(vendor, auction)
    local vendorSilver, auctionSilver = vendor / 100, auction / 100
    local extra = AH_CUT * auctionSilver - vendorSilver
    local willingToLose = math.min(vendorSilver, HASSLE * math.sqrt(vendorSilver))
    return extra > willingToLose
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  What's in the bags
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- [itemID] = true: right-clicked out. Cleared when it opens.
local skipped = {}

-- Locked in a bag spot: you've said where it lives
local function isLockedInBags(itemID)
    for _, locked in pairs(SnugUXCharDB.bagLocks) do
        if locked == itemID then return true end
    end
    return false
end

-- The first stack of each item worth checking, with how many you carry
local function carried()
    local items, seen = {}, {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not seen[info.itemID] and not info.hasNoValue
                and info.quality ~= Enum.ItemQuality.Poor
                and S.bags.sortKind(bag, slot) == nil and not S.bags.isInSet(bag, slot)
                and not isLockedInBags(info.itemID) and not skipped[info.itemID] then
                seen[info.itemID] = true
                items[#items + 1] = {
                    bag = bag, slot = slot, itemID = info.itemID, icon = info.iconFileID,
                    link = info.hyperlink, isBound = info.isBound,
                    count = C_Item.GetItemCount(info.itemID),
                }
            end
        end
    end
    return items
end

-- The ones that fail the rule, cheapest first, each with its prices
local function vendorList()
    local list = {}
    for _, item in ipairs(carried()) do
        local sellPrice = select(11, C_Item.GetItemInfo(item.itemID)) or 0
        local auctionPrice = Auctionator.API.v1.GetAuctionPriceByItemLink(addonName, item.link)
        item.vendor = sellPrice * item.count
        if item.vendor > 0 and item.isBound then
            list[#list + 1] = item
        elseif item.vendor > 0 and auctionPrice ~= nil then
            item.auction = auctionPrice * item.count
            if not worthAuctioning(item.vendor, item.auction) then list[#list + 1] = item end
        end
    end
    table.sort(list, function(a, b) return a.vendor < b.vendor end)
    return list
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The tool
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local utility = S.bags.newUtility("Vendor check", "Interface\\Icons\\INV_Misc_Coin_02",
    "What isn't worth auctioning.", WIDTH, 0)

local hint = utility:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hint:SetPoint("TOPLEFT", 4, -6)
hint:SetText("Right-click leaves one out.")

local listBox = S.bags.makeListBox(utility, WIDTH)
listBox:SetPoint("TOPLEFT", 0, -HEADER)
listBox:SetPoint("BOTTOMRIGHT")

local refresh -- below; the rows and the button need it
local shown = {} -- what the list shows, for the button

local tagButton = CreateFrame("Button", nil, utility, "UIPanelButtonTemplate")
tagButton:SetSize(100, 20)
tagButton:SetPoint("TOPRIGHT", 0, -2)
tagButton:SetText("All to vendor")
tagButton:SetScript("OnClick", function()
    for _, item in ipairs(shown) do S.bags.putOnList(item.itemID, "vendor") end
    refresh()
    S.bags.keepSideOut()
end)

local function showItemTooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(row.item.bag, row.item.slot)
    GameTooltip:Show()
end

local function makeVendorRow(number)
    local row = S.bags.makeListRow(listBox, number)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnEnter", showItemTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
        skipped[self.item.itemID] = true
        refresh()
        S.bags.keepSideOut()
    end)
    return row
end

-- Short money: the biggest coin only, to fit the row
local function coins(copper)
    if copper >= 10000 then return math.floor(copper / 10000) .. "g" end
    if copper >= 100 then return math.floor(copper / 100) .. "s" end
    return copper .. "c"
end

-- "5s vs 14s": vendor, then the Auction House
local function pricesText(item)
    if item.auction == nil then return coins(item.vendor) .. " soulbound" end
    return coins(item.vendor) .. " vs " .. coins(item.auction)
end

refresh = function()
    if Auctionator == nil then
        shown = {}
        listBox.empty:SetText("Needs Auctionator")
    else
        shown = vendorList()
        listBox.empty:SetText("Nothing to vendor")
    end
    tagButton:SetEnabled(#shown > 0)
    S.bags.fillList(listBox, shown, makeVendorRow, pricesText)
end

utility:SetScript("OnShow", function()
    wipe(skipped)
    refresh()
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.event("BAG_UPDATE_DELAYED", function()
    if utility:IsVisible() then refresh() end
end)
