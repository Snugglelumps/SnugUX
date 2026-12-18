--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Shopping list
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- Put things you want to craft on the list, and how many, and it works out how
-- to get them: what to take out of the vault, what to buy, and what to craft,
-- in order, ingredients first.
--
-- It's a strip above the chat, in four columns like the quest tracker: the
-- list, what to craft, what to buy, and what to take from the vault. It shows
-- with any profession window, at a mailbox when something comes from the
-- vault, and at the auction house when there's something to buy. /shopping
-- keeps it up.
--
--   List     Add to list, hanging under the profession window, adds the recipe
--            you're looking at. Mouse wheel over a line changes how many,
--            right-click takes it off. Hover for where it all comes from.
--   Craft    Click a line to craft that many, out of any form first. If its
--            profession isn't the one open, the first click opens it (as
--            Zygor does) and the next crafts; the window opens too late to
--            craft on the same click. In combat the strip doesn't change.
--   Buy      Shift-click a line at the auction house to search for it.
--   Vault    Asked for as soon as it's on the list, or more of it is: what
--            comes from the vault goes on your vault request by itself.
--            Asked-for lines go grey. Clicking one asks again, if it's
--            been taken off your request.
--
-- A count is how many more you want: what you had when you added it doesn't
-- count, so new ones are made, not the one in your bag. As new ones land in
-- your bags the list shrinks, and a finished item comes off it. Using some of
-- what you had lowers where it counts from.
--
-- Working it out, for each thing wanted: use what's in your bags, bank and
-- mailbox, then what the vault holds, then craft the rest if you know the recipe, which
-- asks the same of each ingredient, or buy it if you don't. Stock used for one
-- thing isn't counted again for another. Crafts round up, and a craft's spare
-- is used later on.
--
-- Recipes: the ones this character knows (recipes.lua). On Forever a
-- recipe's details read without its window open (found by CraftShuffle).
--
-- Tradeoffs:
--   Enchants make no item, so they can't go on the list.
--   Buying doesn't say auction house or vendor.
--   A recipe loop (essences turn into each other) buys the item that would
--   close it.
--   What you had of a listed item isn't used as an ingredient either.
--   Asking never takes back: fewer on the list, or one taken off, leaves its
--   request. Take it back in the Vault's request box.
--   A column longer than the strip ends in "+N more".
--
-- SnugUXShoppingDB (per character):
--   list = { { itemID, count, start } }, in the order added; start is how
--          many you had when it was added

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("shoppinglist", {
    group = "vault",
    title = "Shopping List",
    blurb = "Works out what to take from the vault, buy and craft, in a strip above the chat. /shopping",
})

local WIDTH = 660       -- about where the auction house window ends
local HEIGHT = 250
local GAP = 6           -- above the chat
local COLUMNS = 4
local COLUMN_GAP = 14
local LINE = 15
local TOP = 24          -- a column's header and its line
local ICON = 12         -- icons inside text
local GOLD = "|cffffd100"
local GREY = "|cff999999"
local GREEN = "|cff33dd33"
local BLUE = "|cff66ccff"
local INDENT = "    "   -- one level deeper in a list line's tooltip

local storage = S.storage
local db
local tracker, status
local columns = {}      -- list, craft, buy, vault: { header, lines, onClick, onEnter }
local treeOf = {}       -- [list index] = its tooltip lines, from the last draw

-- Why it's up: kept up, or the window that brought it
local pinned, crafting, atMail, atAuctions = false, false, false, false

-- [itemID made] = recipe, the ones you know (recipes.lua)
local function myRecipes()
    return S.recipes.of(storage.me)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Working it out
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- A section of the plan: counts by item, and the order they were added
local function newSection()
    return { counts = {}, order = {} }
end

local function addTo(section, itemID, count)
    if section.counts[itemID] == nil then
        section.counts[itemID] = 0
        table.insert(section.order, itemID)
    end
    section.counts[itemID] = section.counts[itemID] + count
end

