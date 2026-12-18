--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault's Stowing tab
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Where things go: the stow rules (routes.lua), under the Vault's network
-- area (vault.lua). One list, each line with where it goes:
--   Items with a rule of their own (set from Main's right-click menu).
--   Your categories, then the game's (categories.lua).
-- "Default" is no rule: deposited to the primary, which sends it on to
-- wherever there's room (network.lua). A rule to a character who isn't
-- linked is marked, and does nothing until they are.
--
-- Only where things go: categories are made and changed in Main
-- (vaultmain.lua).

local ROW = 24
local SUBLABEL = 18
local DROPDOWN = 130
local SCROLL_BAR = 22

local storage = S.storage
local routes = S.routes
local categories = S.categories

local page, list
local rows, labels = {}, {}

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Where it goes
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Default, then each linked character by storage priority, then the one set
-- now if it isn't linked
local function whereMenu(dropdown, menu)
    local key = dropdown.key
    menu:CreateRadio("Default", function() return routes.of(key) == nil end, function() routes.clear(key) end)
    for _, name in ipairs(S.network.withRole("storage")) do
        menu:CreateRadio(name, function() return routes.of(key) == name end, function() routes.set(key, name) end)
    end
    local to = routes.of(key)
    if to and not S.network.isLinked(to) then
        menu:CreateRadio(to .. " (not linked)", function() return true end, function() end)
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The list
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function makeRow()
    local row = CreateFrame("Frame", nil, list)
    row:SetHeight(ROW)
    row:SetPoint("LEFT")
    row:SetPoint("RIGHT")
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetAtlas("auctionhouse-ui-row-highlight")
    hover:SetBlendMode("ADD")
    row.where = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
    row.where:SetWidth(DROPDOWN)
    row.where:SetPoint("RIGHT", -2, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetPoint("RIGHT", row.where, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    return row
end

-- { key, name } or { label }, top down
local function entries()
    local list = {}
    local items = routes.itemRules()
    if #items > 0 then table.insert(list, { label = "Items" }) end
    for _, itemID in ipairs(items) do
        local name = C_Item.GetItemNameByID(itemID) or ("item " .. itemID)
        table.insert(list, { key = routes.itemKey(itemID), name = "|T" .. C_Item.GetItemIconByID(itemID) .. ":14|t " .. name })
    end
    local wasCustom = nil
    for _, key in ipairs(categories.list()) do
        local custom = categories.isCustom(key)
        if custom ~= wasCustom then table.insert(list, { label = custom and "Your categories" or "The game's categories" }) end
        wasCustom = custom
        table.insert(list, { key = key, name = categories.name(key) })
    end
    return list
end

local function fillList()
    local y, used, labelsUsed = 0, 0, 0
    for _, entry in ipairs(entries()) do
        if entry.label then
            labelsUsed = labelsUsed + 1
            labels[labelsUsed] = labels[labelsUsed] or list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            local label = labels[labelsUsed]
            label:SetPoint("TOPLEFT", 4, -y - 4)
            label:SetText(entry.label)
            label:Show()
            y = y + SUBLABEL
        else
            used = used + 1
            if rows[used] == nil then
                rows[used] = makeRow()
                rows[used].where:SetupMenu(whereMenu)
            end
            local row = rows[used]
            row.where.key = entry.key
            row:SetPoint("TOP", 0, -y)
            row.name:SetText(entry.name)
            row.where:GenerateMenu()
            row:Show()
            y = y + ROW
        end
    end
    for i = used + 1, #rows do rows[i]:Hide() end
    for i = labelsUsed + 1, #labels do labels[i]:Hide() end
    list:SetHeight(math.max(1, y))
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The page
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local scrollBox

page = storage.page("Stowing", fillList)

local default = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
default:SetPoint("TOPLEFT", 4, -4)
default:SetText("Default: the primary, then wherever there's room.")

scrollBox = storage.inset(page)
scrollBox:SetPoint("TOPLEFT", 0, -20)
scrollBox:SetPoint("BOTTOMRIGHT")
local scroll = storage.scrollFrame(scrollBox)
scroll:SetPoint("TOPLEFT", 6, -6)
scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR - 2, 6)
list = CreateFrame("Frame", nil, scroll)
list:SetSize(storage.VAULT_WIDTH - SCROLL_BAR - 14, 1)
scroll:SetScrollChild(list)
