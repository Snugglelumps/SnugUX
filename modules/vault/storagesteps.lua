--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the next step, top middle
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- One line at the top of the screen, no background: the next thing the
-- character you're on can do for the Vault. Nothing to do, nothing shows.
-- The first of these that applies:
--   1. Mailing under way: how it's going. Click to stop.
--   2. Asked for something that's only in your bank: go to the bank.
--   3. Asked for something you carry or have in the mail: go to a mailbox,
--      and there, click to send it all (Fill, storagemail.lua).
--   4. Mail marked Stow showing at the mailbox: click to put it away
--      (storagemail.lua).
--   5. Your To vault list, or anything routed, in your bags: go to a
--      mailbox, and there, click to deposit it (bagsort.lua). With no
--      primary yet, says to link one.
--   6. Bought something at the auction house: check your mail. Goes once
--      a mailbox opens (lists.lua).
--   7. You asked someone for something: log into them.
-- Sending is a click, never by itself: postage costs gold.

local TOP = 16         -- from the top of the screen
local SHOWN_ITEMS = 2  -- named in the line, the rest are "…"

local step = CreateFrame("Button", nil, UIParent)
step:SetPoint("TOP", 0, -TOP)
step:SetSize(400, 34)
step:Hide()

local heading = step:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
heading:SetPoint("TOP")
heading:SetText("VAULT")
heading:SetAlpha(0.75)

local line = step:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
line:SetPoint("TOP", heading, "BOTTOM", 0, -3)

local atBank = false

-- "40 Runecloth, 2 Black Lotus…"
local function itemsText(items)
    local names, more = {}, false
    for itemID, count in pairs(items) do
        if #names == SHOWN_ITEMS then
            more = true
        else
            table.insert(names, count .. " " .. (C_Item.GetItemNameByID(itemID) or "item " .. itemID))
        end
    end
    return table.concat(names, ", ") .. (more and "…" or "")
end

-- Everything others have asked of you: { [itemID] = count }
local function owed()
    local items = {}
    for _, wants in pairs(S.storage.requests(S.storage.me)) do
        for itemID, count in pairs(wants) do items[itemID] = (items[itemID] or 0) + count end
    end
    return items
end

-- What's asked of you that you'd have to take out of the bank, and whether
-- any of it is in your bags or mail already
local function whereOwed(items)
    local mine = S.storage.character(S.storage.me)
    local fromBank, carried = {}, false
    for itemID, count in pairs(items) do
        local onHand = (mine.bags[itemID] or 0) + (mine.mail[itemID] or 0)
        local banked = mine.bank[itemID] or 0
        if onHand < count and banked > 0 then fromBank[itemID] = math.min(count - onHand, banked) end
        if onHand > 0 then carried = true end
    end
    return fromBank, carried
end

-- How many stacks you carry that Send would mail
local function vaultStacks()
    local stacks = 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if S.bags.sendsTo(bag, slot) then stacks = stacks + 1 end
        end
    end
    return stacks
end

-- The one you're waiting on for the most items
local function mostWaitedOn()
    local best, bestItems, bestCount = nil, nil, 0
    for holder, items in pairs(S.storage.waitingOn()) do
        local count = 0
        for _, number in pairs(items) do count = count + number end
        if count > bestCount then best, bestItems, bestCount = holder, items, count end
    end
    return best, bestItems
end

-- The text, and what a click does (nil: nothing)
local function nextStep()
    if S.storage.isWorking() then return S.storage.status .. "  |cff8a8a8a(click to stop)|r", S.storage.stop end

    local atMailbox = MailFrame:IsShown()
    local items = owed()
    if next(items) ~= nil then
        local fromBank, carried = whereOwed(items)
        if next(fromBank) ~= nil then
            local where = atBank and "Take out of your bank: " or "Go to the bank: take out "
            return where .. itemsText(fromBank)
        end
        if carried and atMailbox then return "|cffffd100Click to send what's been asked for|r: " .. itemsText(items), S.storage.fill end
        if carried then return "Go to a mailbox: send " .. itemsText(items) end
    end

    if atMailbox and S.storage.hasStowMail() then return "|cffffd100Click to put away your mail|r", S.storage.putAway end

    if S.network.primary() == nil and S.bags.carriesAny("mail") then return "No primary yet: link a character in Storage" end
    local stacks = vaultStacks()
    if stacks > 0 and atMailbox then return "|cffffd100Click to deposit|r (" .. stacks .. " stacks)", S.bags.sendToVault end
    if stacks > 0 then return "Go to a mailbox: deposit (" .. stacks .. " stacks)" end

    if S.storage.character(S.storage.me).auctionMail then return "Check your mail: your auction house buys" end

    local holder, waiting = mostWaitedOn()
    if holder ~= nil then return "Log into " .. holder .. ": they have your " .. itemsText(waiting) end
    return nil
end

local function draw()
    local text, action = nextStep()
    step:SetShown(text ~= nil)
    if text == nil then return end
    line:SetText(text)
    step.action = action
    step:EnableMouse(action ~= nil)
    step:SetWidth(math.max(line:GetStringWidth(), heading:GetStringWidth()) + 20)
end

step:SetScript("OnClick", function(self)
    self.action()
    draw()
end)

S.register.playerLogin(function()
    S.storage.onChange(draw)
    draw()
end)
S.register.event("MAIL_SHOW", function()
    S.storage.status = ""
    draw()
end)
S.register.event("MAIL_CLOSED", draw)
S.register.event("BANKFRAME_OPENED", function()
    atBank = true
    draw()
end)
S.register.event("BANKFRAME_CLOSED", function()
    atBank = false
    draw()
end)
S.register.event("GET_ITEM_INFO_RECEIVED", function()
    if step:IsShown() then draw() end
end)
