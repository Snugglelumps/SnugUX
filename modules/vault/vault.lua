--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- The Vault: its own window. It opens mid-screen with your bags, and drags
-- anywhere by its title bar; it stays put until a reload. Shift-B opens it
-- (Bindings.xml: set once, then yours to change), and so do clicking the To
-- vault title in Sort and /vault. It closes with the bags, and on Escape.
-- The game's tabs along the bottom: Main (vaultmain.lua), Recipes, Storage
-- and Stowing (vaultstowing.lua). It opens on Main. Closing it forgets the
-- request group picked for this sitting (requests.lua).
-- A line at the top says what the tab is for.
--
-- The network area, the same on every tab but Main, which uses the room for
-- its items:
--   Stats along the top: on Storage, Spaces, Slots and Slots avail.; on
--   Recipes, Crafters and Professions.
--   A bar, First at the left, Last at the right. Each linked character's box
--   wires onto it: the tab's role first, in its priority order, the rest
--   after, their spots evenly spaced along it by that order. Each box sits
--   straight over or under its spot, on a short wire: one row above for
--   storage, one below for crafters with recipes registered (a character
--   linked for both, with recipes, is below). Boxes narrow to fit more.
--   The priority number sits on the bar by the wire.
--   A box: the role's icon and the full name (smaller type if it's long),
--   then on Storage a bar of its room, used in gold, free to use in green,
--   kept free in grey, and "N avail.", "Full", or "No space yet" with no
--   bags on the network; on Recipes its professions. Not linked for the
--   tab's role, it's dimmed. The picked one is outlined in gold.
--   Click a box to pick that character. Double-click a dimmed one to go to the
--   other tab with it picked.
--   On Storage, Optimize storage in the corner, with a count of what it
--   found (network.lua's Optimize, still to come).
--
-- Under it, the picked character (you, to start):
--   Not linked for the tab's role: the link card, with the priority to link
--   at. Storage and crafting link apart.
--   Storage, linked: its full name, "back to your character" when it's
--   someone else, its storage priority and Unlink. Keep free. Then its bags
--   and bank, each bag a box with its slot grid and used/total: used slots
--   lit, empty ones dark. Click a bag to put it on the network (edged in
--   blue, "On"; gold is for the picked character), again to take it off
--   (faded, "Off"). Empty bag-bar slots are small squares after the bags,
--   "Empty bag slot" in their tooltip.
--   Names are always shown whole, never cut to the first word.
--   Recipes, linked: its name, professions, crafting priority and Unlink.
--   Then the recipe terminal: every recipe it's registered (recipes.lua),
--   under a heading per profession, then the profession window's own
--   categories, searchable by name. A heading folds open and shut. Each line
--   says how many one craft makes, and a cooldown's time left. Hovering one
--   shows the item, then its reagents with how many the network holds.
--   Right-click a recipe to take it off the network, or a profession's
--   heading to take all of it off. Taken off, they wait under Removed at the
--   bottom, folded, where right-click puts one back.
--   Main and Stowing: their own files fill it (storage.page).
--
-- Tradeoff: more than about six characters on one side and the boxes overlap.

local WIDTH = 640
local HEIGHT = 700
local INSET_TOP = 30       -- under the title bar
local INSET = 10
local TAB_GAP = 3          -- between the tabs
local TABS_LEFT = 56       -- clear of the round portrait
local AREA_TOP = 32        -- the network area, under the tabs
local OUTLINE = 2          -- a picked box's gold edge: thick enough to draw the same at any scale
local STATS = 16
local BOX_MAX_WIDTH = 140  -- narrower when there are more to fit in a row
local BOX_GAP = 10         -- between neighbours in a row
local BOX_HEIGHT = 44      -- the name, the room bar and the avail line
local WIRE = 18            -- from a row to the bar
local BAR_EDGE = 34        -- room for First and Last at the bar's ends
local BAR_LINE = 3
local FILL_BAR = 5         -- a box's room bar
local LINE = 20            -- a row in the details
local SLOT = 8             -- a slot in a bag's grid
local SLOT_GAP = 2
local SLOT_COLUMNS = 12
local BAG_PAD = 5
local BAG_TITLE = 16
local BAG_GAP = 6
local SCROLL_BAR = 22
local RECIPE_ROW = 18
local RECIPE_ICON = 14
local SLOT_GRID = SLOT_COLUMNS * (SLOT + SLOT_GAP) - SLOT_GAP -- a bag's squares, across
local BAGS_PER_ROW = math.floor((WIDTH - SCROLL_BAR + BAG_GAP) / (2 * BAG_PAD + SLOT_GRID + BAG_GAP))
-- As wide as fills the row, so the rows sit edge to edge; squares centred in it
local BAG_WIDTH = math.floor((WIDTH - SCROLL_BAR - 4 - (BAGS_PER_ROW - 1) * BAG_GAP) / BAGS_PER_ROW)
local SLOT_LEFT = math.floor((BAG_WIDTH - SLOT_GRID) / 2)

-- Calm, flat colours, as in Applied Energistics' screens. Nothing is drawn
-- as a thin line: the game can't place 1-pixel edges the same way twice at
-- every UI scale, so boxes are told apart by fill, and lines are thick and
-- soft (storage.soften).
local GOLD = { 1, 0.82, 0 }
local NAME_FONT = { GameFontHighlightSmall:GetFont() } -- a box's name; 2 smaller when it won't fit
local PANEL = { 0.13, 0.13, 0.14 }       -- every sunken box's background
local USED_SLOT = { 0.72, 0.66, 0.5 }
local EMPTY_SLOT = { 0.05, 0.05, 0.05 }
local BAG_ON = { 0.22, 0.22, 0.24 }
local ON_NETWORK = { 0.35, 0.65, 0.95 }  -- a bag's edge when it's on: blue, since gold is "picked"
local EMPTY_EDGE = { 0.4, 0.4, 0.42 }
local EMPTY_BAG = 22                     -- an empty bag-bar slot's square
local BAG_OFF = { 0.17, 0.17, 0.18 }
local BOX = { 0.2, 0.2, 0.22 }           -- a character's box
local USED = GOLD                        -- its room bar: used,
local AVAIL = { 0.35, 0.78, 0.35 }       -- free to use,
local KEPT = { 0.5, 0.5, 0.52 }          -- and kept free
local TRACK = { 0.08, 0.08, 0.08 }
local DIM_ALPHA = 0.4
local OFF_ALPHA = 0.55     -- a bag that isn't on the network

local storage = S.storage
storage.VAULT_WIDTH = WIDTH -- Main's grid and Stowing's list fit to it

-- Drawn where it falls, blurred over the pixels it straddles, rather than
-- snapped to whole pixels, which moves edges a pixel this way or that
-- depending on the scale. A texture, or every texture of a frame.
function storage.soften(region)
    if region:IsObjectType("Texture") then
        region:SetSnapToPixelGrid(false)
        region:SetTexelSnappingBias(0)
        return
    end
    for _, child in ipairs({ region:GetRegions() }) do
        if child:IsObjectType("Texture") then storage.soften(child) end
    end
end

-- An edge round a frame, OUTLINE thick and soft, gold unless given a colour.
-- Returns something to :Show() and :Hide().
function storage.outline(frame, color)
    color = color or GOLD
    local edges = {}
    local function edge(a, b, width, height)
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(color[1], color[2], color[3], 0.9)
        texture:SetPoint(a)
        texture:SetPoint(b)
        if width then texture:SetWidth(width) else texture:SetHeight(height) end
        storage.soften(texture)
        table.insert(edges, texture)
    end
    edge("TOPLEFT", "TOPRIGHT", nil, OUTLINE)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, OUTLINE)
    edge("TOPLEFT", "BOTTOMLEFT", OUTLINE)
    edge("TOPRIGHT", "BOTTOMRIGHT", OUTLINE)
    return {
        Show = function() for _, texture in ipairs(edges) do texture:Show() end end,
        Hide = function() for _, texture in ipairs(edges) do texture:Hide() end end,
        SetShown = function(_, shown) for _, texture in ipairs(edges) do texture:SetShown(shown) end end,
    }
