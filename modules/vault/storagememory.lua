--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: what the bank alts hold
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("storage", {
    group = "vault",
    title = "Vault",
    blurb = "Every linked character's items, remembered for the whole account: browse them from anyone, ask for some, and mail To vault.",
})

-- Storage: every character's items, remembered for the whole account, so you
-- can browse them from anyone, ask for some, and see who to log into. Only
-- linked characters' items are the network's (network.lua): those are the
-- ones shown and asked for. To vault mails to where things belong (routes.lua).
--
-- Each character reads its own bags, bank and mailbox when it's on, so selling,
-- deleting and auctioning need no tracking: the next read just doesn't have
-- them. Mail you send to any of your characters is added when you send it.
-- A character is known once it has logged in with this on, and its bank is as
-- of its last visit to the bank.
--
-- The mailbox only shows 50 mails. While it shows them all, it's copied whole.
-- While there are more, what leaves the ones showing is subtracted instead.
-- Tradeoffs: mail still on its way is missed by a whole copy until it lands, and
-- mail returned unopened after 30 days is still counted until the next one.
-- Items are counted by ID, so two "of the Bear" variants are one item.
-- Soulbound items aren't the Vault's: nobody else can have them, so they're
-- left out of the counts. They still take up a slot, so the bags' layout
-- keeps them, marked bound.
--
-- The bank is read as containers named CharacterBankTab_1, _2... on this
-- client: the first is the bank itself, each after it one bank bag slot.
-- All of them are read, however many the game names.
--
-- It's all re-read from the characters as they log in, so when its layout
-- changes the old data is just thrown away: raise DATA_VERSION. Version 2
-- started over for the network, along with categories and routes; 3 for
-- linking storage and crafting apart.
--
-- SnugUXStorageDB (account wide):
--   version = DATA_VERSION
--   chars[name] = { bags = { [itemID] = count }, bank = {}, mail = {},
--     containers[bag ID] = { size, family, bagItemID,
--                            items[slot] = { itemID, count, bound } },
--     and the network's settings for them (network.lua) }
--   requests[who has it][who asked][itemID] = count still wanted
--   postage    copper paid, by every character, on mail between two linked
--              characters
local storage = {}
S.storage = storage

local DATA_VERSION = 3            -- saved data from any other version is thrown away
local STOW_SUBJECT = "Stow"       -- mail to be put away where it belongs (storagemail.lua)
local REQUEST_SUBJECT = "Request" -- mail that fills a request
storage.STOW_SUBJECT = STOW_SUBJECT
storage.REQUEST_SUBJECT = REQUEST_SUBJECT

local db
local inbox          -- [itemID] = count, the mails showing now; nil with the mailbox closed
local attached = {}  -- [itemID] = count, the last non-empty send form
local attachedPrice = 0 -- that form's postage
local sending        -- { to =, items =, price = } between pressing Send and the server's answer

function storage.postage()
    return db.postage
end

-- One of your characters, by a typed name in any case
function storage.knownAs(name)
    for known in pairs(db.chars) do
        if known:lower() == name:lower() then return known end
    end
end

-- Every character seen, you included, by name
function storage.characters()
    local names = {}
    for name in pairs(db.chars) do table.insert(names, name) end
    table.sort(names)
    return names
end

-- { bags = {}, bank = {}, mail = {}, containers = {}, and its network settings }
function storage.character(name)
    return db.chars[name]
end

local function addUp(items, name)
    for _, place in ipairs({ "bags", "bank", "mail" }) do
        for itemID, count in pairs(db.chars[name][place]) do
            items[itemID] = (items[itemID] or 0) + count
        end
    end
end

-- [itemID] = count, every linked character's: bags, bank and mail
function storage.networkItems()
    local items = {}
    for _, name in ipairs(S.network.linked()) do addUp(items, name) end
    return items
end

-- The same, less yours: what you can ask for
function storage.othersItems()
    local items = {}
    for _, name in ipairs(S.network.linked()) do
        if name ~= storage.me then addUp(items, name) end
    end
    return items
end

-- [itemID] = count one character holds, or every character with no name
function storage.held(name)
    local items = {}
    for known in pairs(db.chars) do
        if name == nil or name == known then addUp(items, known) end
    end
    return items
end

-- How many one character holds: bags, bank and mail
local function holds(name, itemID)
    local places = db.chars[name]
    return (places.bags[itemID] or 0) + (places.bank[itemID] or 0) + (places.mail[itemID] or 0)
end

-- How many the other linked characters hold
function storage.others(itemID)
    local count = 0
    for _, name in ipairs(S.network.linked()) do
        if name ~= storage.me then count = count + holds(name, itemID) end
    end
    return count
end

-- Where the bank alt you're on has it: "bags", "mail", "bank", or nil. The first
-- that has any.
function storage.whereIs(itemID)
    for _, place in ipairs({ "bags", "mail", "bank" }) do
        if db.chars[storage.me][place][itemID] then return place end
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Requests
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- What the stow rules pull (routes.lua): an item ruled to someone that
-- another storage character holds is owed to them, as much as fits in their
-- room (network.lua). Worked out fresh each time, never saved, so a new rule,
-- loot landing in the wrong place, or a character linked later all show up
-- by themselves. Items without a rule are never pulled, and nor is what a
-- crafter-only character holds: those are its reagents.
-- { [holder] = { [who it's ruled to] = { [itemID] = count } } }
-- Tradeoff: the room is shared out in whatever order the items come, so
-- with too little of it, which items go first isn't chosen.
function storage.pulls()
    local pulls, slotsTaken = {}, {}
    for _, holder in ipairs(S.network.withRole("storage")) do
        for itemID, count in pairs(storage.held(holder)) do
            local to = S.routes.ruleFor(itemID)
            if to ~= nil and to ~= holder then
                local stack = C_Item.GetItemMaxStackSizeByID(itemID) or 1
                local slots = S.network.slotsAvail(to, itemID) - (slotsTaken[to] or 0)
                local give = math.min(count, math.max(slots, 0) * stack)
                if give > 0 then
                    slotsTaken[to] = (slotsTaken[to] or 0) + math.ceil(give / stack)
                    pulls[holder] = pulls[holder] or {}
                    pulls[holder][to] = pulls[holder][to] or {}
                    pulls[holder][to][itemID] = give
                end
            end
        end
    end
    return pulls
end

-- What's been asked of one character, and what the rules pull from them:
-- { [who for] = { [itemID] = count } }, each no more than they hold
function storage.requests(holder)
    local all = {}
    local function add(who, wants)
        for itemID, count in pairs(wants) do
            all[who] = all[who] or {}
            local give = math.min((all[who][itemID] or 0) + count, holds(holder, itemID))
            if give > 0 then all[who][itemID] = give end
        end
    end
    for who, wants in pairs(db.requests[holder] or {}) do add(who, wants) end
    for who, wants in pairs(storage.pulls()[holder] or {}) do add(who, wants) end
    for who, wants in pairs(all) do
        if next(wants) == nil then all[who] = nil end
    end
    return all
end

-- Everything this character wants: { [itemID] = count }
function storage.wants()
    local wants = {}
    for _, asked in pairs(db.requests) do
        for itemID, count in pairs(asked[storage.me] or {}) do
            wants[itemID] = (wants[itemID] or 0) + count
        end
    end
    return wants
end

-- What you're owed by each character, asked for or pulled by the rules:
-- { [holder] = { [itemID] = count } }
function storage.waitingOn()
    local waiting = {}
    for _, holder in ipairs(S.network.linked()) do
        if holder ~= storage.me then waiting[holder] = storage.requests(holder)[storage.me] end
    end
    return waiting
end

-- Who to ask, in order: the linked characters by storage priority, never you
local function askable()
    local names = {}
    for _, name in ipairs(S.network.linked()) do
        if name ~= storage.me then table.insert(names, name) end
    end
    return names
end

-- Asks whoever holds it, the first for as much as they have. 0 takes it back.
function storage.want(itemID, count)
    for _, holder in ipairs(askable()) do
        local ask = math.max(0, math.min(count, holds(holder, itemID)))
        count = count - ask

        local asked = db.requests[holder] or {}
        local wants = asked[storage.me] or {}
        wants[itemID] = ask > 0 and ask or nil
        asked[storage.me] = next(wants) and wants or nil
        db.requests[holder] = next(asked) and asked or nil
    end
end

local function takeOffRequests(holder, who, items)
    local wants = (db.requests[holder] or {})[who]
    if wants == nil then return end
    for itemID, count in pairs(items) do
        if wants[itemID] then
            wants[itemID] = wants[itemID] > count and wants[itemID] - count or nil
        end
    end
    if next(wants) == nil then db.requests[holder][who] = nil end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Reading the character you're on
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The bag item sitting in a bag-bar slot, or nil: the backpack has none
local function bagItemOf(bag)
    if bag == Enum.BagIndex.Backpack then return nil end
    return GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(bag))
end

-- The bank's containers, the bank itself first: { bag ID, ... }. Item counts
-- and the bank deposit button read the bank with it too.
function storage.bankBags()
    local bags, i = {}, 1
    while Enum.BagIndex["CharacterBankTab_" .. i] do
        table.insert(bags, Enum.BagIndex["CharacterBankTab_" .. i])
        i = i + 1
    end
    return bags
end

-- [itemID] = count, leaving out what's soulbound, and each bag's layout into
-- containers. A bag-bar slot with no bag is size 0.
local function readBagList(bags, containers, withBagItem)
    local counts = {}
    for _, bag in ipairs(bags) do
        local size = C_Container.GetContainerNumSlots(bag)
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        local container = { size = size, family = family or 0, items = {} }
        if withBagItem then container.bagItemID = bagItemOf(bag) end
        for slot = 1, size do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                container.items[slot] = { itemID = info.itemID, count = info.stackCount, bound = info.isBound }
                if not info.isBound then
                    counts[info.itemID] = (counts[info.itemID] or 0) + info.stackCount
                end
            end
        end
        containers[bag] = container
    end
    return counts
end

local function countInbox(shown)
    local counts = {}
    for mail = 1, shown do
        for slot = 1, ATTACHMENTS_MAX_RECEIVE do
            local _, itemID, _, count = GetInboxItem(mail, slot)
            if itemID then counts[itemID] = (counts[itemID] or 0) + count end
        end
    end
    return counts
end

local function readInbox()
    local shown, total = GetInboxNumItems()
    local now = countInbox(shown)
    local mine = db.chars[storage.me]

    -- Nothing at all is also what a mailbox says before its mail arrives, so
    -- that's never a whole copy
    if total > 0 and shown >= total then
        mine.mail = now
    else
        for itemID, count in pairs(inbox or {}) do
            local taken = count - (now[itemID] or 0)
            if taken > 0 then
                local left = (mine.mail[itemID] or 0) - taken
                mine.mail[itemID] = left > 0 and left or nil
            end
        end
        for itemID, count in pairs(now) do
            mine.mail[itemID] = math.max(mine.mail[itemID] or 0, count)
        end
    end
    inbox = now
end

local bankOpen = false

local function readBags()
    local mine = db.chars[storage.me]
    local carried = {}
    for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do table.insert(carried, bag) end
    mine.bags = readBagList(carried, mine.containers, true)
    if bankOpen then
        mine.bank = readBagList(storage.bankBags(), mine.containers, false)
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Mail you send
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function countAttached()
    local counts = {}
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local name, itemID, _, count = GetSendMailItem(slot)
        if name then counts[itemID] = (counts[itemID] or 0) + count end
    end
    return counts
end

-- Runs after Blizzard's SendMail, by which time the form may have been emptied,
-- so it falls back on the last form with something in it, and its postage
hooksecurefunc("SendMail", function(to)
    local items, price = countAttached(), GetSendMailPrice()
    if next(items) == nil then items, price = attached, attachedPrice end
    attached, attachedPrice = {}, 0
    sending = { to = to, items = items, price = price }
end)

local function sent()
    if sending == nil then return end
    local to, items, price = sending.to, sending.items, sending.price
    sending = nil

    local mine = storage.knownAs(to)
    if mine and S.network.isLinked(mine) and S.network.isLinked(storage.me) then
        db.postage = db.postage + price
    end
    if mine then
        local mail = db.chars[mine].mail
        for itemID, count in pairs(items) do mail[itemID] = (mail[itemID] or 0) + count end
    end
    takeOffRequests(storage.me, mine or to, items)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Every change ends here, and whatever shows any of it redraws
local watchers = {}

function storage.onChange(redraw)
    table.insert(watchers, redraw)
end

function storage.changed()
    for _, redraw in ipairs(watchers) do redraw() end
end

S.register.playerLogin(function()
    if SnugUXStorageDB == nil or SnugUXStorageDB.version ~= DATA_VERSION then
        SnugUXStorageDB = { version = DATA_VERSION, chars = {}, requests = {}, postage = 0 }
    end
    db = SnugUXStorageDB
    storage.me = GetUnitName("player", true)
    db.chars[storage.me] = db.chars[storage.me] or { bags = {}, bank = {}, mail = {}, containers = {},
        roles = {}, keepFree = 0, networkBags = {} }
    readBags()
end)

-- The bags can load before you've logged in, with nothing to save to yet
S.register.event("BAG_UPDATE_DELAYED", function()
    if db == nil then return end
    readBags()
    storage.changed()
end)

S.register.event("BANKFRAME_OPENED", function()
    bankOpen = true
    readBags()
    storage.changed()
end)
S.register.event("BANKFRAME_CLOSED", function() bankOpen = false end)

S.register.event("MAIL_INBOX_UPDATE", function()
    if MailFrame:IsShown() then
        readInbox()
        storage.changed()
    end
end)
S.register.playerLogin(function()
    MailFrame:HookScript("OnHide", function()
        inbox = nil
        attached, attachedPrice = {}, 0
        sending = nil
    end)
end)

-- Pressing Send can empty the form, so an emptied one is never remembered
S.register.event("MAIL_SEND_INFO_UPDATE", function()
    local now = countAttached()
    if next(now) ~= nil then attached, attachedPrice = now, GetSendMailPrice() end
end)
S.register.event("MAIL_SEND_SUCCESS", function()
    sent()
    storage.changed()
end)
S.register.event("MAIL_FAILED", function() sending = nil end)
