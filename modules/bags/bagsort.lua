--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags: Sort's lists
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("bags")

-- Three lists, To vendor, To bank and To vault. Drag an item onto a list and
-- every one of it you carry goes there: the list remembers the item, not the
-- stack, so you can still move it around your bags.
-- The lists are the Sort page of the bag window's side (bags.lua). At a
-- merchant, the bank or a mailbox it comes out with a button for that list:
-- Sell, Deposit, or Send. Send mails the whole To vault list to the vault
-- (storagememory.lua), however many mails that takes, and with it anything
-- that has a route to a bank alt (routes.lua), on the list or not.
-- Sorted items get a small icon in the corner in your bags. Clicking the To
-- vault title opens the Vault.
-- The lists are saved per character: SnugUXCharDB.sort[itemID] = key
--
-- Greys go on To vendor as they come into your bags, as if you'd dragged
-- them there, so right-click takes one off like anything else. "Come in"
-- means you carried none of it before: take a grey off and looting more of
-- it won't put it back, until you've had none of it again.

local ICON = 30
local GAP = 4
local HEADER = 24     -- the hint line above the boxes
local BOX_GAP = 6     -- between boxes
local BOX_TOP = 24    -- the box title above its icons: icons start just under it
local BOX_BOTTOM = 5  -- below the last row, inside the box's border
local BOX_EDGE = 8    -- icons from the box's left edge

local KINDS = {
    { key = "vendor", title = "To vendor + greys", action = "Sell",    color = { 1, 0.82, 0 },     icon = "Interface\\Icons\\INV_Misc_Coin_01" },
    { key = "bank",   title = "To bank",           action = "Deposit", color = { 0.35, 0.65, 1 },  icon = "Interface\\Icons\\INV_Box_01" },
    { key = "mail",   title = "To vault",          action = "Send",    color = { 0.4, 0.9, 0.45 }, icon = "Interface\\Icons\\INV_Letter_15" },
}
local KIND = {}
for _, kind in ipairs(KINDS) do KIND[kind.key] = kind end
S.bags.BANK_COLOR = KIND.bank.color -- for Trash's right-click menu

-- Where the item in this bag slot goes, if anywhere. The one place that decides:
--   1. equipment set gear goes nowhere, whatever list it's on
--   2. the list it's on
function S.bags.sortKind(bag, slot)
    local itemID = C_Container.GetContainerItemID(bag, slot)
    if itemID == nil then return nil end
    if S.bags.isInSet(bag, slot) then return nil end
    return SnugUXCharDB.sort[itemID]
end

local place -- "vendor", "bank" or "mail" while one is open
local acted -- the list you've sold, deposited or mailed from since arriving

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The bags
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function eachSorted(key, fn)
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked and S.bags.sortKind(bag, slot) == key then fn(bag, slot, info) end
        end
    end
end

local function carriesAny(key)
    local any = false
    eachSorted(key, function() any = true end)
    return any
end
S.bags.carriesAny = carriesAny -- the step line top middle (storagesteps.lua)

-- the merchant buys it
local function sell()
    eachSorted("vendor", function(bag, slot, info)
        if not info.hasNoValue then C_Container.UseContainerItem(bag, slot) end
    end)
    acted = "vendor"
end

-- with the bank open, using an item moves it in
local function deposit()
    eachSorted("bank", function(bag, slot) C_Container.UseContainerItem(bag, slot) end)
    acted = "bank"
end

