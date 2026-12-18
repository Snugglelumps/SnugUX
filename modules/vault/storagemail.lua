--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the mailing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

local storage = S.storage

-- Storage: what does the mailing. Three jobs, one at a time, half a second a step:
--   Send      every stack on Sort's To vault list, to where it goes (routes.lua)
--   Fill      on whoever was asked: finds what's been asked for and mails it off
--   Put away  mail marked Stow: kept if it belongs here, sent on if not
-- Send and Put away mail with the subject Stow, Fill with Request
-- (storagememory.lua), so only what's to be put away gets put away.
--
-- Fill, each step, does the first of these that applies:
--   1. Everything one character asked for is in your bags: mail it to them.
--   2. Bags full: mail what you have of it. Failing that, stop: what's in
--      your bags stays.
--   3. A mail showing has something wanted: take it.
--   4. More mail than is showing: empty some mails, wait for the next ones
--      to come in, and keep looking. The mailbox refreshes once a minute.
--   5. Otherwise mail what was found, note what wasn't, and go on to the next
--      character's request.
-- Fill mails just what was asked for: the last stack is split. Send mails
-- whole stacks.
-- COD mail is never touched.

local STEP = 0.5
local KEEP_FREE = 1       -- bag slots left empty
local MAILS_TO_CLEAR = 10 -- emptied before each refresh
local REFRESH = 61        -- seconds between CheckInbox calls the server allows
local STUCK = 10          -- the same step this many times over: give up

local job               -- the running step function
local ticker
local mailing           -- true from attaching until the server answers
local lastCheck = 0     -- when the mailbox was last refreshed
local waitUntil = 0     -- nothing happens before then
local clearTo           -- stop emptying at this many mails showing
local cannotMail = {}   -- [itemID] = true: wouldn't attach
local notFound = {}     -- [who asked] = what Fill gave up on this time, in words
local lastTake, takes   -- what the last step took, and how often in a row

storage.status = ""

local function say(text)
    storage.status = text
    storage.changed()
end

local function stop(text)
    if ticker then ticker:Cancel() end
    ticker, job = nil, nil
    mailing = false
    say(text)
end

function storage.isWorking()
    return job ~= nil
end

function storage.stop()
    stop("Stopped.")
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function freeSlots()
    local free = 0
    for bag = 0, NUM_BAG_SLOTS do free = free + C_Container.GetContainerNumFreeSlots(bag) end
    return free
end

-- Up to one mail's worth of stacks that wanted(itemID, stackCount, bag, slot) says yes to
local function pickStacks(wanted)
    local picks = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isBound and not info.isLocked and not cannotMail[info.itemID]
                and #picks < ATTACHMENTS_MAX_SEND and wanted(info.itemID, info.stackCount, bag, slot) then
                table.insert(picks, { bag = bag, slot = slot, itemID = info.itemID,
                    count = info.stackCount, stack = info.stackCount })
            end
        end
    end
    return picks
end

-- Stacks until each count is covered, the last of each cut down to just
-- what's still wanted (mail splits it)
local function pickFor(wants)
    local left = CopyTable(wants)
    local picks = pickStacks(function(itemID, count)
        if (left[itemID] or 0) <= 0 then return false end
        left[itemID] = left[itemID] - count
        return true
    end)
    for i = #picks, 1, -1 do
        local pick = picks[i]
        if left[pick.itemID] < 0 then
            pick.count = pick.count + left[pick.itemID]
            left[pick.itemID] = 0
        end
    end
    return picks
end

