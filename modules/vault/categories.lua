--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: categories
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Every item has one category: the game's item class (Consumable, Reagent,
-- Trade Goods...), or one of yours, which wins. An item is in one of yours
-- when you've put it there, or when its name has one of that category's
-- keywords in it (any case). Several go in one, between semicolons:
-- "waylaid;supply crate". Spaces around them are dropped. Putting it
-- somewhere beats any keyword; when two keywords match, the one higher in
-- your list wins. So no item is ever in two categories. Yours are made and
-- changed in the Vault's Main tab (vaultmain.lua), where an item goes in one
-- by dragging it onto the heading or from the right-click menu.
--
-- Any category, yours or the game's, can be stored on one character, set in
-- the Stowing tab (vaultstowing.lua): its items go there (routing.lua).
-- Besides requests, that's the only way an item is sent anywhere on purpose.
--
-- A category is a key: "class:7" for the game's, "custom:3" for yours. Yours
-- keep their key when renamed, so where they're stored stays put. The game's
-- are listed only when some linked character holds one of the kind.
--
-- SnugUXStorageDB.categories = {
--   yours[id] = { name, keywords = "lowercase;text", storedOn = character },
--   order = { id, ... } as listed, nextID,
--   classes[classID] = { storedOn = character }, made the first time one is stored,
--   items[itemID] = id of the one of yours you put it in }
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
        for keyword in (db().yours[id].keywords or ""):gmatch("[^;]+") do
            keyword = strtrim(keyword)
            if keyword ~= "" and name:find(keyword, 1, true) then return id end
        end
    end
end

-- "custom" or "class", and its number
local function split(key)
    local kind, number = key:match("^(%a+):(%d+)$")
    return kind, tonumber(number)
end

-- Its key: yours if you've put it in one or a keyword matches, else its class
function categories.of(itemID)
    local id = db().items[itemID] or keywordMatch(itemID)
    if id then return "custom:" .. id end
    return "class:" .. classOf(itemID)
end

function categories.isCustom(key)
    return key:find("^custom:") ~= nil
end

function categories.name(key)
    local kind, number = split(key)
    if kind == "custom" then return db().yours[number].name end
    return C_Item.GetItemClassInfo(number) or "Other"
end

function categories.keyword(key)
    local _, number = split(key)
    return db().yours[number].keywords
end

-- Kept tidy: "a ; b;" is kept as "a;b". Empty text clears it.
function categories.setKeyword(key, text)
    local keywords = {}
    for keyword in text:lower():gmatch("[^;]+") do
        keyword = strtrim(keyword)
        if keyword ~= "" then table.insert(keywords, keyword) end
    end
    local _, number = split(key)
    if #keywords > 0 then
        db().yours[number].keywords = table.concat(keywords, ";")
    else
        db().yours[number].keywords = nil
    end
    S.storage.changed()
end

-- The character it's stored on, linked or not, or nil
function categories.storedOn(key)
    local kind, number = split(key)
    if kind == "custom" then return db().yours[number].storedOn end
    local class = db().classes[number]
    if class then return class.storedOn end
    return nil
end

-- nil: stored nowhere in particular
function categories.setStoredOn(key, name)
    local kind, number = split(key)
    if kind == "custom" then
        db().yours[number].storedOn = name
    else
        db().classes[number] = db().classes[number] or {}
        db().classes[number].storedOn = name
    end
    S.storage.changed()
end

-- Where an item's category is stored, if that character is linked, or nil
function categories.storedOnFor(itemID)
    local name = categories.storedOn(categories.of(itemID))
    if name and S.network.isLinked(name) then return name end
    return nil
end

-- Yours first, as you made them, then the game's by class: { key, ... }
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

-- Where it sorts: yours first, as listed, then the game's by class
function categories.rank(key)
    local kind, number = split(key)
    if kind == "class" then return 1000 + number end
    for index, id in ipairs(db().order) do
        if id == number then return index end
    end
end

-- Into one of yours. Dropped on any of the game's: out of the one you put it
-- in, back to where it'd be anyway, keywords and all.
function categories.put(itemID, key)
    local kind, number = split(key)
    if kind == "custom" then
        db().items[itemID] = number
    else
        db().items[itemID] = nil
    end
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
    db().yours[id] = { name = name }
    table.insert(db().order, id)
    S.storage.changed()
    return "custom:" .. id
end

function categories.rename(key, name)
    local _, number = split(key)
    db().yours[number].name = name
    S.storage.changed()
end

-- Its items go back to their own classes
function categories.delete(key)
    local _, number = split(key)
    db().yours[number] = nil
    for index, listed in ipairs(db().order) do
        if listed == number then table.remove(db().order, index) end
    end
    for itemID, inID in pairs(db().items) do
        if inID == number then db().items[itemID] = nil end
    end
    S.storage.changed()
end

S.register.playerLogin(function()
    SnugUXStorageDB.categories = SnugUXStorageDB.categories or { yours = {}, order = {}, nextID = 1, classes = {}, items = {} }
end)
