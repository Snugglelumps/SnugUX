--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: recipes
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- The crafts each character knows, for the whole account: what the Vault's
-- Recipes tab shows (tabrecipes.lua), and what the crafting plan below crafts
-- from. A character's recipes are registered whenever one of
-- its profession windows opens, every one it knows in that profession, and
-- each one as it's learned.
--
-- You decide what counts: remove a recipe and it's kept out, even when the
-- profession is read again, until you put it back. Removed recipes are still
-- remembered, so the Recipes tab can list them to put back.
--
-- Each recipe keeps the category the profession window files it under
-- ("Armor", "Enchant Bracer"), for the Recipes tab to group by.
--
-- Crafting, as Applied Energistics does it: anything a linked crafter has a
-- recipe for can be asked for. plan() works out, for an amount, what the
-- network has, what gets crafted and by whom, and what's missing, at every
-- level. When several crafters know it, the lowest crafting priority whose
-- cooldown is ready does it; with none ready, the lowest anyway.
--
-- A recipe with a cooldown saves when the cooldown ends, as a time every
-- character shares, so the others count down to it exactly. Read when its
-- profession opens, and at login if the game will say without the window
-- open. Shown as from that character's last read.
--
-- Tradeoffs:
--   One recipe per item: the last one read.
--   A recipe that makes a random number counts its least.
--   Enchants make no item, so they aren't registered.
--   A recipe the character no longer knows stays until the data is reset.
--   A recipe loop (essences turn into each other) counts the item that would
--   close it as missing.
--
-- Saved in SnugUXStorageDB.chars[name]:
--   recipes[itemID made] = { recipeID, name, makes, profession, category,
--     reagents = { [itemID] = count }, cooldownEnds = time(), or nil }
--   removedRecipes[itemID made] = true
--   recipesReadAt[profession] = time() its recipes were last read

local storage = S.storage

local recipes = {}
S.recipes = recipes

-- [itemID made] = recipe, for one character
function recipes.of(name)
    return storage.character(name).recipes or {}
end

-- Seconds left on its cooldown, 0 when it's ready
function recipes.cooldownLeft(recipe)
    if recipe.cooldownEnds == nil then return 0 end
    return math.max(recipe.cooldownEnds - time(), 0)
end

-- The profession a recipe belongs to: the main one, not its expansion's part
local function professionOf(recipeID)
    local _, lineName, _, parentName = C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID)
    return parentName or lineName or "Other"
end

-- The profession window's own category for it, or "Other"
local function categoryOf(recipeID)
    local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
    local category = info and info.categoryID and C_TradeSkillUI.GetCategoryInfo(info.categoryID)
    return category and category.name or "Other"
end

local function cooldownEnds(recipeID)
    local seconds = C_TradeSkillUI.GetRecipeCooldown(recipeID)
    if seconds == nil or seconds <= 0 then return nil end
    return time() + seconds
end

-- Classic recipes only have plain reagents, so every slot is one
function recipes.save(recipeID)
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    if (schematic.outputItemID or 0) == 0 then return end -- enchants
    local reagents = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        reagents[slot.reagents[1].itemID] = slot.quantityRequired
    end
    local mine = storage.character(storage.me)
    mine.recipes = mine.recipes or {}
    mine.recipes[schematic.outputItemID] = {
        recipeID = recipeID, name = schematic.name, makes = schematic.quantityMin,
        profession = professionOf(recipeID), category = categoryOf(recipeID),
        reagents = reagents, cooldownEnds = cooldownEnds(recipeID),
    }
end

-- Every recipe you know in the profession window that's open. Not someone
-- else's, opened from a link in chat: those aren't yours.
local function saveOpenProfession()
    if C_TradeSkillUI.IsTradeSkillLinked() then return end
    local mine = storage.character(storage.me)
    mine.recipesReadAt = mine.recipesReadAt or {}
    for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
        if C_TradeSkillUI.GetRecipeInfo(recipeID).learned then
            recipes.save(recipeID)
            mine.recipesReadAt[professionOf(recipeID)] = time()
        end
    end
    storage.changed()