-- Where Send mails this stack, or nil to keep it: on To vault, to where it
-- goes (routes.lua); on no list, only if it has a route of its own or its
-- category's. Never what's bound, in a set, or on To vendor or To bank.
function S.bags.sendsTo(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info == nil or info.isBound then return nil end
    local kind = S.bags.sortKind(bag, slot)
    if kind == "mail" then return S.storage.homeOf(info.itemID) end
    if kind == nil and not S.bags.isInSet(bag, slot) then return S.storage.routedTo(info.itemID) end
    return nil
end

-- Everything sendsTo names, to where it goes, or stops if that's under way.
-- The Send button, and the step line at the top (storagesteps.lua).
function S.bags.sendToVault()
    if S.storage.isWorking() then
        S.storage.stop()
        return
    end
    S.storage.send(function(itemID, count, bag, slot)
        return S.bags.sendsTo(bag, slot)
    end)
end

local function mailLabel()
    if S.storage.isWorking() then return "Stop" end
    return "Send"
end

local ACTIONS = { vendor = sell, bank = deposit, mail = S.bags.sendToVault }

-- Once you've acted on a list, entries you no longer carry drop off it; the
-- rest stay for next time. The items leave over several bag updates, so this
-- runs on each one until you walk away.
local function prune(key)
    for itemID, k in pairs(SnugUXCharDB.sort) do
        if k == key and C_Item.GetItemCount(itemID) == 0 then SnugUXCharDB.sort[itemID] = nil end
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The side of the bag window
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The first page in the side, so the arrow opens to it
local side = S.bags.newPage("Sort", 284)

local function isOut()
    return S.bags.page() == side
end

-- Using the lists keeps them out (bags.lua runs the idle timer)
local restartIdle = S.bags.keepSideOut

-- Slides the lists out of the bags (swapping in for whatever page is out),
-- or puts the side away. Putting them away leaves another page alone.
local function showSide(out)
    if out then
        S.bags.showPage(side)
    elseif isOut() then
        S.bags.showPage(nil)
    end
end

-- Arriving somewhere: out at a mailbox or the bank always, and at a merchant
-- when you carry something for them
local function wantedAt(key)
    if key == "vendor" then return carriesAny(key) end
    return true
end

local hint = side:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hint:SetPoint("TOPLEFT", 4, -6)
local HINT = "Drag items in. Right-click removes."
local NO_PRIMARY = "No primary yet: link a character in Storage."
hint:SetText(HINT)

local refresh -- below; dropping and removing items need it

-- Locked in a bag spot
local function isLockedInBags(itemID)
    for _, locked in pairs(SnugUXCharDB.bagLocks) do
        if locked == itemID then return true end
    end
    return false
end

-- The item joins this list, and leaves any other. Locked items stay off the
-- lists. Trash's quest items use it too.
function S.bags.putOnList(itemID, key)
    if isLockedInBags(itemID) then
        S.core.print("That item is locked in your bags. Unlock it first to put it on a list.")
        return
    end
    SnugUXCharDB.sort[itemID] = key
    S.bags.tuckIntoSorted(itemID)
    refresh()
end

function S.bags.takeOffList(itemID)
    SnugUXCharDB.sort[itemID] = nil
    refresh()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Greys onto To vendor as they come in
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local carriedGreys = {} -- [itemID] = true: the greys in your bags at the last look

local function greysInBags()
    local greys = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.quality == Enum.ItemQuality.Poor and not S.bags.isInSet(bag, slot) then
                greys[info.itemID] = true
            end
        end
    end
    return greys
end

-- Like putOnList, without its warning or resetting the side's idle timer:
-- you didn't do this, looting did. Locked and already listed items are left be.
local function tagNewGreys()
    local greys = greysInBags()
    local tagged = false
    for itemID in pairs(greys) do
        if not carriedGreys[itemID] and SnugUXCharDB.sort[itemID] == nil and not isLockedInBags(itemID) then
            SnugUXCharDB.sort[itemID] = "vendor"
            S.bags.tuckIntoSorted(itemID)
            tagged = true
        end
    end
    carriedGreys = greys
    return tagged
end

-- whatever item is on the cursor
local function drop(key)
    local what, itemID = GetCursorInfo()
    if what ~= "item" then return end
    ClearCursor() -- the item drops back where it was
    S.bags.putOnList(itemID, key)
end

local function makeSlot(box)
    local slot = CreateFrame("Button", nil, box)
    slot:SetSize(ICON, ICON)
    slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetAllPoints()
    slot.count = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    slot.count:SetPoint("BOTTOMRIGHT", -1, 1)
    slot:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    slot:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            SnugUXCharDB.sort[self.itemID] = nil
            refresh()
        else
            drop(box.key)
        end
    end)
    slot:SetScript("OnReceiveDrag", function() drop(box.key) end)
    -- Picks up the item itself, as if from a link, so dropping it on another
    -- list moves it there. Nothing in your bags is touched.
    slot:RegisterForDrag("LeftButton")
    slot:SetScript("OnDragStart", function(self)
        C_Item.PickupItem(self.itemID)
        restartIdle()
    end)
    slot:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", GameTooltip_Hide)
    return slot
