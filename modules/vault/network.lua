--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the network
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- The network is your linked characters. Only their items are in it
-- (storagememory.lua). A character links itself for each role on its own:
-- storage from its Storage tab, crafting from its Recipes tab (vault.lua).
-- After that any character can change its settings.
--
-- Each linked character has:
--   A priority for each role it's linked for. Lower goes first, from 1. A
--   number is used once per role: stepping skips numbers already taken.
--   Linking gives the lowest free number from 99 up, unless you picked one
--   first.
--   Bags on the network: the space it lends. Any bag, bank bags too; a
--   special bag only takes what it fits.
--   Keep free: of those bags, this many slots stay empty.
--
-- The primary stower is storage priority 1, the secondary 2. The primary's
-- mailbox is where things with no stow rule are deposited, and its keep free
-- never goes under PRIMARY_MIN_KEEP_FREE: that's its working room for taking
-- mail out to send on.
--
-- Room for an item on a character: free slots in its network bags that fit
-- the item, less keep free, less one slot for each stack in its mail
-- (mail on its way is room already spoken for). Slots avail. is room, never
-- below 0.
--
-- Where an item belongs: its stow rule's character (routes.lua), else the
-- first linked character, by storage priority, with room for it.
--
-- Tradeoffs:
--   Mail counts as stacks by its item counts (40 ore is 2 stacks of 20),
--   not by how it was packed: it merges in the bags anyway.
--   Mail taken out lands in any bag, on the network or not.
--
-- Saved in each SnugUXStorageDB.chars[name] (the record it describes):
--   roles = { storage = true, crafting = true }, storagePriority,
--   craftingPriority, keepFree, networkBags[bag ID] = true,
--   professions = { name, ... }

local FIRST_UNSET = 99          -- an unset priority is the lowest free number from here up
local PRIMARY = 1               -- the primary stower's storage priority
local SECONDARY = 2             -- the secondary's
local PRIMARY_MIN_KEEP_FREE = 1 -- the primary's working room for mail
local ROLE_FIELD = { storage = "storagePriority", crafting = "craftingPriority" }

local storage = S.storage

local network = {}
S.network = network

local function chars()
    return SnugUXStorageDB.chars
end

-- role: "storage" or "crafting"
function network.hasRole(name, role)
    local char = chars()[name]
    return char ~= nil and char.roles ~= nil and char.roles[role] == true
end

-- Linked for either role
function network.isLinked(name)
    return network.hasRole(name, "storage") or network.hasRole(name, "crafting")
end

-- The characters linked for a role, by its priority: { name, ... }
function network.withRole(role)
    local field = ROLE_FIELD[role]
    local names = {}
    for name in pairs(chars()) do
        if network.hasRole(name, role) then table.insert(names, name) end
    end
    table.sort(names, function(a, b) return chars()[a][field] < chars()[b][field] end)
    return names
end

-- Everyone linked: storage by its priority, then crafters only, by theirs
function network.linked()
    local names = network.withRole("storage")
    for _, name in ipairs(network.withRole("crafting")) do
        if not network.hasRole(name, "storage") then table.insert(names, name) end
    end
    return names
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Priorities
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Whether another character linked for the role has the number
local function taken(role, number, name)
    for other, char in pairs(chars()) do
        if other ~= name and network.hasRole(other, role) and char[ROLE_FIELD[role]] == number then return true end
    end
    return false
end

-- The lowest number from FIRST_UNSET up that nobody linked has
local function unsetPriority(role, name)
    local number = FIRST_UNSET
    while taken(role, number, name) do number = number + 1 end
    return number
end

-- Its number. Before linking it can be picked on the link card; until then
-- it's what linking would give.
function network.priority(name, role)
    local number = chars()[name][ROLE_FIELD[role]]
    if number == nil or taken(role, number, name) then return unsetPriority(role, name) end
    return number
end