-- What of it isn't in your bags yet
local function notCarried(wants)
    local missing = {}
    for itemID, count in pairs(wants) do
        local short = count - C_Item.GetItemCount(itemID)
        if short > 0 then missing[itemID] = short end
    end
    return missing
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Mailing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Attaches, gives the form a moment to catch up, and sends what attached
local function mail(to, picks, subject)
    mailing = true
    ClearCursor()
    ClearSendMail()
    for number, pick in ipairs(picks) do
        if pick.count < pick.stack then
            C_Container.SplitContainerItem(pick.bag, pick.slot, pick.count)
        else
            C_Container.PickupContainerItem(pick.bag, pick.slot)
        end
        ClickSendMailItemButton(number)
        ClearCursor() -- one that wouldn't attach goes back
    end

    C_Timer.After(0.3, function()
        if job == nil then return end

        local any = false
        for number, pick in ipairs(picks) do
            if GetSendMailItem(number) then
                any = true
            else
                cannotMail[pick.itemID] = true
            end
        end

        if not any then
            mailing = false
        elseif GetSendMailPrice() > GetMoney() then
            stop("You can't afford the postage.")
        else
            say("Mailing to " .. to)
            SendMail(to, subject, "")
        end
    end)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The mailbox
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The last attachment wanted(itemID) says yes to, oldest mail first
local function findAttachment(wanted)
    local shown = GetInboxNumItems()
    for mail = shown, 1, -1 do
        local _, _, _, _, _, codAmount = GetInboxHeaderInfo(mail)
        if codAmount == 0 then
            for slot = ATTACHMENTS_MAX_RECEIVE, 1, -1 do
                local _, itemID, _, count = GetInboxItem(mail, slot)
                if itemID and wanted(itemID) then
                    return { mail = mail, slot = slot, itemID = itemID, count = count }
                end
            end
        end
    end
end

-- False once it's plain the server won't give us this one (a unique item you
-- already carry, say), so it doesn't ask forever
local function take(found)
    local key = table.concat({ found.mail, found.slot, found.itemID, found.count, (GetInboxNumItems()) }, ":")
    takes = key == lastTake and takes + 1 or 1
    lastTake = key
    if takes > STUCK then
        local name = C_Item.GetItemNameByID(found.itemID) or "an item"
        stop("Stuck: the mailbox won't give up " .. name .. ".")
        return
    end
    TakeInboxItem(found.mail, found.slot)
end

hooksecurefunc("CheckInbox", function() lastCheck = GetTime() end)

-- Empties a few mails, then waits out the minute and asks for the next ones
local function digDeeper()
    local shown = GetInboxNumItems()
    clearTo = clearTo or math.max(shown - MAILS_TO_CLEAR, 0)

    local found = findAttachment(function() return true end)
    if found and shown > clearTo then
        say("Clearing mail to see what's behind it")
        take(found)
        return
    end

    if found == nil and shown >= 50 then
        stop("Every mail showing is empty, a letter or COD. Clear some by hand.")
        return
    end

    local left = math.ceil(lastCheck + REFRESH - GetTime())
    if left > 0 then
        say("Waiting for more mail: " .. left .. "s")
        return
    end
    clearTo = nil
    waitUntil = GetTime() + 2 -- the new mails take a moment
    CheckInbox()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Send and Fill
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function start(step)
    job = step
    clearTo, lastTake = nil, nil
    cannotMail = {}
    notFound = {}
    waitUntil = 0
    ticker = C_Timer.NewTicker(STEP, function()
        if mailing or GetTime() < waitUntil then return end
        if C_Mail.IsCommandPending() then return end
        job()
    end)
end

-- Every stack whereTo(itemID, stackCount, bag, slot) names someone for, to
-- them. Each mail goes to whoever the first stack left is for.
function storage.send(whereTo)
    start(function()
        local to
        local picks = pickStacks(function(itemID, count, bag, slot)
            local name = whereTo(itemID, count, bag, slot)
            to = to or name
            return name ~= nil and name == to
        end)
        if #picks == 0 then
            stop(next(cannotMail) and "Sent, except what can't be mailed." or "Sent.")
            return
        end
        mail(to, picks, storage.STOW_SUBJECT)
    end)
end

local function namesOf(items)
    local names = {}
    for itemID, count in pairs(items) do
        table.insert(names, count .. " " .. (C_Item.GetItemNameByID(itemID) or "item " .. itemID))
    end
    return table.concat(names, ", ")
end

-- The first request not given up on
local function nextRequest()
    for who, wants in pairs(storage.requests(storage.me)) do
        if not notFound[who] then return who, wants end
    end
end

