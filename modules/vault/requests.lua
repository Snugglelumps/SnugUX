--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: requests and request groups
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- A request is an item and an amount: a total. Two requests for the same
-- item are two requests, each closing on its own.
--
-- Every request is in a group, and the group says who it's for: one or more
-- characters, or no one. While a request is open, its item moves to its
-- group's characters (routing.lua) until they hold the amount between them.
-- A group for no one is just demand: the system wants that much, wherever it
-- ends up.
--
-- Gathered: there's the amount, counting everything the network holds plus
-- what the group's characters hold off the network (you, when you asked from
-- a character that isn't linked). From then it's only on its way.
-- Closed: it's where it's going. Its characters hold the amount, or, for a
-- group for no one, it's gathered. Then it's gone, with no history. Should
-- some go missing on the way (sold, used), it's simply not gathered anymore.
--
-- Asking from Main makes a request in the group picked for this sitting
-- (requests.sessionGroup, which the Vault forgets when its window closes),
-- or else in a group of its own, named after the item, for whoever asked.
-- A group goes with its last request, closed or taken back. A new one stays
-- until it's had some.
--
-- SnugUXStorageDB.requestGroups[id] = { name, characters = { name, ... } }
-- SnugUXStorageDB.nextGroupID
-- SnugUXStorageDB.requests = { { itemID, amount, group = id }, ... } oldest first

local storage = S.storage
local requests = {}
S.requests = requests

requests.sessionGroup = nil -- a group id while one is picked, else nil

local function db()
    return SnugUXStorageDB
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Groups
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- { id, ... }, oldest first
function requests.groups()
    local ids = {}
    for id in pairs(db().requestGroups) do table.insert(ids, id) end
    table.sort(ids)
    return ids
end

-- { name, characters }
function requests.group(id)
    return db().requestGroups[id]
end

-- Returns its id
function requests.createGroup(name, characters)
    local id = db().nextGroupID
    db().nextGroupID = id + 1
    db().requestGroups[id] = { name = name, characters = characters }
    storage.changed()
    return id
end

function requests.renameGroup(id, name)
    db().requestGroups[id].name = name
    storage.changed()
end

-- { name, ... }, or {} for no one
function requests.setCharacters(id, characters)
    db().requestGroups[id].characters = characters
    storage.changed()
end

-- With every request in it
function requests.deleteGroup(id)
    for index = #db().requests, 1, -1 do
        if db().requests[index].group == id then table.remove(db().requests, index) end
    end
    db().requestGroups[id] = nil
    if requests.sessionGroup == id then requests.sessionGroup = nil end
    storage.changed()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Requests
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Every open request, oldest first: { { itemID, amount, group }, ... }
function requests.all()
    return db().requests
end

function requests.add(itemID, amount, groupID)
    table.insert(db().requests, { itemID = itemID, amount = amount, group = groupID })
    storage.changed()
end

-- From Main: into the group picked for this sitting, or a new one of its own
-- for you
function requests.ask(itemID, amount)
    local groupID = requests.sessionGroup
    if groupID == nil then
        local name = C_Item.GetItemNameByID(itemID) or ("Item " .. itemID)
        groupID = requests.createGroup(name, { storage.me })
    end
    requests.add(itemID, amount, groupID)
end

function requests.setAmount(request, amount)
    request.amount = amount
    storage.changed()
end

-- Out of the list. Its group goes with it if it was the last one there.
local function remove(index)
    local groupID = db().requests[index].group
    table.remove(db().requests, index)
    for _, request in ipairs(db().requests) do
        if request.group == groupID then return end
    end
    db().requestGroups[groupID] = nil
    if requests.sessionGroup == groupID then requests.sessionGroup = nil end
end

function requests.cancel(request)
    for index, open in ipairs(db().requests) do
        if open == request then
            remove(index)
            break
        end
    end
    storage.changed()
end

-- How many there are for it: the network's, and its characters' off the network
function requests.counted(request)
    local count = 0
    local alreadyCounted = {}
    for _, name in ipairs(S.network.linked()) do
        count = count + storage.holds(name, request.itemID)
        alreadyCounted[name] = true
    end
    for _, name in ipairs(requests.group(request.group).characters) do
        if not alreadyCounted[name] then count = count + storage.holds(name, request.itemID) end
    end
    return count
end

function requests.gathered(request)
    return requests.counted(request) >= request.amount
end

-- Where it's going: its characters hold the amount, or it's gathered when
-- it's for no one
function requests.delivered(request)
    local characters = requests.group(request.group).characters
    if #characters == 0 then return requests.gathered(request) end
    local holding = 0
    for _, name in ipairs(characters) do holding = holding + storage.holds(name, request.itemID) end
    return holding >= request.amount
end

-- What's open for one character, by item: { [itemID] = amount }
function requests.wantedBy(name)
    local wanted = {}
    for _, request in ipairs(db().requests) do
        for _, character in ipairs(requests.group(request.group).characters) do
            if character == name then
                wanted[request.itemID] = (wanted[request.itemID] or 0) + request.amount
            end
        end
    end
    return wanted
end

-- Every open request of that item for one character
function requests.cancelFor(name, itemID)
    for index = #db().requests, 1, -1 do
        local request = db().requests[index]
        if request.itemID == itemID then
            for _, character in ipairs(requests.group(request.group).characters) do
                if character == name then
                    remove(index)
                    break
                end
            end
        end
    end
    storage.changed()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Closing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Delivered requests go. Runs on every change, and says so with another
-- change when it took something away.
local function closeDelivered()
    local closed = false
    for index = #db().requests, 1, -1 do
        if requests.delivered(db().requests[index]) then
            remove(index)
            closed = true
        end
    end
    if closed then storage.changed() end
end

S.register.playerLogin(function()
    SnugUXStorageDB.requestGroups = SnugUXStorageDB.requestGroups or {}
    SnugUXStorageDB.nextGroupID = SnugUXStorageDB.nextGroupID or 1
    SnugUXStorageDB.requests = SnugUXStorageDB.requests or {}
    storage.onChange(closeDelivered)
end)