-- { vault, buy, craft, steps }. Craft counts are crafts, ingredients before
-- what they make. Steps is the tree, top down: { itemID, count, depth, hand,
-- vault, crafts, buy }, each step followed by its ingredients' steps.
local function makePlan()
    local result = { vault = newSection(), buy = newSection(), craft = newSection(), steps = {} }
    local onHand = {} -- [itemID] = bags and bank not yet used, read when first needed
    -- [itemID] = the network's not yet used: your other linked characters'.
    -- Your own count as on hand.
    local inVault = storage.othersItems()
    local making = {} -- items being worked out right now

    local function get(itemID, count, depth)
        local step = { itemID = itemID, count = count, depth = depth, hand = 0, vault = 0, crafts = 0, buy = 0 }
        table.insert(result.steps, step)

        -- mail counts: what the vault sent, not yet taken out, isn't asked for again
        if onHand[itemID] == nil then
            onHand[itemID] = C_Item.GetItemCount(itemID, true) + (storage.character(storage.me).mail[itemID] or 0)
        end
        step.hand = math.min(count, onHand[itemID])
        onHand[itemID] = onHand[itemID] - step.hand
        count = count - step.hand
        if count == 0 then return end

        step.vault = math.min(count, inVault[itemID] or 0)
        if step.vault > 0 then
            inVault[itemID] = inVault[itemID] - step.vault
            addTo(result.vault, itemID, step.vault)
            count = count - step.vault
        end
        if count == 0 then return end

        -- Crafting it from something being made right now would go round in a
        -- loop (Lesser Essence from Greater, for Greater), so it's bought instead
        local recipe = myRecipes()[itemID]
        local loops = false
        if recipe then
            for reagentID in pairs(recipe.reagents) do
                if making[reagentID] then loops = true end
            end
        end
        if recipe == nil or loops then
            step.buy = count
            addTo(result.buy, itemID, count)
            return
        end
        step.crafts = math.ceil(count / recipe.makes)
        making[itemID] = true
        for reagentID, perCraft in pairs(recipe.reagents) do
            get(reagentID, perCraft * step.crafts, depth + 1)
        end
        making[itemID] = nil
        addTo(result.craft, itemID, step.crafts)
        onHand[itemID] = onHand[itemID] + step.crafts * recipe.makes - count -- the spare
    end

    -- Only what's arrived since a listed item was added counts for it
    for _, wanted in ipairs(db.list) do
        onHand[wanted.itemID] = C_Item.GetItemCount(wanted.itemID, true) - wanted.start
    end
    for _, wanted in ipairs(db.list) do
        get(wanted.itemID, wanted.count, 0)
    end
    return result
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The list
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function itemName(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if name == nil then
        C_Item.RequestLoadItemDataByID(itemID) -- GET_ITEM_INFO_RECEIVED redraws
        return "item " .. itemID
    end
    return name
end

local function iconText(itemID)
    return "|T" .. C_Item.GetItemIconByID(itemID) .. ":" .. ICON .. "|t "
end

-- "Bronze Bar x10: 4 on hand, craft 3 (Smelt Bronze)", indented by depth
local function stepLine(step)
    local parts = {}
    if step.hand > 0 then table.insert(parts, step.hand .. " on hand") end
    if step.vault > 0 then table.insert(parts, BLUE .. step.vault .. " from the vault|r") end
    if step.crafts > 0 then
        table.insert(parts, GREEN .. "craft " .. step.crafts .. " (" .. myRecipes()[step.itemID].name .. ")|r")
    end
    if step.buy > 0 then table.insert(parts, GOLD .. "buy " .. step.buy .. "|r") end
    return string.rep(INDENT, step.depth) .. iconText(step.itemID) .. itemName(step.itemID)
        .. " x" .. step.count .. GREY .. ":|r " .. table.concat(parts, ", ")
end

-- On the list, or more of it if it's there already
local function addToList(itemID, count)
    local listed = false
    for _, wanted in ipairs(db.list) do
        if wanted.itemID == itemID then
            wanted.count = wanted.count + count
            listed = true
        end
    end
    if not listed then
        table.insert(db.list, { itemID = itemID, count = count, start = C_Item.GetItemCount(itemID, true) })
    end
end

-- Finished items come off the list. Using some of what you had lowers where
-- counting starts, so it's never below what you have.
local function tidyList()
    for i = #db.list, 1, -1 do
        local wanted = db.list[i]
        local have = C_Item.GetItemCount(wanted.itemID, true)
        if have < wanted.start then wanted.start = have end
        if have - wanted.start >= wanted.count then table.remove(db.list, i) end
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The strip
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Everything the plan takes from the vault, asked for: when the list grows
local function askVault()
    local asked = storage.wants()
    local vault = makePlan().vault
    for itemID, count in pairs(vault.counts) do
        storage.want(itemID, math.max(asked[itemID] or 0, count))
    end
    storage.changed()
end

local draw -- below; the lines call it when you change the list

-- List: wheel for more or fewer, right-click to take it off
local function listClicked(line, mouseButton)
    if mouseButton ~= "RightButton" then return end
    table.remove(db.list, line.index)
    GameTooltip:Hide()
    draw()
end

local function listWheel(line, delta)
    local wanted = db.list[line.index]
    wanted.count = math.max(1, wanted.count + delta)
    if delta > 0 then askVault() end
    draw()
end

local function listTip(line)
    GameTooltip:SetOwner(line, "ANCHOR_TOP")
    GameTooltip:SetItemByID(db.list[line.index].itemID)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Where it comes from")
    for _, text in ipairs(treeOf[line.index]) do GameTooltip:AddLine(text, 1, 1, 1) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Mouse wheel: more or fewer. Right-click: off the list.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- Craft: the open profession window crafts it, or the first click opens it
local function craftClicked(line)
    local recipe = myRecipes()[line.itemID]
    local canCraft = false
    if ProfessionsFrame and ProfessionsFrame:IsShown() then
        local info = C_TradeSkillUI.GetRecipeInfo(recipe.recipeID)
        canCraft = info ~= nil and info.learned
    end
    if not canCraft then
        local skillLine, _, parentLine = C_TradeSkillUI.GetTradeSkillLineForRecipe(recipe.recipeID)
        C_TradeSkillUI.OpenTradeSkill(parentLine or skillLine)
        status:SetText("Opened the profession for " .. recipe.name .. ". Click again to craft.")
        return
    end
    status:SetText("")
    C_TradeSkillUI.CraftRecipe(recipe.recipeID, line.amount)
end

-- Buy: shift-click hands the link to the game, which the auction house searches for
local function buyClicked(line)
    local _, link = C_Item.GetItemInfo(line.itemID)
    if link then HandleModifiedItemClick(link) end
end

-- Vault: ask for it. Asking twice asks for no more.
local function vaultClicked(line)
    local asked = storage.wants()[line.itemID] or 0
    storage.want(line.itemID, math.max(asked, line.amount))
    storage.changed()
end


-- A tooltip with the item and what clicking does
local function tipWith(hint)
    return function(line)
        GameTooltip:SetOwner(line, "ANCHOR_TOP")
        GameTooltip:SetItemByID(line.itemID)
        GameTooltip:AddLine(hint, 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end
end

-- A line in a column: text that highlights, with the column's clicks
local function makeLine(column)
    local line
    if column.cancelsForm then
        -- A secure button runs /cancelform first: addons can't leave a form any
        -- other way. It acts on press or release, by the game's cast on key
        -- down setting, so it hears both; the craft waits for the release.
        line = CreateFrame("Button", nil, tracker, "SecureActionButtonTemplate")
        line:SetAttribute("type", "macro")
        line:SetAttribute("macrotext", "/cancelform")
        line:RegisterForClicks("AnyDown", "AnyUp")
        line:HookScript("OnClick", function(self, mouseButton, down)
            if not down then column.onClick(self, mouseButton) end
        end)
    else
        line = CreateFrame("Button", nil, tracker)
        line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        line:SetScript("OnClick", column.onClick)
    end
    line:SetSize(column.width, LINE)
    line:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    line:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
    line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.text:SetAllPoints()
    line.text:SetJustifyH("LEFT")
    line.text:SetWordWrap(false)
    line:SetScript("OnEnter", column.onEnter)
    line:SetScript("OnLeave", GameTooltip_Hide)
    if column.onWheel then
        line:EnableMouseWheel(true)
        line:SetScript("OnMouseWheel", column.onWheel)
    end
    return line
end

-- A column: a gold header with a thin line under it, and its lines below
local function makeColumn(index, title, onClick, onEnter, onWheel)
    local width = (WIDTH - (COLUMNS - 1) * COLUMN_GAP) / COLUMNS
    local x = (index - 1) * (width + COLUMN_GAP)
    local column = { width = width, x = x, lines = {}, onClick = onClick, onEnter = onEnter, onWheel = onWheel }
    column.header = tracker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    column.header:SetPoint("TOPLEFT", x, 0)
    column.header:SetText(title)
    local underline = tracker:CreateTexture(nil, "ARTWORK")
    underline:SetColorTexture(1, 0.82, 0, 0.35)
    underline:SetSize(width, 1)
    underline:SetPoint("TOPLEFT", x, -17)
    return column
end

-- Fills a column with its entries ({ text, itemID, amount, index }). Too many
-- end in "+N more"; none shows the empty text.
local function fillColumn(column, entries, empty)
    local fits = math.floor((HEIGHT - TOP - LINE) / LINE) -- the status line keeps the bottom
    local shown = {}
    for i = 1, math.min(#entries, fits) do shown[i] = entries[i] end
    if #entries > fits then shown[fits] = { text = GREY .. "+" .. (#entries - fits + 1) .. " more|r" } end
    if #entries == 0 then shown[1] = { text = GREY .. empty .. "|r" } end

    for i, entry in ipairs(shown) do
        local line = column.lines[i]
        if line == nil then
            line = makeLine(column)
            line:SetPoint("TOPLEFT", column.x, -TOP - (i - 1) * LINE)
            column.lines[i] = line
        end
        line.itemID, line.amount, line.index = entry.itemID, entry.amount, entry.index
        line.text:SetText(entry.text)
        line:EnableMouse(entry.itemID ~= nil)
        line:Show()
    end
    for i = #shown + 1, #column.lines do column.lines[i]:Hide() end
end

-- Shown when kept up or crafting, at a mailbox with something from the vault,
-- or at the auction house with something to buy
local function shouldShow(result)
    if pinned or crafting then return true end
    if atMail and #result.vault.order > 0 then return true end
    if atAuctions and #result.buy.order > 0 then return true end
    return false
end

function draw()
    if tracker == nil then return end
    -- The craft lines are secure, and secure buttons can't show or hide in
    -- combat; it catches up when combat ends
    if InCombatLockdown() then return end
    if not (pinned or crafting or atMail or atAuctions) then
        tracker:Hide()
        return
    end
    tidyList()
    local result = makePlan()
    tracker:SetShown(shouldShow(result))
    if not tracker:IsShown() then return end

    -- Each list item's tree, for its tooltip: its step and those under it
    local listEntries = {}
    local index = 0
    for _, step in ipairs(result.steps) do
        if step.depth == 0 then
            index = index + 1
            treeOf[index] = {}
        end
        table.insert(treeOf[index], stepLine(step))
    end
    for i, wanted in ipairs(db.list) do
        local made = C_Item.GetItemCount(wanted.itemID, true) - wanted.start
        table.insert(listEntries, { index = i, itemID = wanted.itemID,
            text = iconText(wanted.itemID) .. itemName(wanted.itemID) .. GREY .. "  " .. made .. "/" .. wanted.count .. "|r" })
    end
    fillColumn(columns.list, listEntries, "Empty. Add to list under a recipe.")

    local craftEntries = {}
    for _, itemID in ipairs(result.craft.order) do
        local crafts = result.craft.counts[itemID]
        table.insert(craftEntries, { itemID = itemID, amount = crafts,
            text = iconText(itemID) .. myRecipes()[itemID].name .. GREY .. " x" .. crafts .. "|r" })
    end
    fillColumn(columns.craft, craftEntries, "Nothing to craft")

    local buyEntries = {}
    for _, itemID in ipairs(result.buy.order) do
        local count = result.buy.counts[itemID]
        table.insert(buyEntries, { itemID = itemID, amount = count,
            text = iconText(itemID) .. itemName(itemID) .. GREY .. " x" .. count .. "|r" })
    end
    fillColumn(columns.buy, buyEntries, "Nothing to buy")

    local vaultEntries = {}
    local asked = storage.wants()
    for _, itemID in ipairs(result.vault.order) do
        local count = result.vault.counts[itemID]
        local text = iconText(itemID) .. itemName(itemID) .. GREY .. " x" .. count .. "|r"
        if (asked[itemID] or 0) >= count then text = GREY .. itemName(itemID) .. " x" .. count .. ", asked|r" end
        table.insert(vaultEntries, { itemID = itemID, amount = count, text = text })
    end
    fillColumn(columns.vault, vaultEntries, "Nothing from the vault")
end

local function makeTracker()
    tracker = CreateFrame("Frame", "SnugUXShoppingList", UIParent)
    tracker:SetSize(WIDTH, HEIGHT)
    tracker:SetPoint("BOTTOMLEFT", S.frames.leftAnchor, "TOPLEFT", 0, GAP)
    tracker:Hide()

    -- A faint dark fade, darkest at the bottom, so the text reads over the world
    local fade = tracker:CreateTexture(nil, "BACKGROUND")
    fade:SetPoint("TOPLEFT", -6, 6)
    fade:SetPoint("BOTTOMRIGHT", 6, -6)
    fade:SetTexture("Interface\Buttons\WHITE8X8")
    fade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.55), CreateColor(0, 0, 0, 0.15))

    columns.list = makeColumn(1, "Shopping list", listClicked, listTip, listWheel)
    columns.craft = makeColumn(2, "Craft, in order", craftClicked, tipWith("Click to craft this many. Leaves your form, and opens its profession first if needed."))
    columns.craft.cancelsForm = true
    columns.buy = makeColumn(3, "Buy", buyClicked, tipWith("Shift-click at the auction house to search for it."))
    columns.vault = makeColumn(4, "From the vault", vaultClicked, tipWith("Click to add it to your vault request."))

    status = tracker:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", 0, 0)
    status:SetPoint("BOTTOMRIGHT", 0, 0)
    status:SetJustifyH("LEFT")
end

-- Add to list under the profession window: the recipe you're looking at, as
-- many crafts as the box beside Create says, at least one. That box only goes
-- as high as you can craft now, so it's often 0; the wheel changes it after.
local function addSelectedRecipe()
    local page = ProfessionsFrame.CraftingPage
    local recipeID = page.SchematicForm:GetRecipeInfo().recipeID
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    if (schematic.outputItemID or 0) == 0 then return end -- enchants
    S.recipes.save(recipeID)
    local crafts = math.max(1, page.CreateMultipleInputBox:GetValue())
    addToList(schematic.outputItemID, crafts * math.max(1, schematic.quantityMin))
    askVault()
    draw()
end

-- Add to list hangs under the profession window's bottom right corner, and
-- the strip shows while the window does
local function hookProfessionWindow()
    ProfessionsFrame:HookScript("OnShow", function()
        crafting = true
        draw()
    end)
    ProfessionsFrame:HookScript("OnHide", function()
        crafting = false
        draw()
    end)

    local page = ProfessionsFrame.CraftingPage
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    button:SetSize(110, 24)
    button:SetPoint("TOPRIGHT", ProfessionsFrame, "BOTTOMRIGHT", 0, -2)
    button:SetText("Add to list")
    button:SetScript("OnClick", addSelectedRecipe)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Add to your shopping list")
        GameTooltip:AddLine("The recipe you're looking at. Mouse wheel on the list changes how many.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.playerLogin(function()
    SnugUXShoppingDB = SnugUXShoppingDB or { list = {} }
    db = SnugUXShoppingDB
    -- Anything a 0-count add left behind
    for i = #db.list, 1, -1 do
        if db.list[i].count < 1 then table.remove(db.list, i) end
    end
    -- Lists from before start was saved count from now
    for _, wanted in ipairs(db.list) do
        if wanted.start == nil then wanted.start = C_Item.GetItemCount(wanted.itemID, true) end
    end
    makeTracker()
    storage.onChange(draw)
    EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", hookProfessionWindow)
end)

-- The mailbox and auction house bring it up (the profession window: above)
S.register.event("MAIL_SHOW", function() atMail = true draw() end)
S.register.event("MAIL_CLOSED", function() atMail = false draw() end)
S.register.event("AUCTION_HOUSE_SHOW", function() atAuctions = true draw() end)
S.register.event("AUCTION_HOUSE_CLOSED", function() atAuctions = false draw() end)


S.register.event("PLAYER_REGEN_ENABLED", function() draw() end)
S.register.event("BAG_UPDATE_DELAYED", function() draw() end)
S.register.event("PLAYERBANKSLOTS_CHANGED", function() draw() end)
S.register.event("GET_ITEM_INFO_RECEIVED", function() draw() end)

SLASH_SNUGSHOPPING1 = "/shopping"
SlashCmdList.SNUGSHOPPING = function()
    pinned = not pinned
    draw()
end