-- One step (-1 up, 1 down), past numbers taken. Never under 1.
function network.stepPriority(name, role, step)
    local number = network.priority(name, role) + step
    while number >= 1 and taken(role, number, name) do number = number + step end
    if number < 1 then return end
    chars()[name][ROLE_FIELD[role]] = number
    storage.changed()
end

local function holding(number)
    for name, char in pairs(chars()) do
        if network.hasRole(name, "storage") and char.storagePriority == number then return name end
    end
end

-- The storage character with priority 1, or nil
function network.primary()
    return holding(PRIMARY)
end

function network.secondary()
    return holding(SECONDARY)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Linking
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

function network.link(name, role)
    local char = chars()[name]
    char[ROLE_FIELD[role]] = network.priority(name, role)
    char.roles[role] = true
    storage.changed()
end

-- Its settings stay, for linking again. Its number can be taken meanwhile.
function network.unlink(name, role)
    chars()[name].roles[role] = nil
    storage.changed()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Space
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

function network.keepFree(name)
    local keep = chars()[name].keepFree
    if network.primary() == name then return math.max(keep, PRIMARY_MIN_KEEP_FREE) end
    return keep
end

function network.stepKeepFree(name, step)
    chars()[name].keepFree = math.max(network.keepFree(name) + step, 0)
    storage.changed()
end

function network.isOnNetwork(name, bag)
    return chars()[name].networkBags[bag] == true
end

-- Click a bag on, click it off
function network.toggleBag(name, bag)
    local bags = chars()[name].networkBags
    if bags[bag] then bags[bag] = nil else bags[bag] = true end
    storage.changed()
end

-- A plain bag fits anything, a special bag what it takes. nil: any item.
local function fits(container, itemID)
    if container.family == 0 or itemID == nil then return true end
    return bit.band(C_Item.GetItemFamily(itemID) or 0, container.family) ~= 0
end

local function used(container)
    local count = 0
    for _ in pairs(container.items) do count = count + 1 end
    return count
end

-- Slots in its network bags that fit the item (every slot with nil): how
-- many, and how many are free
function network.slots(name, itemID)
    local char = chars()[name]
    local total, free = 0, 0
    for bag in pairs(char.networkBags) do
        local container = char.containers[bag]
        if container and fits(container, itemID) then
            total = total + container.size
            free = free + container.size - used(container)
        end
    end
    return total, free
end

local function stacksInMail(name)
    local stacks = 0
    for itemID, count in pairs(chars()[name].mail) do
        stacks = stacks + math.ceil(count / (C_Item.GetItemMaxStackSizeByID(itemID) or 1))
    end
    return stacks
end

-- Free slots that fit it, less keep free, less mail on its way. Below 0
-- when more is on its way than fits.
function network.room(name, itemID)
    local _, free = network.slots(name, itemID)
    return free - network.keepFree(name) - stacksInMail(name)
end

function network.slotsAvail(name, itemID)
    return math.max(network.room(name, itemID), 0)
end

-- Its stow rule's character, else the first by storage priority with room.
-- inMailOf: the character whose mail it's in now, where its slot is already
-- counted. Nil: no room anywhere.
function network.belongsTo(itemID, inMailOf)
    local ruled = S.routes.ruleFor(itemID)
    if ruled then return ruled end
    for _, name in ipairs(network.withRole("storage")) do
        local room = network.room(name, itemID)
        if name == inMailOf then room = room + 1 end
        if room > 0 then return name end
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Professions
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The two main professions and cooking, as of its last login
local function readProfessions()
    local prof1, prof2, _, _, cooking = GetProfessions()
    local names = {}
    for _, index in ipairs({ prof1, prof2, cooking }) do
        if index then table.insert(names, (GetProfessionInfo(index))) end
    end
    chars()[storage.me].professions = names
end

function network.professions(name)
    return chars()[name].professions or {}
end

S.register.playerLogin(readProfessions)
-- Can come before login, with nobody to save it to yet
S.register.event("SKILL_LINES_CHANGED", function()
    if storage.me == nil then return end
    readProfessions()
end)