end

local function makeBox(kind)
    local box = CreateFrame("Frame", nil, side, "InsetFrameTemplate")

    -- the Auction House's list background, like Trash's
    local art = box:CreateTexture(nil, "BACKGROUND", nil, 2)
    art:SetAtlas("auctionhouse-background-index")
    art:SetPoint("TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", -3, 3)
    box.key = kind.key
    box.slots = {}
    box:EnableMouse(true)
    box:SetScript("OnReceiveDrag", function() drop(kind.key) end)
    box:SetScript("OnMouseUp", function() drop(kind.key) end)

    box.title = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    box.title:SetPoint("TOPLEFT", 8, -8)
    box.title:SetText(("|T%s:16|t %s"):format(kind.icon, kind.title))
    box.title:SetTextColor(unpack(kind.color))

    -- To vault's title opens the Vault (vault.lua), lighting up on hover
    if kind.key == "mail" then
        local link = CreateFrame("Button", nil, box)
        link:SetAllPoints(box.title)
        link:SetScript("OnClick", function()
            if S.settings.storage.enabled then S.storage.openWindow() end
        end)
        link:SetScript("OnReceiveDrag", function() drop(kind.key) end)
        link:SetScript("OnEnter", function(self)
            box.title:SetTextColor(1, 1, 1)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Open the Vault")
            GameTooltip:Show()
        end)
        link:SetScript("OnLeave", function()
            box.title:SetTextColor(unpack(kind.color))
            GameTooltip:Hide()
        end)
    end

    box.button = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    box.button:SetSize(80, 20)
    box.button:SetPoint("TOPRIGHT", -6, -4)
    box.button:SetText(kind.action)
    box.button:SetScript("OnClick", function()
        ACTIONS[kind.key]()
        restartIdle()
    end)

    box.empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    box.empty:SetPoint("TOPLEFT", BOX_EDGE + 2, -BOX_TOP - 4) -- where the icons go
    box.empty:SetText("Drop items here")
    return box
end

local boxes = {}
for i, kind in ipairs(KINDS) do boxes[i] = makeBox(kind) end

-- The boxes share the side's height, so how many icons fit changes with the
-- size of your bags. A box too short for a full-size row gets one row of
-- smaller icons. A list longer than fits shows its first ones.
local iconSize, perRow, shown = ICON, 0, 0