end

-- When a profession's recipes were last read on a character, or nil
function recipes.readAt(name, profession)
    local readAt = storage.character(name).recipesReadAt
    if readAt == nil then return nil end
    return readAt[profession]
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  What counts
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

function recipes.isRemoved(name, itemID)
    local removed = storage.character(name).removedRecipes
    return removed ~= nil and removed[itemID] == true
end

-- Kept out, or put back: any character can, for any crafter
function recipes.setRemoved(name, itemID, removed)
    local char = storage.character(name)
    char.removedRecipes = char.removedRecipes or {}
    if removed then char.removedRecipes[itemID] = true else char.removedRecipes[itemID] = nil end
    storage.changed()
end

-- [itemID made] = recipe, the ones that count, for one character
function recipes.active(name)
    local active = {}
    for itemID, recipe in pairs(recipes.of(name)) do
        if not recipes.isRemoved(name, itemID) then active[itemID] = recipe end
    end
    return active
end

-- Who crafts it: the lowest crafting priority with it ready, else the lowest
-- with it at all. Returns the name and the recipe, or nil.
function recipes.crafterFor(itemID)
    local first, firstRecipe
    for _, name in ipairs(S.network.withRole("crafting")) do
        local recipe = recipes.active(name)[itemID]
        if recipe and recipes.cooldownLeft(recipe) == 0 then return name, recipe end
        if recipe and first == nil then first, firstRecipe = name, recipe end
    end
    return first, firstRecipe
end

-- [itemID] = true for everything a linked crafter can make
function recipes.craftable()
    local items = {}
    for _, name in ipairs(S.network.withRole("crafting")) do
        for itemID in pairs(recipes.active(name)) do items[itemID] = true end
    end
    return items
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The plan
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Crafting count of itemID, top down: { { itemID, count, depth, use, crafts,
-- crafter, recipe, missing }, ... }, each line followed by its reagents'.
--   use      how many come from the network
--   crafts   how many times crafter crafts it
--   missing  what's left: nobody has it and nobody can craft it
-- The thing asked for is always crafted, as in Applied Energistics; its
-- reagents come from the network first. Stock used for one line isn't
-- counted again for another, and a craft's spare is used later on.
function recipes.plan(itemID, count)
    local stock = storage.networkItems()
    local lines = {}
    local making = {} -- items being worked out right now, for loops

    local function get(item, need, depth)
        local line = { itemID = item, count = need, depth = depth, use = 0, crafts = 0, missing = 0 }
        table.insert(lines, line)

        if depth > 0 then
            line.use = math.min(need, stock[item] or 0)
            stock[item] = (stock[item] or 0) - line.use
            need = need - line.use
        end
        if need == 0 then return end

        local crafter, recipe = recipes.crafterFor(item)
        if recipe == nil or making[item] then
            line.missing = need
            return
        end
        line.crafter, line.recipe = crafter, recipe
        line.crafts = math.ceil(need / recipe.makes)
        making[item] = true
        for reagentID, perCraft in pairs(recipe.reagents) do
            get(reagentID, perCraft * line.crafts, depth + 1)
        end
        making[item] = nil
        stock[item] = (stock[item] or 0) + line.crafts * recipe.makes - need -- the spare
    end

    get(itemID, count, 0)
    return lines
end

-- At login: the cooldowns the game will tell without the window open
local function readCooldowns()
    for _, recipe in pairs(recipes.of(storage.me)) do
        if C_TradeSkillUI.GetRecipeCooldown(recipe.recipeID) ~= nil then
            recipe.cooldownEnds = cooldownEnds(recipe.recipeID)
        end
    end
end

S.register.playerLogin(readCooldowns)
S.register.event("TRADE_SKILL_LIST_UPDATE", saveOpenProfession)
S.register.event("NEW_RECIPE_LEARNED", function(_, recipeID)
    recipes.save(recipeID)
    storage.changed()
end)
