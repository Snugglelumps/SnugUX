--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: routes, where To vault mails each thing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

local storage = S.storage

-- A route is a stow rule: it sends an item, or a whole category
-- (categories.lua), to one character. Set in the Vault's Stowing tab
-- (vaultstowing.lua), or an item's from Main's right-click menu. A route to a character who isn't linked (network.lua)
-- does nothing until they're linked.
--
-- Where To vault mails an item, the first that applies:
--   1. The item's own route.
--   2. Its category's route.
--   3. The primary stower, which sends it on to where there's room
--      (storagemail.lua's Put away).
-- On the character it's going to, it stays.
--
-- SnugUXStorageDB.routes[key] = character, key "item:<itemID>" or a category's

local routes = {}
S.routes = routes

local function db()
    return SnugUXStorageDB.routes
end

function routes.itemKey(itemID)
    return "item:" .. itemID
end

-- key: an item's (routes.itemKey) or a category's
function routes.set(key, name)
    db()[key] = name
    storage.changed()
end

-- The character it's routed to, or nil
function routes.of(key)
    return db()[key]
end

-- { itemID, ... } with a rule of their own, by ID
function routes.itemRules()
    local items = {}
    for key in pairs(db()) do
        local itemID = key:match("^item:(%d+)$")
        if itemID then table.insert(items, tonumber(itemID)) end
    end
    table.sort(items)
    return items
end

function routes.clear(key)
    db()[key] = nil
    storage.changed()
end

-- Steps 1 and 2: the character its rule names, if they're linked, or nil
function routes.ruleFor(itemID)
    local to = db()[routes.itemKey(itemID)] or db()[S.categories.of(itemID)]
    if to and S.network.isLinked(to) then return to end
end

-- Where To vault mails it, or nil to keep it (or with no primary yet)
function storage.homeOf(itemID)
    local home = routes.ruleFor(itemID) or S.network.primary()
    if home == storage.me then return nil end
    return home
end

-- Where it's sent on purpose, not just deposited: Send mails it from your
-- bags without it being on To vault (bagsort.lua). Nil to keep it.
function storage.routedTo(itemID)
    local home = routes.ruleFor(itemID)
    if home == storage.me then return nil end
    return home
end

S.register.playerLogin(function()
    SnugUXStorageDB.routes = SnugUXStorageDB.routes or {}
end)
