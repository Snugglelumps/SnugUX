--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: categories
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Every item has a category: Blizzard's item class (Consumable, Reagent,
-- Trade Goods...), or one of your own, which wins. An item is in one of yours
-- when you've put it there, or when its name has one of that category's
-- keywords in it (any case). Several go in one, between semicolons:
-- "waylaid;supply crate". Spaces around them are dropped. Putting it somewhere beats any keyword; when two keywords
-- match, the one higher in your list wins. Yours are
-- made and changed in the Vault's Main tab (vaultmain.lua), where an item
-- goes in one by dragging it onto the heading or from the right-click menu.
-- Main groups by them, and the Stowing tab's rules can send a whole one
-- somewhere (routes.lua, vaultstowing.lua).
--
-- A category is a key: "class:7" for Blizzard's, "custom:3" for yours. Yours
-- keep their key when renamed, so what's routed by them stays routed.
-- Blizzard's are listed only when some character holds one of the kind.
--
-- SnugUXStorageDB.categories = {
--   names[id] = your category's name, order = { id, ... } as listed,
--   items[itemID] = id you put it in, keywords[id] = lowercase text, nextID }
--
-- Tradeoff: an item whose name the game hasn't loaded yet sits in its class
-- until it has. The Vault redraws as names load.

local categories = {}
S.categories = categories

local MISCELLANEOUS = 15  -- the class for an item the game can't place

local function db()
    return SnugUXStorageDB.categories
end

local function classOf(itemID)
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
    return classID or MISCELLANEOUS
end

-- The first of yours, as listed, with a keyword in the item's name
local function keywordMatch(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if not name then return nil end
    name = name:lower()
    for _, id in ipairs(db().order) do
        for keyword in (db().keywords[id] or ""):gmatch("[^;]+") do
            keyword = strtrim(keyword)
            if keyword ~= "" and name:find(keyword, 1, true) then return id end
        end
    end
end

-- Its key: yours if you've put it in one or a keyword matches, else its class
function categories.of(itemID)
    local id = db().items[itemID] or keywordMatch(itemID)
    if id then return "custom:" .. id end
    return "class:" .. classOf(itemID)
end

function categories.keyword(key)
    return db().keywords[tonumber(key:match("%d+"))]
end

-- Kept tidy: "a ; b;" is kept as "a;b". Empty text clears it.
function categories.setKeyword(key, text)
    local keywords = {}
    for keyword in text:lower():gmatch("[^;]+") do
        keyword = strtrim(keyword)
        if keyword ~= "" then table.insert(keywords, keyword) end
    end
    db().keywords[tonumber(key:match("%d+"))] = #keywords > 0 and table.concat(keywords, ";") or nil
    S.storage.changed()
end

function categories.name(key)
    local kind, number = key:match("^(%a+):(%d+)$")
    if kind == "custom" then return db().names[tonumber(number)] end
    return C_Item.GetItemClassInfo(tonumber(number)) or "Other"
end

function categories.isCustom(key)
    return key:find("^custom:") ~= nil
end

-- Yours first, as you made them, then Blizzard's by class: { key, ... }
function categories.list()
    local keys = {}
    for _, id in ipairs(db().order) do table.insert(keys, "custom:" .. id) end
    local classes = {}
    for itemID in pairs(S.storage.networkItems()) do classes[classOf(itemID)] = true end
    local sortedClasses = {}
    for classID in pairs(classes) do table.insert(sortedClasses, classID) end
    table.sort(sortedClasses)
    for _, classID in ipairs(sortedClasses) do table.insert(keys, "class:" .. classID) end
    return keys
end

-- Where it sorts: yours first, as listed, then Blizzard's by class
function categories.rank(key)
    local kind, number = key:match("^(%a+):(%d+)$")
    number = tonumber(number)
    if kind == "class" then return 1000 + number end
    for index, id in ipairs(db().order) do
        if id == number then return index end
    end
end

-- Into one of yours. Dropped on any of Blizzard's: out of the one you put it
-- in, back to where it'd be anyway, keywords and all.
function categories.put(itemID, key)
    local kind, number = key:match("^(%a+):(%d+)$")
    db().items[itemID] = kind == "custom" and tonumber(number) or nil
    S.storage.changed()
end

-- True when you put it in one of yours, rather than a keyword did
function categories.byHand(itemID)
    return db().items[itemID] ~= nil
end

-- A new one at the end of yours. Returns its key.
function categories.create(name)
    local id = db().nextID
    db().nextID = id + 1
    db().names[id] = name
    table.insert(db().order, id)
    S.storage.changed()
    return "custom:" .. id
end

function categories.rename(key, name)
    db().names[tonumber(key:match("%d+"))] = name
    S.storage.changed()
end

-- Its items go back to their own classes, and its route goes (routes.lua)
function categories.delete(key)
    local id = tonumber(key:match("%d+"))
    db().names[id] = nil
    db().keywords[id] = nil
    SnugUXStorageDB.routes[key] = nil
    for index, listed in ipairs(db().order) do
        if listed == id then table.remove(db().order, index) end
    end
    for itemID, inID in pairs(db().items) do
        if inID == id then db().items[itemID] = nil end
    end
    S.storage.changed()
end

S.register.playerLogin(function()
    SnugUXStorageDB.categories = SnugUXStorageDB.categories or { names = {}, order = {}, items = {}, nextID = 1 }
    SnugUXStorageDB.categories.keywords = SnugUXStorageDB.categories.keywords or {}
end)