end

-- A scroll frame whose bar shows only when there's something to scroll.
-- The wheel scrolls it either way.
function storage.scrollFrame(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local function showBar()
        scroll.ScrollBar:SetShown(scroll:GetVerticalScrollRange() > 0.5)
    end
    scroll:HookScript("OnScrollRangeChanged", showBar)
    showBar()
    return scroll
end

-- A flat fill behind a frame, soft-edged
function storage.backing(frame)
    local fill = frame:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    storage.soften(fill)
    return fill
end

-- A sunken box, flat: the game's inset, its marble swapped for one colour.
-- Every tab's boxes use it.
function storage.inset(parent)
    local box = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    box.Bg:SetColorTexture(PANEL[1], PANEL[2], PANEL[3], 1)
    return box
end
local network = S.network

local TABS = { "Main", "Recipes", "Storage", "Stowing" }
local SUBTITLE = {
    Main = "Everything on the network, and everything it can craft",
    Recipes = "What your crafters can make",
    Storage = "Who keeps what, and how much room they have",
    Stowing = "Which category goes to whom",
}
local ROLE = { Recipes = "crafting", Storage = "storage" } -- the tabs with a priority
local OTHER_TAB = { Recipes = "Storage", Storage = "Recipes" }

local tab = "Main"
local picked             -- the character shown under the network; nil is you

local function pickedName()
    return picked or storage.me
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The window
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local window = CreateFrame("Frame", "SnugUXVault", UIParent, "PortraitFrameFlatTemplate")
window:SetSize(WIDTH + 2 * INSET, HEIGHT + INSET_TOP + INSET)
window:SetPoint("CENTER")
window:SetFrameStrata("MEDIUM")
window:SetToplevel(true)
window:EnableMouse(true)
window:SetMovable(true)
window:SetClampedToScreen(true)
window:RegisterForDrag("LeftButton")
window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", window.StopMovingOrSizing)
window:Hide()
window:SetPortraitToAsset("Interface\\Icons\\INV_Box_02")
window:SetTitle("Vault")
table.insert(UISpecialFrames, "SnugUXVault")
storage.vaultWindow = window -- the craft preview opens over it (vaultcraft.lua)
S.bags.window:HookScript("OnHide", function() window:Hide() end)

local content = CreateFrame("Frame", nil, window)
content:SetPoint("TOPLEFT", INSET, -INSET_TOP)
content:SetPoint("BOTTOMRIGHT", -INSET, INSET)

local draw -- below; everything that changes something calls it

-- The game's own tabs, along the top, sitting on the network area. Hover
-- one for what it's for. Its top-tab look where the client has it, else
-- the older one.
local TAB_TEMPLATE = C_XMLUtil.GetTemplateInfo("PanelTopTabButtonTemplate") and "PanelTopTabButtonTemplate" or "TabButtonTemplate"
local tabButtons = {}
for i, name in ipairs(TABS) do
    local button = CreateFrame("Button", "SnugUXVaultTab" .. i, content, TAB_TEMPLATE)
    button:SetText(name)
    PanelTemplates_TabResize(button, 0)
    if i == 1 then
        button:SetPoint("BOTTOMLEFT", content, "TOPLEFT", TABS_LEFT, -AREA_TOP)
    else
        button:SetPoint("BOTTOMLEFT", tabButtons[i - 1], "BOTTOMRIGHT", TAB_GAP, 0)
    end
    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(name)
        GameTooltip:AddLine(SUBTITLE[name], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", GameTooltip_Hide)
    button:SetScript("OnClick", function()
        tab = name
        -- Someone without this tab's role can't be picked on it
        if ROLE[tab] and picked and not network.hasRole(picked, ROLE[tab]) then picked = nil end
        draw()
    end)
    tabButtons[i] = button
end
window.Tabs = tabButtons
PanelTemplates_SetNumTabs(window, #TABS)


--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The network area
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local area = storage.inset(content)
area:SetPoint("TOPLEFT", 0, -AREA_TOP)
area:SetPoint("TOPRIGHT", 0, -AREA_TOP)

local stats = area:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
stats:SetPoint("TOP", 0, -6)

-- Rows down the area: far above, near above, the bar, near below, far below
local ABOVE = STATS + 10
local BAR_Y = ABOVE + BOX_HEIGHT + WIRE
local BELOW = BAR_Y + BAR_LINE + WIRE
area:SetHeight(BELOW + BOX_HEIGHT + 34) -- and Optimize storage under the row

local bar = area:CreateTexture(nil, "ARTWORK")
bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.6)
bar:SetPoint("TOPLEFT", BAR_EDGE, -BAR_Y)
bar:SetPoint("TOPRIGHT", -BAR_EDGE, -BAR_Y)
bar:SetHeight(BAR_LINE)
storage.soften(bar)

local first = area:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
first:SetPoint("RIGHT", bar, "LEFT", -4, 0)
first:SetText("First")
local last = area:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
last:SetPoint("LEFT", bar, "RIGHT", 4, 0)
last:SetText("Last")

local empty = area:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
empty:SetPoint("TOP", bar, "BOTTOM", 0, -10)
empty:SetText("Nobody's linked yet")

-- Optimize storage, bottom right, on Storage. Its count shows what it found.
local optimize = CreateFrame("Button", nil, area, "UIPanelButtonTemplate")
optimize:SetSize(120, 20)
optimize:SetPoint("BOTTOMRIGHT", -6, 6)
optimize:SetText("Optimize storage")
optimize:Disable()
optimize:SetMotionScriptsWhileDisabled(true)
optimize:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Optimize storage")
    GameTooltip:AddLine("Not built yet.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
optimize:SetScript("OnLeave", GameTooltip_Hide)
local badge = optimize:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
badge:SetPoint("CENTER", optimize, "TOPRIGHT", -2, -2)
local suggestions = 0 -- what Optimize found; it isn't built yet

local boxes = {}

local function makeBox()
    local box = CreateFrame("Button", nil, area)
    box:SetHeight(BOX_HEIGHT)
    box:SetFrameLevel(area:GetFrameLevel() + 5)
    box.bg = storage.backing(box)
    box.bg:SetColorTexture(BOX[1], BOX[2], BOX[3], 1)
    box.outline = storage.outline(box)
    box.icon = box:CreateTexture(nil, "ARTWORK")
    box.icon:SetSize(12, 12)
    box.icon:SetPoint("TOPLEFT", 5, -5)
    box.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    box.name = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.name:SetPoint("LEFT", box.icon, "RIGHT", 4, 0)
    box.name:SetFont(NAME_FONT[1], NAME_FONT[2], NAME_FONT[3])
    box.name:SetPoint("RIGHT", -5, 0)
    box.name:SetJustifyH("LEFT")
    box.name:SetWordWrap(false)
    box.track = box:CreateTexture(nil, "ARTWORK")
    box.track:SetColorTexture(TRACK[1], TRACK[2], TRACK[3], 1)
    box.track:SetPoint("TOPLEFT", 5, -22)
    box.track:SetPoint("TOPRIGHT", -5, -22)
    box.track:SetHeight(FILL_BAR)
    storage.soften(box.track)
    -- Used, free to use, kept free, left to right
    box.parts = {}
    for i, color in ipairs({ USED, AVAIL, KEPT }) do
        local part = box:CreateTexture(nil, "ARTWORK", nil, 1)
        part:SetColorTexture(color[1], color[2], color[3], 1)
        part:SetHeight(FILL_BAR)
        storage.soften(part)
        box.parts[i] = part
    end
    box.note = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.note:SetPoint("BOTTOMLEFT", 5, 5)
    box.note:SetPoint("BOTTOMRIGHT", -5, 5)
    box.note:SetJustifyH("LEFT")
    box.note:SetWordWrap(false)
    box.wire = area:CreateTexture(nil, "ARTWORK")
    box.wire:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
    box.wire:SetWidth(2)
    storage.soften(box.wire)
    -- Where the wire meets the bar
    box.node = area:CreateTexture(nil, "OVERLAY")
    box.node:SetSize(8, 8)
    box.node:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    box.node:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    storage.soften(box.node)
    box.number = area:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    box:SetScript("OnEnter", function(self)
        if self.room == nil then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.who)
        GameTooltip:AddDoubleLine("Used", self.room.used, USED[1], USED[2], USED[3], 1, 1, 1)
        GameTooltip:AddDoubleLine("Free to use", self.room.avail, AVAIL[1], AVAIL[2], AVAIL[3], 1, 1, 1)
        GameTooltip:AddDoubleLine("Kept free", self.room.kept, KEPT[1], KEPT[2], KEPT[3], 1, 1, 1)
        GameTooltip:AddDoubleLine("Slots on the network", self.room.total, 0.6, 0.6, 0.6, 1, 1, 1)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", GameTooltip_Hide)
    box:SetScript("OnClick", function(self)
        if self.dimmed then return end
        picked = self.who
        draw()
    end)
    box:SetScript("OnDoubleClick", function(self)
        if not self.dimmed then return end
        tab = OTHER_TAB[tab]
        picked = self.who
        draw()
    end)
    return box
end

-- Fill bar and "N avail." on Storage, professions on Recipes
-- The bar under a name, on Storage: used, free to use, kept free
local function fillRoom(box, name)
    local total, free = network.slots(name)
    local kept = math.min(network.keepFree(name), free)
    local avail = network.slotsAvail(name)
    box.room = { total = total, used = total - kept - avail, avail = avail, kept = kept }
    local length, x = box:GetWidth() - 10, 0
    for i, count in ipairs({ box.room.used, avail, kept }) do
        local width = total > 0 and length * count / total or 0
        local part = box.parts[i]
        part:ClearAllPoints()
        part:SetPoint("LEFT", box.track, "LEFT", x, 0)
        part:SetWidth(math.max(width, 0.1))
        part:SetShown(width >= 0.5)
        x = x + width
    end
    if total == 0 then
        box.note:SetText("No space yet")
    elseif avail == 0 then
        box.note:SetText("Full")
    else
        box.note:SetText(avail .. " avail.")
    end
end

-- Its role's icon: the tab's, if it has it, else what it's linked as
local function roleIcon(name)
    local role = ROLE[tab]
    if role == nil or not network.hasRole(name, role) then
        role = network.hasRole(name, "storage") and "storage" or "crafting"
    end
    return role == "storage" and "Interface\\Icons\\INV_Box_02" or "Interface\\Icons\\Trade_BlackSmithing"
end

-- Its name and role, then on Storage its room, on Recipes its professions.
-- The one shown under the network is outlined in gold.
local function fillBox(box, name)
    box.name:SetFont(NAME_FONT[1], NAME_FONT[2], NAME_FONT[3])
    box.name:SetText(name)
    if box.name:IsTruncated() then box.name:SetFont(NAME_FONT[1], NAME_FONT[2] - 2, NAME_FONT[3]) end
    box.icon:SetTexture(roleIcon(name))
    local storageTab = tab == "Storage"
    box.track:SetShown(storageTab)
    box.room = nil
    for _, part in ipairs(box.parts) do part:SetShown(false) end
    if storageTab then
        fillRoom(box, name)
    else
        box.note:SetText(table.concat(network.professions(name), ", "))
    end
    box.outline:SetShown(name == pickedName())
end

-- Where along the bar the i-th of n sits: evenly spaced, by order
local function barX(i, n)
    return BAR_EDGE + (WIDTH - 2 * BAR_EDGE) * (i - 0.5) / n
end

-- As wide as fits n to a row, up to BOX_MAX_WIDTH
local function boxWidth(n)
    return math.min(BOX_MAX_WIDTH, math.floor((WIDTH - 2 * BAR_EDGE) / n) - BOX_GAP)
end

-- Below the bar: crafters with recipes registered
local function isBelow(name)
    return network.hasRole(name, "crafting") and next(S.recipes.of(name)) ~= nil
end

-- The tab's role first, by its priority, then everyone else linked
local function barOrder(role)
    if role == nil then return network.linked() end
    local names = network.withRole(role)
    for _, name in ipairs(network.linked()) do
        if not network.hasRole(name, role) then table.insert(names, name) end
    end
    return names
end

local function drawNetwork()
    local role = ROLE[tab]
    local order = barOrder(role)
    local width = boxWidth(#order)
    for i, name in ipairs(order) do
        boxes[i] = boxes[i] or makeBox()
        local box = boxes[i]
        box.who = name
        box.dimmed = role ~= nil and not network.hasRole(name, role)
        box:SetAlpha(box.dimmed and DIM_ALPHA or 1)
        box:SetWidth(width)
        fillBox(box, name)

        local x = barX(i, #order)
        local below = isBelow(name)
        local y, wireTop, wireBottom
        if below then
            y = BELOW
            wireTop, wireBottom = BAR_Y + BAR_LINE, y
        else
            y = ABOVE
            wireTop, wireBottom = y + BOX_HEIGHT, BAR_Y
        end
        box:ClearAllPoints()
        box:SetPoint("TOP", area, "TOPLEFT", x, -y)
        box.wire:ClearAllPoints()
        box.wire:SetPoint("TOP", area, "TOPLEFT", x, -wireTop)
        box.wire:SetHeight(wireBottom - wireTop)
        box.node:ClearAllPoints()
        box.node:SetPoint("CENTER", area, "TOPLEFT", x, -(BAR_Y + BAR_LINE / 2))
        box.node:Show()
        box.number:ClearAllPoints()
        if below then
            box.number:SetPoint("TOPLEFT", area, "TOPLEFT", x + 6, -(BAR_Y + BAR_LINE + 2))
        else
            box.number:SetPoint("BOTTOMLEFT", area, "TOPLEFT", x + 6, -BAR_Y + 2)
        end
        if role ~= nil and network.hasRole(name, role) then
            box.number:SetText(network.priority(name, role))
        else
            box.number:SetText("")
        end
        box:Show()
        box.wire:Show()
        box.number:Show()
    end
    for i = #order + 1, #boxes do
        boxes[i]:Hide()
        boxes[i].wire:Hide()
        boxes[i].node:Hide()
        boxes[i].number:Hide()
    end
    empty:SetShown(#order == 0)
    optimize:SetShown(tab == "Storage")
    badge:SetText(suggestions > 0 and suggestions or "")
end

local function drawStats()
    if tab == "Storage" then
        local spaces, slots, avail = 0, 0, 0
        for _, name in ipairs(network.withRole("storage")) do
            for _ in pairs(storage.character(name).networkBags) do spaces = spaces + 1 end
            slots = slots + network.slots(name)
            avail = avail + network.slotsAvail(name)
        end
        stats:SetText(("Spaces %d    Slots %d    Slots avail. %d"):format(spaces, slots, avail))
    elseif tab == "Recipes" then
        local crafters, professions = 0, {}
        for _, name in ipairs(network.withRole("crafting")) do
            crafters = crafters + 1
            for _, profession in ipairs(network.professions(name)) do professions[profession] = true end
        end
        local count = 0
        for _ in pairs(professions) do count = count + 1 end
        stats:SetText(("Crafters %d    Professions %d"):format(crafters, count))
    else
        stats:SetText("")
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Pieces for the details
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Under the network area; on Main, where the network area would be
local details = CreateFrame("Frame", nil, content)
details:SetPoint("BOTTOMRIGHT")

local function placeDetails()
    details:SetPoint("TOPLEFT", 0, -AREA_TOP)
    if area:IsShown() then details:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 0, -8) end
end

local function makeText(parent, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH("LEFT")
    return text
end

local function makeLink(parent, text, onClick)
    local link = CreateFrame("Button", nil, parent)
    link:SetNormalFontObject("GameFontNormalSmall")
    link:SetHighlightFontObject("GameFontHighlightSmall")
    link:SetText(text)
    link:SetSize(link:GetFontString():GetStringWidth() + 2, 16)
    link:SetScript("OnClick", onClick)
    return link
end

-- "Label  [-] 12 [+]". onStep(-1 or 1).
local function makeStepper(parent, label, onStep)
    local stepper = CreateFrame("Frame", nil, parent)
    stepper:SetSize(200, LINE)
    stepper.label = makeText(stepper, "GameFontNormalSmall")
    stepper.label:SetPoint("LEFT")
    stepper.label:SetText(label)
    local minus = CreateFrame("Button", nil, stepper, "UIPanelButtonTemplate")
    minus:SetSize(20, 18)
    minus:SetText("-")
    minus:SetPoint("LEFT", stepper.label, "RIGHT", 6, 0)
    minus:SetScript("OnClick", function() onStep(-1) end)
    stepper.value = stepper:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    stepper.value:SetWidth(30)
    stepper.value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    local plus = CreateFrame("Button", nil, stepper, "UIPanelButtonTemplate")
    plus:SetSize(20, 18)
    plus:SetText("+")
    plus:SetPoint("LEFT", stepper.value, "RIGHT", 2, 0)
    plus:SetScript("OnClick", function() onStep(1) end)
    return stepper
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The link card, for the tab's role
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local card = storage.inset(details)
card:SetPoint("TOPLEFT")
card:SetPoint("TOPRIGHT")
card:SetHeight(110)

local cardName = makeText(card, "GameFontNormal")
cardName:SetPoint("TOPLEFT", 12, -12)
local cardText = makeText(card, "GameFontHighlightSmall")
cardText:SetPoint("TOPLEFT", cardName, "BOTTOMLEFT", 0, -4)

local cardPriority = makeStepper(card, "Priority", function(step)
    network.stepPriority(storage.me, ROLE[tab], step)
end)
cardPriority:SetPoint("TOPLEFT", cardText, "BOTTOMLEFT", 0, -8)

local linkButton = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
linkButton:SetSize(150, 22)
linkButton:SetPoint("BOTTOMRIGHT", -10, 10)
linkButton:SetScript("OnClick", function() network.link(storage.me, ROLE[tab]) end)

local CARD = {
    storage = { text = "Not on the network for storage.", priority = "Storage priority", button = "Link to network" },
    crafting = { text = "Not on the network as a crafter.", priority = "Crafting priority", button = "Link as crafter" },
}

local function drawCard()
    local words = CARD[ROLE[tab]]
    cardName:SetText(storage.me)
    cardText:SetText(words.text)
    cardPriority.label:SetText(words.priority)
    cardPriority.value:SetText(network.priority(storage.me, ROLE[tab]))
    linkButton:SetText(words.button)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: a linked character
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local linked = CreateFrame("Frame", nil, details)
linked:SetAllPoints()

local linkedName = makeText(linked, "GameFontNormal")
linkedName:SetPoint("TOPLEFT", 2, -2)

local backLink = makeLink(linked, "\194\171 back to your character", function()
    picked = nil
    draw()
end)
backLink:SetPoint("TOPRIGHT", -2, -2)

local unlinkLink = makeLink(linked, "Unlink", function()
    network.unlink(storage.me, "storage")
end)
unlinkLink:SetPoint("TOPRIGHT", -2, -2)

local storagePriority = makeStepper(linked, "Storage priority", function(step)
    network.stepPriority(pickedName(), "storage", step)
end)
storagePriority:SetPoint("TOPLEFT", linkedName, "BOTTOMLEFT", 0, -6)

local keepFree = makeStepper(linked, "Keep free", function(step)
    network.stepKeepFree(pickedName(), step)
end)
keepFree:SetPoint("TOPLEFT", storagePriority, "BOTTOMLEFT", 0, -2)

local availText = makeText(linked, "GameFontHighlightSmall")
availText:SetPoint("RIGHT", linked, "RIGHT", -4, 0)
availText:SetPoint("TOP", keepFree, "TOP", 0, -4)

local scroll = storage.scrollFrame(linked)
scroll:SetPoint("TOPLEFT", keepFree, "BOTTOMLEFT", 0, -8)
scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR, 0)
local inventory = CreateFrame("Frame", nil, scroll)
inventory:SetSize(WIDTH - SCROLL_BAR, 1)
scroll:SetScrollChild(inventory)

local bagBoxes = {}
local emptyBags = {}
local headings = {}

local function makeBagBox()
    local box = CreateFrame("Button", nil, inventory)
    box.bg = storage.backing(box)
    box.outline = storage.outline(box, ON_NETWORK)
    box.icon = box:CreateTexture(nil, "ARTWORK")
    box.icon:SetSize(12, 12)
    box.icon:SetPoint("TOPLEFT", BAG_PAD, -3)
    box.state = makeText(box, "GameFontHighlightSmall")
    box.state:SetPoint("TOPRIGHT", -BAG_PAD, -3)
    box.title = makeText(box, "GameFontHighlightSmall")
    box.title:SetPoint("TOPLEFT", BAG_PAD + 16, -3)
    box.title:SetPoint("RIGHT", box.state, "LEFT", -4, 0)
    box.title:SetWordWrap(false)
    box.slots = {}
    box:SetScript("OnClick", function(self)
        if self.size == 0 then return end
        network.toggleBag(pickedName(), self.bag)
    end)
    return box
end

local function bagName(bag, container)
    if container.bagItemID then return C_Item.GetItemNameByID(container.bagItemID) or "Bag" end
    if bag == Enum.BagIndex.Backpack then return "Backpack" end
    if bag == storage.bankBags()[1] then return "Bank" end
    return "Bank bag"
end

local function bagIcon(bag, container)
    if container.bagItemID then return C_Item.GetItemIconByID(container.bagItemID) end
    if bag == Enum.BagIndex.Backpack then return "Interface\\Buttons\\Button-Backpack-Up" end
    return "Interface\\Icons\\INV_Misc_Bag_08"
end

local function usedSlots(container)
    local count = 0
    for _ in pairs(container.items) do count = count + 1 end
    return count
end


-- A bag's box: its name and used/total, On or Off, then a square for each
-- slot, lit where something is
local function fillBagBox(box, bag, container, onNetwork)
    box.bag, box.size = bag, container.size
    box.icon:Show()
    box.icon:SetTexture(bagIcon(bag, container))
    box.title:SetText(bagName(bag, container) .. "  |cff8a8a8a" .. usedSlots(container) .. "/" .. container.size .. "|r")
    for slot = 1, math.max(container.size, #box.slots) do
        if slot <= container.size then
            if box.slots[slot] == nil then
                box.slots[slot] = box:CreateTexture(nil, "ARTWORK")
                storage.soften(box.slots[slot])
            end
            local square = box.slots[slot]
            local row, column = math.floor((slot - 1) / SLOT_COLUMNS), (slot - 1) % SLOT_COLUMNS
            square:SetSize(SLOT, SLOT)
            square:SetPoint("TOPLEFT", SLOT_LEFT + column * (SLOT + SLOT_GAP), -BAG_TITLE - row * (SLOT + SLOT_GAP))
            if container.items[slot] then
                square:SetColorTexture(USED_SLOT[1], USED_SLOT[2], USED_SLOT[3], 1)
            else
                square:SetColorTexture(EMPTY_SLOT[1], EMPTY_SLOT[2], EMPTY_SLOT[3], 1)
            end
            square:Show()
        else
            box.slots[slot]:Hide()
        end
    end
    local rows = math.max(1, math.ceil(container.size / SLOT_COLUMNS))
    box:SetSize(BAG_WIDTH, BAG_TITLE + rows * (SLOT + SLOT_GAP) + BAG_PAD)
    if onNetwork then
        box.bg:SetColorTexture(BAG_ON[1], BAG_ON[2], BAG_ON[3], 1)
        box.outline:Show()
        box.state:SetText("|cff59a6f2On|r")
        box:SetAlpha(1)
    else
        box.bg:SetColorTexture(BAG_OFF[1], BAG_OFF[2], BAG_OFF[3], 1)
        box.outline:Hide()
        box.state:SetText("|cff8a8a8aOff|r")
        box:SetAlpha(OFF_ALPHA)
    end
end

-- Bags and Bank, each a heading over its bags, as many to a row as fit
-- An empty bag-bar slot: a small outlined square, named in its tooltip
local function makeEmptyBag()
    local square = CreateFrame("Frame", nil, inventory)
    square:SetSize(EMPTY_BAG, EMPTY_BAG)
    storage.backing(square):SetColorTexture(1, 1, 1, 0.04)
    storage.outline(square, EMPTY_EDGE)
    square:EnableMouse(true)
    square:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Empty bag slot")
        GameTooltip:Show()
    end)
    square:SetScript("OnLeave", GameTooltip_Hide)
    return square
end

-- Bags and Bank, each a heading over its bags, as many to a row as fit,
-- then its empty bag slots as small squares at the end
local function drawInventory(name)
    local containers = storage.character(name).containers
    local carried = {}
    for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do table.insert(carried, bag) end
    local groups = { { title = "Bags", bags = carried }, { title = "Bank", bags = storage.bankBags() } }
    local rowWidth = BAGS_PER_ROW * (BAG_WIDTH + BAG_GAP) - BAG_GAP

    local y, used, emptyUsed = 0, 0, 0
    for i, group in ipairs(groups) do
        headings[i] = headings[i] or makeText(inventory, "GameFontNormalSmall")
        headings[i]:SetPoint("TOPLEFT", 2, -y)
        headings[i]:SetText(group.title)
        y = y + LINE - 4
        local column, rowHeight, any, empties = 0, 0, false, 0
        for _, bag in ipairs(group.bags) do
            local container = containers[bag]
            if container then any = true end
            if container and container.size == 0 then empties = empties + 1 end
            if container and container.size > 0 then
                used = used + 1
                bagBoxes[used] = bagBoxes[used] or makeBagBox()
                local box = bagBoxes[used]
                fillBagBox(box, bag, container, network.isOnNetwork(name, bag))
                box:ClearAllPoints()
                box:SetPoint("TOPLEFT", column * (BAG_WIDTH + BAG_GAP), -y)
                box:Show()
                rowHeight = math.max(rowHeight, box:GetHeight())
                column = column + 1
                if column == BAGS_PER_ROW then
                    column, y, rowHeight = 0, y + rowHeight + BAG_GAP, 0
                end
            end
        end
        local x = column * (BAG_WIDTH + BAG_GAP)
        for _ = 1, empties do
            if x + EMPTY_BAG > rowWidth then
                x, y, rowHeight = 0, y + rowHeight + BAG_GAP, 0
            end
            emptyUsed = emptyUsed + 1
            emptyBags[emptyUsed] = emptyBags[emptyUsed] or makeEmptyBag()
            emptyBags[emptyUsed]:SetPoint("TOPLEFT", x, -y)
            emptyBags[emptyUsed]:Show()
            rowHeight = math.max(rowHeight, EMPTY_BAG)
            x = x + EMPTY_BAG + BAG_GAP
        end
        if rowHeight > 0 then y = y + rowHeight + BAG_GAP end
        if not any then
            headings[i]:SetText(group.title .. "  |cff8a8a8aVisit the " .. group.title:lower() .. " on " .. name .. " to see it.|r")
        end
        y = y + BAG_GAP
    end
    for i = used + 1, #bagBoxes do bagBoxes[i]:Hide() end
    for i = emptyUsed + 1, #emptyBags do emptyBags[i]:Hide() end
    inventory:SetHeight(math.max(1, y))
end

local function drawLinked()
    local name = pickedName()
    local you = name == storage.me
    linkedName:SetText(name)
    backLink:SetShown(not you)
    unlinkLink:SetShown(you)
    storagePriority.value:SetText(network.priority(name, "storage"))
    keepFree.value:SetText(network.keepFree(name))
    availText:SetText(network.slotsAvail(name) .. " avail.")
    drawInventory(name)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Recipes, and the tabs that are the Vault for now
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local recipes = CreateFrame("Frame", nil, details)
recipes:SetAllPoints()
local recipesName = makeText(recipes, "GameFontNormal")
recipesName:SetPoint("TOPLEFT", 2, -2)
local recipesProfessions = makeText(recipes, "GameFontHighlightSmall")
recipesProfessions:SetPoint("TOPLEFT", recipesName, "BOTTOMLEFT", 0, -4)
local craftingPriority = makeStepper(recipes, "Crafting priority", function(step)
    network.stepPriority(pickedName(), "crafting", step)
end)
craftingPriority:SetPoint("TOPLEFT", recipesProfessions, "BOTTOMLEFT", 0, -6)
local recipesBack = makeLink(recipes, "\194\171 back to your character", function()
    picked = nil
    draw()
end)
recipesBack:SetPoint("TOPRIGHT", -2, -2)
local recipesUnlink = makeLink(recipes, "Unlink", function()
    network.unlink(storage.me, "crafting")
end)
recipesUnlink:SetPoint("TOPRIGHT", -2, -2)
local recipeSearch = CreateFrame("EditBox", nil, recipes, "SearchBoxTemplate")
recipeSearch:SetSize(180, 20)
recipeSearch:SetPoint("TOPLEFT", craftingPriority, "BOTTOMLEFT", 6, -6)
recipeSearch:HookScript("OnTextChanged", function() draw() end)
recipeSearch:SetScript("OnEnterPressed", EditBox_ClearFocus)

local recipeCount = makeText(recipes, "GameFontDisableSmall")
recipeCount:SetPoint("LEFT", recipeSearch, "RIGHT", 10, 0)

local recipeBox = storage.inset(recipes)
recipeBox:SetPoint("TOPLEFT", recipeSearch, "BOTTOMLEFT", -6, -6)
recipeBox:SetPoint("BOTTOMRIGHT")
local recipeScroll = storage.scrollFrame(recipeBox)
recipeScroll:SetPoint("TOPLEFT", 6, -6)
recipeScroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR - 2, 6)
local recipeList = CreateFrame("Frame", nil, recipeScroll)
recipeList:SetSize(WIDTH - SCROLL_BAR - 14, 1)
recipeScroll:SetScrollChild(recipeList)
local noRecipes = makeText(recipeBox, "GameFontDisable")
noRecipes:SetPoint("CENTER")

local recipeRows = {}
local folded = { removed = true } -- [profession, or "removed"] = true: shut

-- Its item, then each reagent with how many the network holds
local function showRecipe(row)
    if row.kind ~= "recipe" then return end
    local recipe = row.recipe
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.itemID)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Reagents, and what the network holds", 1, 0.82, 0)
    local held = storage.networkItems()
    for reagentID, count in pairs(recipe.reagents) do
        local reagent = C_Item.GetItemNameByID(reagentID) or ("item " .. reagentID)
        GameTooltip:AddDoubleLine(count .. " " .. reagent, held[reagentID] or 0, 1, 1, 1, 0.6, 0.6, 0.6)
    end
    if S.recipes.cooldownLeft(recipe) > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Cooldown as of " .. row.crafter .. "'s last login", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(" ")
    if row.removed then
        GameTooltip:AddLine("Right-click: put back on the network", 0.5, 0.5, 0.5)
    else
        GameTooltip:AddLine("Right-click: remove from the network", 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

-- A heading folds open and shut. Right-click: a recipe off the network or
-- back on, or a whole profession off.
local function recipeRowClicked(row, mouseButton)
    if mouseButton == "LeftButton" and row.kind == "heading" then
        folded[row.key] = not folded[row.key]
        draw()
        return
    end
    if mouseButton ~= "RightButton" then return end
    local crafter = row.crafter
    if row.kind == "recipe" then
        S.recipes.setRemoved(crafter, row.itemID, not row.removed)
    elseif row.kind == "heading" and row.key ~= "removed" then
        MenuUtil.CreateContextMenu(row, function(_, menu)
            menu:CreateTitle(row.key)
            menu:CreateButton("Remove all " .. row.count .. " from the network", function()
                for _, itemID in ipairs(row.items) do S.recipes.setRemoved(crafter, itemID, true) end
            end)
        end)
    end
end

local function makeRecipeRow()
    local row = CreateFrame("Button", nil, recipeList)
    row:SetHeight(RECIPE_ROW)
    row:SetPoint("LEFT")
    row:SetPoint("RIGHT")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.hover = row:CreateTexture(nil, "HIGHLIGHT")
    row.hover:SetAllPoints()
    row.hover:SetAtlas("auctionhouse-ui-row-highlight")
    row.hover:SetBlendMode("ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(RECIPE_ICON, RECIPE_ICON)
    row.right = makeText(row, "GameFontDisableSmall")
    row.right:SetPoint("RIGHT", -4, 0)
    row.name = makeText(row, "GameFontHighlightSmall")
    row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.name:SetWordWrap(false)
    row.line = row:CreateTexture(nil, "ARTWORK")
    row.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.2)
    row.line:SetHeight(2)
    storage.soften(row.line)
    row.line:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.line:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row:SetScript("OnClick", recipeRowClicked)
    row:SetScript("OnEnter", showRecipe)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- A gold heading with its count and a line, folding what's under it
local function showHeading(row, text, key, items)
    row.kind, row.key, row.items, row.count = "heading", key, items, #items
    row.icon:Hide()
    row.line:Show()
    row.hover:SetShown(true)
    row.name:SetFontObject("GameFontNormal")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(0)
    row.name:SetText((folded[key] and "+ " or "- ") .. text)
    row.right:SetText(#items)
end

local function showCategory(row, text)
    row.kind = "category"
    row.icon:Hide()
    row.line:Hide()
    row.hover:SetShown(false)
    row.name:SetFontObject("GameFontDisableSmall")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 14, 0)
    row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.name:SetText(text)
    row.right:SetText("")
end

local function showRecipeLine(row, itemID, recipe, removed)
    row.kind, row.itemID, row.recipe, row.removed = "recipe", itemID, recipe, removed
    row.icon:Show()
    row.icon:SetPoint("LEFT", 24, 0)
    row.icon:SetTexture(C_Item.GetItemIconByID(itemID))
    row.icon:SetDesaturated(removed)
    row.line:Hide()
    row.hover:SetShown(true)
    row.name:SetFontObject(removed and "GameFontDisableSmall" or "GameFontHighlightSmall")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    local makes = recipe.makes > 1 and "  |cff8a8a8ax" .. recipe.makes .. "|r" or ""
    row.name:SetText(recipe.name .. makes)
    local left = S.recipes.cooldownLeft(recipe)
    if left > 0 then
        row.right:SetText(SecondsToTime(left, true))
    else
        row.right:SetText("")
    end
end

-- Sorted { key, items = { itemID, ... } } groups of the recipes matching the
-- search, by keyOf(recipe)
local function groupBy(list, keyOf)
    local groups, byKey = {}, {}
    for _, itemID in ipairs(list.items) do
        local key = keyOf(list.recipes[itemID])
        if byKey[key] == nil then
            byKey[key] = { key = key, items = {} }
            table.insert(groups, byKey[key])
        end
        table.insert(byKey[key].items, itemID)
    end
    table.sort(groups, function(a, b) return a.key < b.key end)
    return groups
end

-- The recipes matching the search, by name: { recipes, items, removed }
local function searchedRecipes(name)
    local typed = recipeSearch:GetText():lower()
    local all = S.recipes.of(name)
    local found = { recipes = all, items = {}, removed = {} }
    for itemID, recipe in pairs(all) do
        if typed == "" or recipe.name:lower():find(typed, 1, true) then
            if S.recipes.isRemoved(name, itemID) then
                table.insert(found.removed, itemID)
            else
                table.insert(found.items, itemID)
            end
        end
    end
    local function byName(a, b) return all[a].name < all[b].name end
    table.sort(found.items, byName)
    table.sort(found.removed, byName)
    return found
end

-- Profession headings, the window's categories under each, then Removed
local function drawTerminal(name)
    local found = searchedRecipes(name)
    local y, used = 0, 0
    local function nextRow()
        used = used + 1
        recipeRows[used] = recipeRows[used] or makeRecipeRow()
        local row = recipeRows[used]
        row.crafter = name
        row:SetPoint("TOP", 0, -y)
        row:Show()
        y = y + RECIPE_ROW
        return row
    end

    for _, profession in ipairs(groupBy(found, function(recipe) return recipe.profession end)) do
        showHeading(nextRow(), profession.key, profession.key, profession.items)
        if not folded[profession.key] then
            local inProfession = { recipes = found.recipes, items = profession.items }
            for _, category in ipairs(groupBy(inProfession, function(recipe) return recipe.category or "Other" end)) do
                showCategory(nextRow(), category.key)
                for _, itemID in ipairs(category.items) do
                    showRecipeLine(nextRow(), itemID, found.recipes[itemID], false)
                end
            end
        end
    end
    if #found.removed > 0 then
        showHeading(nextRow(), "Removed", "removed", found.removed)
        if not folded.removed then
            for _, itemID in ipairs(found.removed) do
                showRecipeLine(nextRow(), itemID, found.recipes[itemID], true)
            end
        end
    end
    for i = used + 1, #recipeRows do recipeRows[i]:Hide() end
    recipeList:SetHeight(math.max(1, y))

    local count = #found.items
    recipeCount:SetText(count == 1 and "1 recipe on the network" or count .. " recipes on the network")
    noRecipes:SetShown(next(found.recipes) == nil)
    noRecipes:SetText("Open each profession on " .. name .. " to register its recipes.")
end

local function drawRecipes()
    local name = pickedName()
    recipesName:SetText(name)
    local professions = network.professions(name)
    recipesProfessions:SetText(#professions > 0 and table.concat(professions, ", ") or "No professions")
    craftingPriority.value:SetText(network.priority(name, "crafting"))
    recipesBack:SetShown(name ~= storage.me)
    recipesUnlink:SetShown(name == storage.me)
    drawTerminal(name)
end

-- A tab's page under the network area, shown and drawn while it's the tab.
-- For Main and Stowing.
local pages = {} -- [tab] = { frame, draw }

function storage.page(name, drawPage)
    local frame = CreateFrame("Frame", nil, details)
    frame:SetAllPoints()
    pages[name] = { frame = frame, draw = drawPage }
    return frame
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

draw = function()
    if not window:IsVisible() then return end
    for i, name in ipairs(TABS) do
        if name == tab then PanelTemplates_SetTab(window, i) end
    end
    area:SetShown(tab ~= "Main")
    placeDetails()
    drawStats()
    drawNetwork()

    local name = pickedName()
    local role = ROLE[tab]
    card:SetShown(role ~= nil and not network.hasRole(name, role))
    linked:SetShown(tab == "Storage" and network.hasRole(name, "storage"))
    recipes:SetShown(tab == "Recipes" and network.hasRole(name, "crafting"))
    if card:IsShown() then drawCard() end
    if linked:IsShown() then drawLinked() end
    if recipes:IsShown() then drawRecipes() end
    for name, page in pairs(pages) do
        page.frame:SetShown(name == tab)
        if name == tab then page.draw() end
    end
end

storage.onChange(draw)
window:SetScript("OnShow", draw)
window:SetScript("OnHide", function() S.requests.sessionGroup = nil end)
S.register.event("GET_ITEM_INFO_RECEIVED", function() draw() end)

-- With your bags
function storage.openWindow()
    OpenAllBags()
    window:Show()
end

function storage.toggle()
    if window:IsShown() then
        window:Hide()
    else
        storage.openWindow()
    end
end

SLASH_SNUGVAULT1 = "/vault"
SlashCmdList.SNUGVAULT = storage.toggle

-- Shift-B, once: after that it's in the game's Key Bindings, yours to change.
-- Says what Shift-B did before, since that's a setting of yours it replaced.
BINDING_NAME_SNUGUX_VAULT = "Open the Vault"
S.register.playerLogin(function()
    if SnugUXStorageDB.vaultKeySet then return end
    SnugUXStorageDB.vaultKeySet = true
    if GetBindingKey("SNUGUX_VAULT") then return end
    local was = GetBindingAction("SHIFT-B")
    SetBinding("SHIFT-B", "SNUGUX_VAULT")
    SaveBindings(GetCurrentBindingSet())
    print("|cffffd100SnugUX:|r Shift-B opens the Vault" .. (was ~= "" and " (it was " .. (GetBindingName(was) or was) .. ")" or "") .. ".")
end)