local function layout(width, height)
    local boxHeight = (height - HEADER - (#boxes - 1) * BOX_GAP) / #boxes
    for i, box in ipairs(boxes) do
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", 0, -HEADER - (i - 1) * (boxHeight + BOX_GAP))
        box:SetPoint("TOPRIGHT", 0, -HEADER - (i - 1) * (boxHeight + BOX_GAP))
        box:SetHeight(boxHeight)
    end
    local room = boxHeight - BOX_TOP - BOX_BOTTOM -- under the title
    iconSize = math.min(ICON, room)
    perRow = math.floor((width - 2 * BOX_EDGE + GAP) / (iconSize + GAP))
    local rows = math.max(1, math.floor((room + GAP) / (iconSize + GAP)))
    shown = perRow * rows
end

local function fillBox(box)
    local items = {}
    for itemID, key in pairs(SnugUXCharDB.sort) do
        if key == box.key then items[#items + 1] = itemID end
    end
    table.sort(items)

    for i = 1, math.max(math.min(#items, shown), #box.slots) do
        local itemID = i <= shown and items[i] or nil
        if itemID and not box.slots[i] then box.slots[i] = makeSlot(box) end
        local slot = box.slots[i]
        slot.itemID = itemID
        slot:SetShown(itemID ~= nil)
        if itemID then
            local row, column = math.floor((i - 1) / perRow), (i - 1) % perRow
            slot:SetSize(iconSize, iconSize)
            slot:SetPoint("TOPLEFT", BOX_EDGE + column * (iconSize + GAP), -BOX_TOP - row * (iconSize + GAP))
            slot.icon:SetTexture(C_Item.GetItemIconByID(itemID))
            local count = C_Item.GetItemCount(itemID)
            slot.count:SetText(count > 0 and count or "")
            slot.icon:SetDesaturated(count == 0) -- greyed when you carry none
        end
    end
    box.empty:SetShown(#items == 0)
    box.button:SetShown(place == box.key)
    if box.key == "mail" then
        box.button:SetText(mailLabel())
        box.button:SetEnabled(S.storage.isWorking() or S.network.primary() ~= nil)
    end
end

-- Measures first: the side's height changes with your bags, and right as it
-- appears the game may not know it yet, so it's measured on every fill
local function fillBoxes()
    layout(side:GetSize())
    for _, box in ipairs(boxes) do fillBox(box) end
end

-- You changed a list: the boxes, the glow on listed items in the bags, and
-- the idle count starts again
refresh = function()
    fillBoxes()
    S.bags.redraw()
    restartIdle()
end

-- The line above the lists says how the mailing's going, or that To vault
-- has nowhere to go yet
local function showMailing()
    if place == "mail" and S.network.primary() == nil then
        hint:SetText(NO_PRIMARY)
    elseif place == "mail" and S.storage.status ~= "" then
        hint:SetText(S.storage.status)
    else
        hint:SetText(HINT)
    end
    if side:IsVisible() then fillBoxes() end
end

side:SetScript("OnSizeChanged", fillBoxes)
side:SetScript("OnShow", fillBoxes)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Merchant, bank, mailbox
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The bags open if they weren't. The fill puts the list's button up even if
-- the lists were already out.
local function arrive(key)
    place = key
    OpenAllBags()
    if wantedAt(key) then showSide(true) end
    fillBoxes()
end

local function leave(key)
    if place ~= key then return end
    place, acted = nil, nil
    hint:SetText(HINT)
    fillBoxes() -- takes the list's button down
    showSide(false)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The bags: an icon on sorted items
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- bags.lua calls this on each button it draws. Colour round a slot is
-- Blizzard's (quality, quest), so a sorted item only gets its list's icon in
-- the corner.
function S.bags.decorate(button)
    local kind = KIND[S.bags.sortKind(button:GetBagID(), button:GetID())]
    if not button.snugSort then
        if not kind then return end
        local icon = button:CreateTexture(nil, "OVERLAY", nil, 7)
        icon:SetSize(13, 13)
        icon:SetPoint("TOPLEFT", 2, -2)
        button.snugSort = { icon = icon }
    end
    local marks = button.snugSort
    marks.icon:SetShown(kind ~= nil)
    if kind then
        marks.icon:SetTexture(kind.icon)
    end
    -- Sorted items fade towards grey, so the items you still use stand out.
    -- Only undo our own fading: Blizzard greys out locked items too.
    if kind then
        button.icon:SetDesaturation(0.8)
        marks.faded = true
    elseif marks.faded then
        button.icon:SetDesaturation(0)
        marks.faded = false
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Mailed items only leave your bags when Send goes through
S.register.event("MAIL_SEND_SUCCESS", function() acted = "mail" end)

-- What's grey in your bags at login is where "come in" counts from. The
-- first time, before greys were tagged, they all go on To vendor: until
-- then every grey was sold as if it were listed.
S.register.playerLogin(function()
    if SnugUXCharDB.greysTagged then
        carriedGreys = greysInBags()
    else
        tagNewGreys()
        SnugUXCharDB.greysTagged = true
    end
end)

-- The bags redraw themselves on this too, but before a new tag goes on:
-- so once more for its icon
S.register.event("BAG_UPDATE_DELAYED", function()
    if tagNewGreys() then S.bags.redraw() end
    if acted then prune(acted) end
    if side:IsVisible() then fillBoxes() end
end)

S.register.event("MERCHANT_SHOW",    function() arrive("vendor") end)
S.register.event("MERCHANT_CLOSED",  function() leave("vendor") end)
S.register.event("BANKFRAME_OPENED", function() arrive("bank") end)
S.register.event("BANKFRAME_CLOSED", function() leave("bank") end)
S.register.event("MAIL_SHOW",        function() arrive("mail") end)
-- The window hiding, since MAIL_CLOSED can't be counted on
S.register.playerLogin(function()
    MailFrame:HookScript("OnHide", function() leave("mail") end)
end)

S.register.playerLogin(function()
    S.storage.onChange(showMailing)
end)