local function fillStep()
    local who, wants = nextRequest()
    if who == nil then
        local notes = {}
        for name, what in pairs(notFound) do table.insert(notes, what .. " for " .. name) end
        stop(#notes > 0 and "Not found: " .. table.concat(notes, "; ") or "Every request is in the mail.")
        return
    end

    local missing = notCarried(wants)
    local picks = pickFor(wants)

    if #picks > 0 and (next(missing) == nil or freeSlots() <= KEEP_FREE) then
        mail(who, picks, storage.REQUEST_SUBJECT)
        return
    end

    if freeSlots() <= KEEP_FREE then
        stop("Your bags are full: make room to take out what's been asked for.")
        return
    end

    local found = findAttachment(function(itemID) return missing[itemID] end)
    if found then
        say("Taking what " .. who .. " asked for")
        take(found)
        return
    end

    local shown, total = GetInboxNumItems()
    if total > shown and next(missing) then
        digDeeper()
        return
    end

    if #picks > 0 then
        mail(who, picks, storage.REQUEST_SUBJECT)
        return
    end
    notFound[who] = namesOf(next(missing) and missing or wants)
end

function storage.fill()
    start(fillStep)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Put away
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Each stack in mail marked Stow goes where it belongs (network.lua): taken
-- out, and kept if it belongs here or mailed on if it belongs to someone
-- else. Takes while there's a free slot, keep free's included: that's the
-- working room. With none, mails on what it took. What was already in your
-- bags stays.
-- A stack with no room anywhere on the network is kept.
-- Tradeoffs: stopped halfway (the mailbox closed), what was taken to send on
-- stays in your bags. Stow mail behind the 50 showing waits for the next visit.

local sendOn = {} -- [to] = { [itemID] = count }, taken out, still to mail on

-- The last attachment on a mail marked Stow, oldest mail first
local function findStowMail()
    for mail = GetInboxNumItems(), 1, -1 do
        local _, _, _, subject, _, codAmount = GetInboxHeaderInfo(mail)
        if subject == storage.STOW_SUBJECT and codAmount == 0 then
            for slot = ATTACHMENTS_MAX_RECEIVE, 1, -1 do
                local _, itemID, _, count = GetInboxItem(mail, slot)
                if itemID then return { mail = mail, slot = slot, itemID = itemID, count = count } end
            end
        end
    end
end

function storage.hasStowMail()
    return findStowMail() ~= nil
end

-- One character's worth of what's to mail on: who, and the stacks
local function nextSendOn()
    for to, items in pairs(sendOn) do
        local picks = pickFor(items)
        if #picks > 0 then return to, picks end
        sendOn[to] = nil
    end
end

local function putAwayStep()
    local found = findStowMail()
    if found and freeSlots() > 0 then
        local to = S.network.belongsTo(found.itemID, storage.me)
        say("Putting away your mail")
        take(found)
        -- Only the first try: a take tried again hasn't come out yet
        if takes == 1 and to ~= nil and to ~= storage.me then
            sendOn[to] = sendOn[to] or {}
            sendOn[to][found.itemID] = (sendOn[to][found.itemID] or 0) + found.count
        end
        return
    end

    local to, picks = nextSendOn()
    if to then
        for _, pick in ipairs(picks) do
            local left = sendOn[to][pick.itemID] - pick.count
            sendOn[to][pick.itemID] = left > 0 and left or nil
        end
        mail(to, picks, storage.STOW_SUBJECT)
        return
    end

    if found then
        stop("Your bags are full: make room to put your mail away.")
    else
        stop("Mail put away.")
    end
end

function storage.putAway()
    sendOn = {}
    start(putAwayStep)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.event("MAIL_SEND_SUCCESS", function()
    if job == nil then return end
    mailing = false
    waitUntil = GetTime() + 1 -- the bags still hold the stacks for a moment
end)
S.register.event("MAIL_FAILED", function()
    if mailing then stop("The mail didn't go through.") end
end)

S.register.playerLogin(function()
    MailFrame:HookScript("OnHide", function()
        if job then stop("Stopped: the mailbox closed.") end
    end)
end)
