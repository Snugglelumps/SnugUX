--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- Our own copy of Blizzard's combined bag window. Blizzard's bag windows
-- still open and close as always, just out of sight, and ours follows them.
-- Every slot is Blizzard's own bag button, so clicking, using, dragging and
-- dropping work exactly as before, in combat too.
--
-- What we change is where each slot is drawn. Grid spots are numbered from the
-- bottom right, leftwards, then up a row, so the bottom row is always full and
-- new rows grow the window upward. Each spot shows one real bag slot, and that
-- only changes when you press Sort:
--   1. locked spots: wherever a locked item really is, it's drawn at its spot.
--      Don't have it? The spot keeps an empty slot, drawn as the item, greyed.
--   2. then, from the top down: items on no list, then empty slots (the one
--      loot fills next first, so new loot lines up under your unsorted
--      items), then empty reagent bag slots, then quest items, then at the
--      bottom the sorted groups, each kept together: To vendor, To vault,
--      To bank, set gear
-- The broom also really moves reagents from your other bags into the reagent
-- bag's empty slots, and, with "Ammo bag below" on, ammo into the ammo bag's,
-- the one time it moves items: it sorts as if they'd already moved, draws
-- that, then moves them, so each lands where it's drawn.
-- A bag you put in adds its slots on top.
--
-- With "Reagent bag below" on, the reagent bag leaves the grid and sits under
-- it, past a hairline: slot 1 top left, filling left to right, then down.
--
-- With "Ammo bag below" on, your quiver or ammo pouch leaves the grid too, and
-- gets one row right under the hairline, above the reagent bag. Up to 9
-- slots show; a quiver with more only shows 9. The spot after the last one
-- says how much ammo is in it out of how much it holds. Sort tops up its
-- short stacks from your other bags. While there are too many slots, empty slots are left out first, then one of
-- whichever kind of ammo has the most slots, then it counts again. So every
-- kind keeps as many spots as it can. A full row shows no empty slot: drop
-- new ammo onto a stack. The stacks left out aren't lost, they're counted on
-- the shown stacks of the same ammo, spread evenly. So a shown stack of 200
-- with 13 hidden behind it says 213. Picking it up still takes the real 200,
-- and the 13 show up next. More kinds than a row holds: every kind still shows,
-- wrapping onto a second row, and the reagent bag moves down for it.
--
-- With "Locked slots below" on, locked spots leave the grid too, and go at
-- the very bottom. Each keeps its row and column from the grid, so they sit
-- as they did, with gaps where unlocked spots were between them. The block
-- is only as tall as from the highest locked row to the lowest. The grid
-- closes up without them. Alt-click one in lock mode to send it back.
-- In lock mode they're back in the grid where they belong, so you can see
-- and fill the spots between them; leaving lock mode sends them below again.
-- Tradeoff: a spot's row and column are where it'd be in the full grid, so
-- after earlier locks have left it, a new lock can land a little off from
-- where you saw it.
--
-- The window sits on the right anchor, above where the XP and rep bars go,
-- whether they're showing or not.
--
-- Saved per character in SnugUXCharDB:
--   bagOrder   [spot] = { bag =, slot = }: the real slot each grid spot shows
--   bagLocks   [spot] = itemID: Sort always draws this item at this spot
--   sort       [itemID] = "vendor", "bank" or "mail" (bagsort.lua)

S.bags = {}

-- Blizzard's combined bags, from its ContainerFrame.lua and .xml
local COLUMNS = 10
local BUTTON_SIZE = 37      -- ContainerFrameItemButtonTemplate
local SPACING = 5           -- between buttons, both ways
local PADDING_WIDTH = 15    -- the window's edges
local PADDING_HEIGHT = 75   -- title bar, search box and bottom edge
local MONEY_HEIGHT = 16
local MONEY_INSET = 8       -- the money line from the window's bottom corners
local MONEY_GAP = 4         -- between the money line and the bottom row
local SEARCH_GAP = 12       -- Blizzard's "extra for the search bar"
local SEARCH_RIGHT = 38     -- Blizzard's sits 62 from the left, 330 wide
local SEARCH_TOP = 37
local SEARCH_WIDTH = 330
local SEARCH_HEIGHT = 18
local SEARCH_LETTERS = 15

local STEP = BUTTON_SIZE + SPACING                                    -- one slot to the next
local GRID_INNER = COLUMNS * BUTTON_SIZE + (COLUMNS - 1) * SPACING    -- the slots, edge to edge
local GRID_WIDTH = GRID_INNER + PADDING_WIDTH                         -- the window round them

-- Where it sits
local BAR_GAP = 4           -- bars.lua's GAP: under each of the XP and rep bars
local ANCHOR_GAP = 4        -- between the rep bar's place and the bags

-- The reagent bag below the grid
local REAGENT_GAP = 4       -- either side of the hairline
local LINE = 1
local LINE_COLOR = { 1, 1, 1, 0.2 }

-- Ours
local TOOL_SIZE = 20
local TOOL_Y = 9            -- the broom, up level with the title
local SORT_X = -5           -- right of the bag's icon
local ARROW_GAP = 6         -- between the arrow and the search box
local COG_SIZE = 16
local LOCK_TITLE = "Lock Mode" -- the title while lock mode is on
-- Locked spots: Blizzard's gold loot-toast item border.
-- The art's frame sits 3/52 of the icon's size outside the icon on each side.
local LOCK_BORDER = "loottoast-itemborder-gold"
local LOCK_BORDER_OUTSET = BUTTON_SIZE * 3 / 52
local GHOST_ALPHA = 0.4     -- a locked spot whose item is gone shows it this faint
local LOCK_GLOW_LEVEL = 500 -- above the window's art, like Blizzard's focus glow
local LOCK_GLOW_DIM = 0.35  -- the glow pulses between full and this
local LOCK_GLOW_PULSE = 1.2 -- seconds each way
-- Equipment set gear: an icon in its bottom left corner. Colour round a slot
-- is Blizzard's (quality, quest), the gold frame is locks', corners are ours.
local SET_ICON = "Interface\\Icons\\INV_Chest_Chain"
local SET_ICON_SIZE = 13

-- Sort fills the grid with these groups, bottom up. Within a group, no order.
-- Read from the top: unsorted items, empty slots, empty reagent bag slots
-- (only reagents can go there, so they're kept away from where loot lands
-- next), quest items, then the sorted groups.
local GROUP_ORDER = { "set", "bank", "mail", "vendor", "quest", "reagentEmpty", "empty", "unsorted" }

-- The bags we show: the backpack, bags 1-4 and the reagent bag, the last
local REAGENT_BAG = NUM_TOTAL_BAG_FRAMES

local SIDE_TOP = 51         -- where pages start. Plus Sort's 24px hint line puts its top box
                            -- level with the grid's top row, always 75 below the window's top
local SIDE_INSET = 8
local TABS_TOP = 35         -- the words along the side's top, level with the search box
local TABS_LEFT = 56        -- clear of the bag's icon
local TAB_GAP = 14
local TAB_HEIGHT = 16
local IDLE = 20             -- seconds unused before the side goes in
local CHEVRON_HEIGHT = 16
local CHEVRON_STEP = 7      -- the second arrow's offset from the first
local CHEVRON_WIDTH = CHEVRON_HEIGHT + CHEVRON_STEP
local CHEVRON_ALPHA = 0.7   -- brightens to full on hover
local SLIDE_SPEED = 15      -- how fast the side slides: higher is snappier, it eases out

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.declareModule("bags", {
    group = "bags",
    title = "Bags",
    blurb = "One bag window in place of Blizzard's: sorting, locked slots, Sort's lists and Trash.",
})

module:section("Bag Window")
module:checkbox("hideSets", {
    label   = "Hide Equipment Set Gear",
    tooltip = "Slots holding gear from your equipment sets aren't drawn in the bags.",
    default = false,
})

module:checkbox("reagentBelow", {
    label   = "Reagent Bag Below",
    tooltip = "Draws the reagent bag under your other bags, past a thin line, instead of in among them.",
    default = false,
})

module:checkbox("locksBelow", {
    label   = "Locked Slots Below",
    tooltip = "Draws your locked slots at the bottom, under a thin line, as they sit in the grid, gaps and all.",
    default = false,
})

module:checkbox("ammoBelow", {
    label   = "Ammo Bag Below",
    tooltip = "Draws your quiver or ammo pouch in one row under your other bags, past a thin line, above the reagent bag.",
    default = false,
})

module:checkbox("bagsBar", {
    label = "Disable Bags Bar",
    default = true,
})

module:section("Testing")
module:slider("bougieSlots", {
    label   = "Bougie Slots",
    tooltip = "Pretend empty slots on top of your real ones, for seeing how the window grows.",
    default = 0,
    min     = 0,
    max     = 500,
    step    = 10,
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The window
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local window = CreateFrame("Frame", "SnugUXBags", UIParent, "PortraitFrameFlatTemplate")
window:SetFrameStrata("MEDIUM")
window:SetToplevel(true)
window:EnableMouse(true)
window:Hide()
NineSliceUtil.ApplyLayoutByName(window.NineSlice, "HeldBagLayout")
window:SetPortraitTextureSizeAndOffset(36, -4, 1)
window:SetTitleOffsets(35)
window:SetPortraitToAsset("Interface/Icons/Inv_misc_bag_08")
window:SetTitle(COMBINED_BAG_TITLE)
ContainerFrame_UpdatePortraitPosition(window) -- Forever's round portrait mask
window.CloseButton:SetScript("OnClick", function() CloseAllBags() end)
S.bags.window = window

-- Lock mode's glow round the whole window: Blizzard's gamepad focus glow,
-- which has a version drawn for the bag window's shape. It hangs off the
-- window's border, so it follows the window as it grows and slides.
window.layoutType = "HeldBagLayout" -- the glow reads which shape from this, like Blizzard's bags
local lockGlow = CreateFrame("Frame", nil, window, "FrameGlowTemplate")
lockGlow:SetFrameLevel(window:GetFrameLevel() + LOCK_GLOW_LEVEL)
lockGlow:Hide()
local pulse = lockGlow:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(LOCK_GLOW_DIM) -- starts dim, so it eases in when lock mode starts
fade:SetToAlpha(1)
fade:SetDuration(LOCK_GLOW_PULSE)
fade:SetSmoothing("IN_OUT")
pulse:Play()

-- Blizzard's buttons ask their window this; yes means empty slots show the bag's icon
function window:IsCombinedBagContainer() return true end

-- Where Blizzard's portrait button sits. Trash, Sort and ours line up beside it.
window.PortraitButton = CreateFrame("Frame", nil, window)
window.PortraitButton:SetSize(50, 40)
window.PortraitButton:SetPoint("CENTER", window:GetPortrait(), "CENTER", 3, -3)

-- Pinned at both ends: Blizzard's money code shrinks it to fit the coins otherwise.
-- It and the search box stay over the grid, on the right, when the window grows left.
local money = CreateFrame("Frame", nil, window, "ContainerMoneyFrameTemplate")
money:SetHeight(MONEY_HEIGHT)
money:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", -(GRID_WIDTH - MONEY_INSET), MONEY_INSET)
money:SetPoint("BOTTOMRIGHT", -MONEY_INSET, MONEY_INSET)

local search = CreateFrame("EditBox", "SnugUXBagsSearchBox", window, "BagSearchBoxTemplate")
search:SetSize(SEARCH_WIDTH, SEARCH_HEIGHT)
search:SetPoint("TOPRIGHT", -SEARCH_RIGHT, -SEARCH_TOP)
search:SetMaxLetters(SEARCH_LETTERS)

-- Between the grid and the reagent bag under it
local hairline = window:CreateTexture(nil, "ARTWORK")
hairline:SetColorTexture(unpack(LINE_COLOR))
hairline:SetWidth(GRID_INNER)
PixelUtil.SetHeight(hairline, LINE, 1) -- at least one real pixel at any UI scale
hairline:Hide()

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The side: Sort, Delete and Utilities slide out of the left
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The arrow by the search box slides the side out, always to Sort, and back
-- in. Out, the words along its top pick the page: Sort, Delete, Utilities.
-- Picking one swaps it in at once, and the side slides to that page's width.
-- A page taller than the bags need (the Vault) grows the window up to fit.
-- A page sits still beside the grid, and a frame that clips it widens with
-- the window, so the page is uncovered as the edge slides past it.
local sideClip = CreateFrame("Frame", nil, window)
sideClip:SetPoint("TOPLEFT", SIDE_INSET, -TABS_TOP)
sideClip:SetPoint("BOTTOMRIGHT", -(GRID_WIDTH + SIDE_INSET), MONEY_INSET)
sideClip:SetClipsChildren(true)
sideClip:Hide()

local pages = {}       -- in the order their words go along the top
local sideWidth = 0    -- how far out the side is now
local shownPage        -- the page in the side now
local wantedPage       -- the page asked for; nil for the side put away
local bagHeight = 0    -- how tall the bags need the window, from draw

-- A page for the side, and its word along the top, after the ones before it.
-- minHeight is how tall it needs to be; the window grows up to fit it.
function S.bags.newPage(name, width, minHeight)
    local page = CreateFrame("Frame", nil, sideClip)
    page:SetPoint("TOPRIGHT", 0, -(SIDE_TOP - TABS_TOP))
    page:SetPoint("BOTTOMRIGHT")
    page:SetWidth(width)
    page.minHeight = minHeight or 0
    page:Hide()

    page.tab = CreateFrame("Button", nil, sideClip)
    page.tab:SetNormalFontObject(GameFontNormal)
    page.tab:SetHighlightFontObject(GameFontHighlight)
    page.tab:SetText(name)
    page.tab:SetSize(page.tab:GetFontString():GetStringWidth(), TAB_HEIGHT)
    if #pages == 0 then
        page.tab:SetPoint("TOPLEFT", TABS_LEFT, 0)
    else
        page.tab:SetPoint("LEFT", pages[#pages].tab, "RIGHT", TAB_GAP, 0)
    end
    page.tab:SetScript("OnClick", function() S.bags.showPage(page) end)

    table.insert(pages, page)
    return page
end

local lockMode = false
local setLockMode      -- bottom of this file

-- The side out, or lock mode on, unused for IDLE seconds: lock mode ends and
-- the side goes in. Using either, or moving things round your bags, starts
-- the count again.
local idleTimer

local function stopIdle()
    if idleTimer ~= nil then idleTimer:Cancel() end
    idleTimer = nil
end

local function restartIdle()
    stopIdle()
    if (wantedPage ~= nil or lockMode) and window:IsVisible() then
        idleTimer = C_Timer.NewTimer(IDLE, function()
            -- At a mailbox you're busy filling mail: count again instead
            if MailFrame:IsShown() then
                restartIdle()
                return
            end
            if lockMode then setLockMode(false) end
            if wantedPage ~= nil then S.bags.showPage(nil) end
        end)
    end
end
S.bags.keepSideOut = restartIdle -- pages call this when you use them

local function setSideWidth(width)
    sideWidth = width
    window:SetWidth(GRID_WIDTH + width)
    sideClip:SetShown(width > 2 * SIDE_INSET) -- narrower, and the clip frame has no room
end
setSideWidth(0) -- the window's width from the start: only this ever sets it

-- As tall as the bags need, or as the page in the side needs, whichever's more
local function fitHeight()
    local height = bagHeight
    if shownPage ~= nil then height = math.max(height, shownPage.minHeight + SIDE_TOP + MONEY_INSET) end
    window:SetHeight(height)
    NineSliceUtil.UpdateCornerCropping(window, height)
end

local function sideTarget()
    if wantedPage == nil then return 0 end
    return wantedPage:GetWidth() + 2 * SIDE_INSET
end

-- The wanted page in, and its word lit
local function swapPage()
    if shownPage ~= nil then shownPage:Hide() end
    shownPage = wantedPage
    if shownPage ~= nil then shownPage:Show() end
    for _, page in ipairs(pages) do
        if page == shownPage then
            page.tab:SetNormalFontObject(GameFontHighlight)
        else
            page.tab:SetNormalFontObject(GameFontNormal)
        end
    end
    fitHeight()
end

-- Runs only while sliding. Putting the side away, its page goes once it's in.
local slider = CreateFrame("Frame", nil, window)
slider:Hide()
slider:SetScript("OnUpdate", function(self, elapsed)
    local target = sideTarget()
    local width = sideWidth + (target - sideWidth) * math.min(1, elapsed * SLIDE_SPEED)
    if math.abs(target - width) < 1 then width = target end
    setSideWidth(width)
    if width == 0 and shownPage ~= nil then swapPage() end
    if width == target then self:Hide() end
end)

-- The arrow, left of the search box: two of Blizzard's submenu arrows side by
-- side, pointing the way the side will go. Out, they point at the grid. It
-- stays put over the grid as the window grows.
local arrow = CreateFrame("Button", nil, window)
arrow:SetSize(CHEVRON_WIDTH, CHEVRON_HEIGHT)
arrow:SetPoint("RIGHT", search, "LEFT", -ARROW_GAP, 0)
arrow.textures = {}
for i = 1, 2 do
    local texture = arrow:CreateTexture(nil, "ARTWORK")
    texture:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    texture:SetSize(CHEVRON_HEIGHT, CHEVRON_HEIGHT)
    texture:SetPoint("LEFT", (i - 1) * CHEVRON_STEP, 0)
    arrow.textures[i] = texture
end
arrow:SetAlpha(CHEVRON_ALPHA)
arrow:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
arrow:SetScript("OnLeave", function(self) self:SetAlpha(CHEVRON_ALPHA) end)

local function pointArrow()
    for _, texture in ipairs(arrow.textures) do
        if wantedPage ~= nil then
            texture:SetTexCoord(0, 1, 0, 1) -- the art points right, at the grid
        else
            texture:SetTexCoord(1, 0, 0, 1) -- flipped: left, out
        end
    end
end
pointArrow()

-- Slide this page out, or nil to put the side away. A page swaps in at once.
-- With the bags shut it just happens, no slide.
function S.bags.showPage(page)
    wantedPage = page
    if page ~= nil then swapPage() end
    if window:IsVisible() then
        slider:Show()
    else
        swapPage()
        setSideWidth(sideTarget())
    end
    pointArrow()
    restartIdle()
end

-- The page out, or on its way out; nil for none
function S.bags.page()
    return wantedPage
end

arrow:SetScript("OnClick", function()
    if wantedPage ~= nil then
        S.bags.showPage(nil)
    else
        S.bags.showPage(pages[1])
    end
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Slots and buttons
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- A Blizzard bag button reads its bag from its parent's ID, so each bag gets one
local bagFrames = {} -- [bag] = frame
local buttons = {}   -- [bag][slot] = button
for bag = 0, REAGENT_BAG do
    bagFrames[bag] = CreateFrame("Frame", nil, window)
    bagFrames[bag]:SetID(bag)
    bagFrames[bag]:SetAllPoints()
    buttons[bag] = {}
end

local draw -- below; locking redraws

-- In one of Blizzard's equipment sets. The game tags each bag slot itself.
local function isInSet(bag, slot)
    local inSet = C_Container.GetContainerItemEquipmentSetInfo(bag, slot)
    return inSet == true
end
S.bags.isInSet = isInSet

-- Locks the item in this button's spot there, or unlocks it
local function toggleLock(button)
    local locks = SnugUXCharDB.bagLocks
    if locks[button.spot] ~= nil then
        locks[button.spot] = nil
    else
        locks[button.spot] = C_Container.GetContainerItemID(button:GetBagID(), button:GetID())
    end
    draw()
    restartIdle()
end

-- Runs after Blizzard's own click. A left click picks up or puts down an
-- item, which keeps the side out (a right click uses it, which doesn't count).
-- In lock mode, alt-left-click locks or unlocks the spot: Blizzard's click
-- does nothing with it. The reagent bag below the grid has no spots to lock.
local function onSlotClick(button, mouseButton)
    if mouseButton ~= "LeftButton" then return end
    restartIdle()
    if lockMode and IsAltKeyDown() and button.spot ~= nil then toggleLock(button) end
end

local function getButton(bag, slot)
    if buttons[bag][slot] == nil then
        local button = CreateFrame("ItemButton", nil, bagFrames[bag], "ContainerFrameItemButtonTemplate")
        button:SetID(slot)
        button.containerFrame = window
        button.lockMark = button:CreateTexture(nil, "OVERLAY", nil, 7)
        button.lockMark:SetAtlas(LOCK_BORDER)
        button.lockMark:SetPoint("TOPLEFT", -LOCK_BORDER_OUTSET, LOCK_BORDER_OUTSET)
        button.lockMark:SetPoint("BOTTOMRIGHT", LOCK_BORDER_OUTSET, -LOCK_BORDER_OUTSET)
        button.setIcon = button:CreateTexture(nil, "OVERLAY", nil, 7)
        button.setIcon:SetTexture(SET_ICON)
        button.setIcon:SetSize(SET_ICON_SIZE, SET_ICON_SIZE)
        button.setIcon:SetPoint("BOTTOMLEFT", 2, 2)
        button:HookScript("OnClick", onSlotClick)
        button:HookScript("OnDragStart", restartIdle)   -- after Blizzard's, like the click
        button:HookScript("OnReceiveDrag", restartIdle)
        buttons[bag][slot] = button
    end
    return buttons[bag][slot]
end

-- Moves the broom has made that may not have landed yet. Until they do,
-- slots are drawn as they'll be once they have.
local pendingMoves = {}

-- The slot whose item this one holds once the moves land: itself, the slot
-- an item is on its way from, or nil if it'll be empty. A move whose
-- destination already holds its item has landed and changes nothing.
local function content(bag, slot, moves)
    for _, move in ipairs(moves) do
        local landed = C_Container.GetContainerItemID(move.to.bag, move.to.slot) ~= nil
        if not landed and move.to.bag == bag and move.to.slot == slot then return move.from end
        if not landed and move.from.bag == bag and move.from.slot == slot then return nil end
    end
    if C_Container.GetContainerItemID(bag, slot) == nil then return nil end
    return { bag = bag, slot = slot }
end

-- What Blizzard's bags do for each button, from ContainerFrameMixin:UpdateItems.
-- Except its UpdateExtended, once a suspect in the bag taint (notes/bag-taint.md):
-- it saves isExtended on the button, and Blizzard's click reads that first.
local function drawButton(button)
    local bag, slot = button:GetBagID(), button:GetID()
    -- Drawn as it'll be once the broom's moves land
    local c = content(bag, slot, pendingMoves)
    local info, quest = {}, {}
    if c ~= nil then
        info = C_Container.GetContainerItemInfo(c.bag, c.slot) or {}
        quest = C_Container.GetContainerItemQuestInfo(c.bag, c.slot)
    end
    ClearItemButtonOverlay(button)
    button:SetHasItem(info.iconFileID)
    button:SetItemButtonTexture(info.iconFileID)
    button:SyncAppearanceWithHasItem()
    SetItemButtonQuality(button, info.quality, info.hyperlink, false, info.isBound)
    SetItemButtonCount(button, info.stackCount)
    SetItemButtonDesaturated(button, info.isLocked and #pendingMoves == 0) -- not mid-move: it's drawn landed
    button:UpdateQuestItem(quest.isQuestItem, quest.questID, quest.isActive)
    button:UpdateNewItem(info.quality)
    button:UpdateJunkItem(info.quality, info.hasNoValue)
    button:UpdateItemContextMatching()
    button:UpdateCooldown(info.iconFileID)
    button:SetReadable(info.isReadable)
    button:CheckUpdateTooltip(GameTooltip:GetOwner())
    button:SetMatchesSearch(not info.isFiltered)
    S.bags.decorate(button) -- Sort's corner icon on listed items (bagsort.lua)
    local locked = button.spot ~= nil and SnugUXCharDB.bagLocks[button.spot] or nil
    button.lockMark:SetShown(locked ~= nil)
    -- A locked spot with its item gone shows that item, greyed and dim: the
    -- spot is kept for it. Dim too, so it's not taken for a real greyed item.
    local ghost = locked ~= nil and c == nil
    if ghost then
        button:SetItemButtonTexture(C_Item.GetItemIconByID(locked))
        SetItemButtonDesaturated(button, true)
    end
    button.icon:SetAlpha(ghost and GHOST_ALPHA or 1)
    -- Blizzard's bag icon on empty slots would show through the ghost.
    -- Its own calls above put it back each draw, so only ever hide it.
    if ghost then button.EmptyBagIcon:Hide() end
    button.setIcon:SetShown(isInSet(bag, slot))
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Which slot each spot shows: SnugUXCharDB.bagOrder
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function key(s) return s.bag .. ":" .. s.slot end

-- The last bag in the grid: the reagent bag, unless it's drawn below
local function lastGridBag()
    if S.settings.bags.reagentBelow then return REAGENT_BAG - 1 end
    return REAGENT_BAG
end

-- The quiver or ammo pouch, with "Ammo bag below" on. The game tags those bags
-- as holding only arrows (1) or only bullets (2). nil if neither.
local AMMO_FAMILIES = 1 + 2
local function ammoBag()
    if not S.settings.bags.ammoBelow then return nil end
    for bag = 1, REAGENT_BAG - 1 do
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if family ~= nil and bit.band(family, AMMO_FAMILIES) ~= 0 then return bag end
    end
    return nil
end

-- Every slot in the grid in Blizzard's order: the last bag's last slot first.
-- The ammo bag isn't in the grid when it's drawn below.
local function blizzardOrder()
    local slots = {}
    local ammo = ammoBag()
    for bag = lastGridBag(), 0, -1 do
        if bag ~= ammo then
            for slot = C_Container.GetContainerNumSlots(bag), 1, -1 do
                slots[#slots + 1] = { bag = bag, slot = slot }
            end
        end
    end
    return slots
end


-- What a slot will hold once the broom's moves land, like drawButton draws it.
-- nil if it'll be empty.
local function landedInfo(bag, slot)
    local c = content(bag, slot, pendingMoves)
    if c == nil then return nil end
    return C_Container.GetContainerItemInfo(c.bag, c.slot)
end

-- How many ammo slots show. The ammo counter always takes the spot after.
local AMMO_ROW_MAX = 9
local AMMO_STACK = 200 -- a full stack of arrows or bullets

-- The ammo bag's row: which slots show, at most a row's worth, and what each
-- shown stack adds from the hidden ones. While there are too many, an empty
-- slot is hidden, or once there are none, one slot of whichever kind of ammo
-- has the most slots, then it counts again. If every kind is down to one slot
-- and it's still too many, it stops there: more kinds than a row holds wrap
-- onto a second row and push the reagents down. Returns the shown slots in bag order, and
-- extra[slot] = the hidden count of the same ammo shared out to it, evenly.
local function ammoRow(bag)
    local numSlots = C_Container.GetContainerNumSlots(bag)

    -- [kind] = its slots in bag order. kinds in the order first seen, so a tie
    -- always goes the same way and the row doesn't flicker between redraws.
    local slotsOf, kinds = {}, {}
    for slot = 1, numSlots do
        local info = landedInfo(bag, slot)
        local kind = "empty"
        if info ~= nil then kind = info.itemID end
        if slotsOf[kind] == nil then
            slotsOf[kind] = {}
            table.insert(kinds, kind)
        end
        table.insert(slotsOf[kind], slot)
    end

    local shown = {}
    for slot = 1, numSlots do shown[slot] = true end

    local count = numSlots
    while count > AMMO_ROW_MAX do
        -- Empty slots go first. Then the kind of ammo with the most slots.
        local most = "empty"
        if slotsOf.empty == nil or #slotsOf.empty == 0 then
            most = nil
            for _, kind in ipairs(kinds) do
                if kind ~= "empty" and (most == nil or #slotsOf[kind] > #slotsOf[most]) then most = kind end
            end
            -- Every kind is down to one slot. Hiding more would hide a kind,
            -- so the rest stay shown and wrap onto the next row.
            if #slotsOf[most] == 1 then break end
        end
        shown[table.remove(slotsOf[most])] = nil -- its last slot
        count = count - 1
    end

    -- [itemID] = the shown slots holding it, and the count hidden behind them
    local shownOf, hidden = {}, {}
    for slot = 1, numSlots do
        local info = landedInfo(bag, slot)
        if info ~= nil then
            if shown[slot] then
                shownOf[info.itemID] = shownOf[info.itemID] or {}
                table.insert(shownOf[info.itemID], slot)
            else
                hidden[info.itemID] = (hidden[info.itemID] or 0) + info.stackCount
            end
        end
    end

    local extra = {}
    for itemID, total in pairs(hidden) do
        local slots = shownOf[itemID]
        if slots ~= nil then
            for i, slot in ipairs(slots) do
                extra[slot] = math.floor(total / #slots)
                if i <= total % #slots then extra[slot] = extra[slot] + 1 end
            end
        end
    end

    local row = {}
    for slot = 1, numSlots do
        if shown[slot] then table.insert(row, slot) end
    end
    return row, extra
end


-- Dropping ammo on the row, when the quiver has an empty slot that isn't shown,
-- puts it in that slot. An invisible catcher over the row, only there while
-- you're holding ammo and there's a hidden empty slot to put it in. Otherwise
-- the slots act as always. While it's there, it takes the drop even on a
-- shown stack, so a partial stack dropped there doesn't top up the stack under it.
local ammoDropTo = nil -- { bag =, slot = }: the hidden empty slot, set by draw

local ammoDrop = CreateFrame("Frame", nil, window)
ammoDrop:SetFrameLevel(window:GetFrameLevel() + 50) -- above the slots
ammoDrop:EnableMouse(true)
ammoDrop:Hide()

local function cursorHoldsAmmo()
    local kind, itemID = GetCursorInfo()
    if kind ~= "item" then return false end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    return classID == Enum.ItemClass.Projectile
end

local function showAmmoDrop()
    ammoDrop:SetShown(ammoDropTo ~= nil and cursorHoldsAmmo())
end

local function dropAmmo()
    if ammoDropTo == nil or not cursorHoldsAmmo() then return end
    C_Container.PickupContainerItem(ammoDropTo.bag, ammoDropTo.slot)
end

ammoDrop:SetScript("OnReceiveDrag", dropAmmo) -- dragged and let go
ammoDrop:SetScript("OnMouseUp", dropAmmo)     -- picked up, then clicked down

-- The counter, in the spot after the row: all the ammo in the quiver, over
-- what it holds full. Just slot art and text.
local ammoCounter = CreateFrame("Frame", nil, window)
ammoCounter:SetSize(BUTTON_SIZE, BUTTON_SIZE)
ammoCounter:Hide()

local counterArt = ammoCounter:CreateTexture(nil, "BACKGROUND")
counterArt:SetAtlas("bags-item-slot64")
counterArt:SetAllPoints()

local counterText = ammoCounter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
counterText:SetPoint("CENTER")

local function countAmmo(bag)
    local numSlots = C_Container.GetContainerNumSlots(bag)
    local total = 0
    for slot = 1, numSlots do
        local info = landedInfo(bag, slot)
        if info ~= nil then total = total + info.stackCount end
    end
    counterText:SetText(total .. "\n/" .. numSlots * AMMO_STACK)
end

-- The saved order without slots that are gone (a bag taken out, or the
-- reagent bag moved below), plus new slots on top (a bag put in, or the very
-- first time)
local function fitOrder()
    local slots = blizzardOrder()
    local exists, placed, order = {}, {}, {}
    for _, s in ipairs(slots) do exists[key(s)] = true end
    for _, s in ipairs(SnugUXCharDB.bagOrder) do
        if exists[key(s)] == true then
            order[#order + 1] = s
            placed[key(s)] = true
        end
    end
    for _, s in ipairs(slots) do
        if placed[key(s)] == nil then order[#order + 1] = s end
    end
    SnugUXCharDB.bagOrder = order
end

local function itemAt(s) return C_Container.GetContainerItemID(s.bag, s.slot) end

-- A slot in the sorted groups at the bottom: set gear, or on a list
local function isSortedSlot(s)
    if itemAt(s) == nil then return false end
    return isInSet(s.bag, s.slot) or S.bags.sortKind(s.bag, s.slot) ~= nil
end

-- The lowest unlocked spot that isn't sorted: the one just above the sorted
-- groups
local function aboveSorted()
    for spot, s in ipairs(SnugUXCharDB.bagOrder) do
        if SnugUXCharDB.bagLocks[spot] == nil and isSortedSlot(s) == false then return spot end
    end
end

-- An item just put on a list drops into the sorted groups without a whole
-- sort: each of its stacks swaps spots with the slot just above the groups.
-- Tradeoff: whatever was there (a quest item, an empty slot, an unsorted
-- item) takes the stack's old spot until you sort, and the stack sits at the
-- top of the groups, not with the rest of its list.
function S.bags.tuckIntoSorted(itemID)
    local order = SnugUXCharDB.bagOrder
    for spot, s in ipairs(order) do
        if itemAt(s) == itemID and SnugUXCharDB.bagLocks[spot] == nil then
            local target = aboveSorted()
            if target ~= nil and target < spot then
                order[spot], order[target] = order[target], order[spot]
            end
        end
    end
end

-- A quest item, or one that starts a quest
local function isQuestItem(bag, slot)
    local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
    return quest.isQuestItem == true or quest.questID ~= nil
end

-- The empty slot loot goes into first comes first: backpack first, lowest
-- slot first, or the other way round through the bags if the game fills
-- left to right
local function fillOrder(a, b)
    if a.bag ~= b.bag then
        if C_Container.GetInsertItemsLeftToRight() then return a.bag > b.bag end
        return a.bag < b.bag
    end
    return a.slot < b.slot
end

-- The game's crafting reagents: the only things the reagent bag takes
local function isReagent(itemID)
    local isCraftingReagent = select(17, C_Item.GetItemInfo(itemID))
    return isCraftingReagent == true
end
S.bags.isReagent = isReagent

-- Reagents outside the reagent bag, each paired with an empty reagent bag
-- slot to move into, while there are any. Only a plan: nothing moves yet.
local function planReagentMoves()
    local free = {}
    for slot = 1, C_Container.GetContainerNumSlots(REAGENT_BAG) do
        if C_Container.GetContainerItemID(REAGENT_BAG, slot) == nil then table.insert(free, slot) end
    end
    local moves = {}
    for bag = 0, REAGENT_BAG - 1 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if #free > 0 and info ~= nil and not info.isLocked and isReagent(info.itemID) then
                local to = { bag = REAGENT_BAG, slot = table.remove(free, 1) }
                table.insert(moves, { from = { bag = bag, slot = slot }, to = to })
            end
        end
    end
    return moves
end

-- Topping up, with "Ammo bag below" on: each stack in the quiver or pouch
-- short of a full stack gets the same ammo from a stack in your other bags,
-- as much as fits. Each stack gives to one and takes from one per click, the
-- game locks both till it's done, so a second click finishes what's left.
-- Not drawn as landed: a stack it empties stays an empty slot where it was
-- till the next sort. Only a plan.
local function planAmmoTopUps()
    local ammo = ammoBag()
    if ammo == nil then return {} end

    local topUps, used = {}, {}
    for slot = 1, C_Container.GetContainerNumSlots(ammo) do
        local target = C_Container.GetContainerItemInfo(ammo, slot)
        if target ~= nil and not target.isLocked and target.stackCount < AMMO_STACK then
            local source = nil
            for bag = 0, REAGENT_BAG - 1 do
                if bag ~= ammo then
                    for from = 1, C_Container.GetContainerNumSlots(bag) do
                        local info = C_Container.GetContainerItemInfo(bag, from)
                        if source == nil and info ~= nil and not info.isLocked
                            and info.itemID == target.itemID and used[bag .. ":" .. from] == nil then
                            source = { bag = bag, slot = from, count = info.stackCount }
                        end
                    end
                end
            end
            if source ~= nil then
                used[source.bag .. ":" .. source.slot] = true
                table.insert(topUps, {
                    from = source, to = { bag = ammo, slot = slot },
                    count = math.min(AMMO_STACK - target.stackCount, source.count),
                })
            end
        end
    end
    return topUps, used
end

-- Splits off just what fits and drops it on the stack. A whole stack is
-- picked up whole.
local function doTopUps(topUps)
    for _, topUp in ipairs(topUps) do
        ClearCursor()
        if topUp.count == topUp.from.count then
            C_Container.PickupContainerItem(topUp.from.bag, topUp.from.slot)
        else
            C_Container.SplitContainerItem(topUp.from.bag, topUp.from.slot, topUp.count)
        end
        C_Container.PickupContainerItem(topUp.to.bag, topUp.to.slot)
    end
end

-- The same for ammo, with "Ammo bag below" on: ammo outside the quiver or
-- pouch, each paired with an empty slot in it, while there are any. Only what
-- that bag takes: arrows into a quiver, bullets into a pouch. Stacks already
-- topping up (used) stay put. Only a plan.
local function planAmmoMoves(used)
    local ammo = ammoBag()
    if ammo == nil then return {} end
    local _, family = C_Container.GetContainerNumFreeSlots(ammo)

    local free = {}
    for slot = 1, C_Container.GetContainerNumSlots(ammo) do
        if C_Container.GetContainerItemID(ammo, slot) == nil then table.insert(free, slot) end
    end
    local moves = {}
    for bag = 0, REAGENT_BAG - 1 do
        if bag ~= ammo then
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if #free > 0 and info ~= nil and not info.isLocked and used[bag .. ":" .. slot] == nil
                    and bit.band(C_Item.GetItemFamily(info.itemID) or 0, family) ~= 0 then
                    local to = { bag = ammo, slot = table.remove(free, 1) }
                    table.insert(moves, { from = { bag = bag, slot = slot }, to = to })
                end
            end
        end
    end
    return moves
end

-- Each move locks both slots until the server confirms it
local function doMoves(moves)
    for _, move in ipairs(moves) do
        ClearCursor()
        C_Container.PickupContainerItem(move.from.bag, move.from.slot)
        C_Container.PickupContainerItem(move.to.bag, move.to.slot)
    end
end

-- Once the server has answered every pending move (neither end locked any
-- more, whether it worked or not), slots are drawn as they really are again
local function forgetLandedMoves()
    for _, move in ipairs(pendingMoves) do
        for _, s in ipairs({ move.from, move.to }) do
            local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
            if info ~= nil and info.isLocked then return end
        end
    end
    pendingMoves = {}
end

-- Sorts how slots are drawn, as they'll be once the planned moves land:
-- a slot an item is moving into counts as holding it, and the slot it
-- leaves counts as empty.
local function sortBags(moves)
    local slots = blizzardOrder()
    local order, taken = {}, {}

    -- Locks win: each locked spot gets a slot holding its item, if you have one
    local missing = {} -- locked spots whose item you don't have
    for spot, itemID in pairs(SnugUXCharDB.bagLocks) do
        if spot <= #slots then
            for _, s in ipairs(slots) do
                local c = content(s.bag, s.slot, moves)
                if taken[key(s)] == nil and c ~= nil and itemAt(c) == itemID then
                    order[spot] = s
                    taken[key(s)] = true
                    break
                end
            end
            if order[spot] == nil then table.insert(missing, spot) end
        end
    end

    -- A locked spot without its item keeps an empty slot, drawn as its item's
    -- ghost, so nothing else takes the spot. The empty slot loot fills last,
    -- so a drop is least likely to land in it. No empty slot left: the spot
    -- goes to whatever's next, till there is one.
    local free = {}
    for _, s in ipairs(slots) do
        if taken[key(s)] == nil and s.bag ~= REAGENT_BAG and content(s.bag, s.slot, moves) == nil then
            table.insert(free, s)
        end
    end
    table.sort(free, fillOrder) -- loot's first pick first, so its last pick is at the end
    for _, spot in ipairs(missing) do
        local s = table.remove(free)
        if s ~= nil then
            order[spot] = s
            taken[key(s)] = true
        end
    end

    -- Everything else into its group
    local groups = { set = {}, bank = {}, mail = {}, vendor = {}, quest = {}, unsorted = {}, empty = {}, reagentEmpty = {} }
    for _, s in ipairs(slots) do
        if taken[key(s)] == nil then
            local c = content(s.bag, s.slot, moves)
            if c == nil and s.bag == REAGENT_BAG then
                table.insert(groups.reagentEmpty, s)
            elseif c == nil then
                table.insert(groups.empty, s)
            elseif isInSet(c.bag, c.slot) then
                table.insert(groups.set, s)
            elseif S.bags.sortKind(c.bag, c.slot) ~= nil then
                table.insert(groups[S.bags.sortKind(c.bag, c.slot)], s)
            elseif isQuestItem(c.bag, c.slot) then
                table.insert(groups.quest, s)
            else
                table.insert(groups.unsorted, s)
            end
        end
    end
    -- Filling bottom up, the slot loot fills first goes in last: highest of
    -- the empty slots, right under your unsorted items
    table.sort(groups.empty, function(a, b) return fillOrder(b, a) end)

    -- The groups take the free spots from the bottom up, each kept together
    local spot = 1
    for _, name in ipairs(GROUP_ORDER) do
        for _, s in ipairs(groups[name]) do
            while order[spot] ~= nil do spot = spot + 1 end
            order[spot] = s
        end
    end

    SnugUXCharDB.bagOrder = order
    draw()
end

-- The broom: tops up the quiver's short stacks, plans reagents into the
-- reagent bag and ammo into the ammo bag, draws the bags as they'll be once
-- they've moved, then moves them, each into a slot already drawn in its
-- place. The game refuses item moves from addons in combat, so in combat it
-- only sorts.
local function sortClicked()
    local moves, topUps, used = {}, {}, {}
    if InCombatLockdown() == false then
        topUps, used = planAmmoTopUps()
        moves = planReagentMoves()
        for _, move in ipairs(planAmmoMoves(used)) do table.insert(moves, move) end
    end
    pendingMoves = moves -- drawn as landed from now on
    sortBags(moves)
    doTopUps(topUps)
    doMoves(moves)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Puts a slot at this place on the grid: 1 is bottom right, then leftwards,
-- then up a row. lift is the room under the grid for the reagent bag.
local function putAt(frame, place, lift)
    local row, column = math.floor((place - 1) / COLUMNS), (place - 1) % COLUMNS
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMRIGHT", money, "TOPRIGHT", -column * STEP, MONEY_GAP + lift + row * STEP)
    frame:Show()
end

-- Puts a slot under the grid: place 1 top left, then rightwards, then down a
-- row. rows is how many rows are under the grid, the ammo row and the reagent bag's.
local function putBelow(frame, place, rows)
    local row, column = math.floor((place - 1) / COLUMNS), (place - 1) % COLUMNS
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMRIGHT", money, "TOPRIGHT",
        -(COLUMNS - 1 - column) * STEP, MONEY_GAP + (rows - 1 - row) * STEP)
    frame:Show()
end

-- Bougie mode's pretend slots: just Blizzard's empty slot art. No mouse, no
-- bag, nothing behind them; they're for seeing how everything grows.
local fakeSlots = {}

local function fakeSlot(i)
    if fakeSlots[i] == nil then
        fakeSlots[i] = CreateFrame("Frame", nil, window)
        fakeSlots[i]:SetSize(BUTTON_SIZE, BUTTON_SIZE)
        local art = fakeSlots[i]:CreateTexture(nil, "BACKGROUND")
        art:SetAtlas("bags-item-slot64")
        art:SetAllPoints()
    end
    return fakeSlots[i]
end

draw = function()
    fitOrder()
    local settings = S.settings.bags
    local drawn = {}

    -- Under the grid, with their settings on: the ammo row, then the reagent bag
    local ammo = ammoBag()
    local ammoSlots, ammoExtra = {}, {}
    if ammo ~= nil then ammoSlots, ammoExtra = ammoRow(ammo) end
    local hasCounter = ammo ~= nil
    local ammoPlaces = #ammoSlots
    if hasCounter then ammoPlaces = ammoPlaces + 1 end
    local ammoRows = math.ceil(ammoPlaces / COLUMNS)

    local reagentSlots = 0
    if settings.reagentBelow then reagentSlots = C_Container.GetContainerNumSlots(REAGENT_BAG) end
    local reagentRows = math.ceil(reagentSlots / COLUMNS)

    -- Then the locked spots: each one's place under the grid, keeping its row
    -- and column. The block runs from the highest locked row to the lowest.
    local lockedBelow = {} -- [spot] = place under the grid
    local lockRows = 0
    if settings.locksBelow and not lockMode then
        local top, bottom = nil, nil
        for spot in pairs(SnugUXCharDB.bagLocks) do
            if SnugUXCharDB.bagOrder[spot] ~= nil then
                local row = math.floor((spot - 1) / COLUMNS)
                top = math.max(top or row, row)
                bottom = math.min(bottom or row, row)
            end
        end
        if top ~= nil then
            lockRows = top - bottom + 1
            for spot in pairs(SnugUXCharDB.bagLocks) do
                if SnugUXCharDB.bagOrder[spot] ~= nil then
                    -- Grid rows count up from the bottom and columns leftward from
                    -- the right; under the grid, places count from the top left
                    local row, column = math.floor((spot - 1) / COLUMNS), (spot - 1) % COLUMNS
                    lockedBelow[spot] = (ammoRows + reagentRows + top - row) * COLUMNS + (COLUMNS - column)
                end
            end
        end
    end

    local belowRows = ammoRows + reagentRows + lockRows

    for place, slot in ipairs(ammoSlots) do
        local button = getButton(ammo, slot)
        button.spot = nil -- not a grid spot
        drawButton(button)
        -- Its own stack plus its share of the hidden ones
        if ammoExtra[slot] ~= nil then
            SetItemButtonCount(button, landedInfo(ammo, slot).stackCount + ammoExtra[slot])
        end
        putBelow(button, place, belowRows)
        drawn[button] = true
    end

    ammoCounter:SetShown(hasCounter)
    if hasCounter then
        countAmmo(ammo)
        putBelow(ammoCounter, ammoPlaces, belowRows)
    end

    -- The catcher over the row, and the hidden empty slot it drops into
    ammoDropTo = nil
    if ammo ~= nil and #ammoSlots > 0 then
        local isShown = {}
        for _, slot in ipairs(ammoSlots) do isShown[slot] = true end
        for slot = 1, C_Container.GetContainerNumSlots(ammo) do
            if ammoDropTo == nil and not isShown[slot] and landedInfo(ammo, slot) == nil then
                ammoDropTo = { bag = ammo, slot = slot }
            end
        end
        ammoDrop:ClearAllPoints()
        ammoDrop:SetPoint("TOPLEFT", getButton(ammo, ammoSlots[1]), "TOPLEFT")
        ammoDrop:SetPoint("BOTTOMRIGHT", getButton(ammo, ammoSlots[#ammoSlots]), "BOTTOMRIGHT")
    end
    showAmmoDrop()

    for slot = 1, reagentSlots do
        local button = getButton(REAGENT_BAG, slot)
        button.spot = nil -- not a grid spot
        drawButton(button)
        putBelow(button, ammoRows * COLUMNS + slot, belowRows)
        drawn[button] = true
    end

    -- The grid sits on top of them, past the hairline
    local lift = 0
    if belowRows > 0 then lift = belowRows * STEP - SPACING + 2 * REAGENT_GAP + LINE end
    hairline:ClearAllPoints()
    hairline:SetPoint("BOTTOMRIGHT", money, "TOPRIGHT", 0, MONEY_GAP + lift - REAGENT_GAP - LINE)
    hairline:SetShown(belowRows > 0)

    local place = 0 -- where on the grid the next drawn slot goes
    for spot, s in ipairs(SnugUXCharDB.bagOrder) do
        -- With "Hide equipment set gear" on, set gear isn't drawn at all: the
        -- slots after it close up the gap
        local skip = settings.hideSets and isInSet(s.bag, s.slot)
        if not skip then
            local button = getButton(s.bag, s.slot)
            button.spot = spot
            drawButton(button)
            if lockedBelow[spot] ~= nil then
                putBelow(button, lockedBelow[spot], belowRows)
            else
                place = place + 1
                putAt(button, place, lift)
            end
            drawn[button] = true
        end
    end
    for bag = 0, REAGENT_BAG do
        for _, button in pairs(buttons[bag]) do
            if drawn[button] == nil then button:Hide() end
        end
    end

    -- Bougie mode: pretend slots on top of the real ones
    for i = 1, settings.bougieSlots do
        place = place + 1
        putAt(fakeSlot(i), place, lift)
    end
    for i = settings.bougieSlots + 1, #fakeSlots do fakeSlots[i]:Hide() end

    -- Anchored by its bottom right, so new rows push the window up and the
    -- side space pushes it left
    local rows = math.ceil(place / COLUMNS)
    bagHeight = rows * BUTTON_SIZE + (rows - 1) * SPACING + lift + PADDING_HEIGHT + MONEY_HEIGHT + SEARCH_GAP
    fitHeight()
end

function S.bags.redraw()
    if window:IsShown() then draw() end
end

-- On the right anchor, above the XP and rep bars' places, there or not
window:SetScript("OnShow", function()
    local barsRoom = 2 * (S.settings.bars.height + BAR_GAP)
    window:ClearAllPoints()
    window:SetPoint("BOTTOMRIGHT", S.frames.rightAnchor, "TOPRIGHT", 0, barsRoom + ANCHOR_GAP)
    PlaySound(SOUNDKIT.IG_BACKPACK_OPEN) -- Blizzard's play this on show, but they're out of sight
    draw()
    restartIdle()
end)

-- Closing the bags puts the side away, at once: they open with it in, and
-- you slide it out yourself. Closed bags aren't idle bags, either.
-- It ends lock mode too (Escape closes the bags, so that ends it as well).
window:SetScript("OnHide", function()
    PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE)
    stopIdle()
    slider:Hide()
    wantedPage = nil
    swapPage()
    setSideWidth(sideTarget())
    pointArrow()
    if lockMode then setLockMode(false) end
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Sort and settings buttons
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The broom, right of the bag's icon
local sort = CreateFrame("Button", nil, window)
sort:SetSize(TOOL_SIZE, TOOL_SIZE)
sort:SetPoint("LEFT", window.PortraitButton, "RIGHT", SORT_X, TOOL_Y)
sort:SetFrameStrata("HIGH") -- above the title bar
sort:SetNormalAtlas("bags-button-autosort-up")
sort:SetPushedAtlas("bags-button-autosort-down")
sort:SetHighlightAtlas("bags-button-autosort-up", "ADD")
sort:SetScript("OnClick", function()
    sortClicked()
    restartIdle()
end)
sort:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Sort bags")
    GameTooltip:Show()
end)
sort:SetScript("OnLeave", GameTooltip_Hide)

-- The cog, right of the search bar. Click: this module's settings page.
-- Right-click: lock mode, for now.
local cog = CreateFrame("Button", nil, window)
cog:SetSize(COG_SIZE, COG_SIZE)
cog:SetPoint("LEFT", search, "RIGHT", 6, 0)
cog:SetNormalTexture("Interface\\WorldMap\\Gear_64Grey")
cog:SetHighlightTexture("Interface\\WorldMap\\Gear_64Grey", "ADD")
cog:RegisterForClicks("LeftButtonUp", "RightButtonUp")
cog:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "RightButton" then
        setLockMode(not lockMode)
    else
        S.core.openSettings("bags")
    end
end)

-- On: the title says so, the window glows, the cog stays lit, and
-- alt-clicking a slot locks or unlocks it.
setLockMode = function(on)
    lockMode = on
    if on then
        window:SetTitle(LOCK_TITLE)
        cog:LockHighlight()
        pulse:Restart() -- from dim, so the glow eases in
    else
        window:SetTitle(COMBINED_BAG_TITLE)
        cog:UnlockHighlight()
    end
    lockGlow:SetShown(on)
    restartIdle()
    S.bags.redraw() -- locked spots in the grid, or back below
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Blizzard's bags bar
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function _bagsBar()
    local record = S.settings.bags
    local frame = BagsBar
    if record.bagsBar then
        frame:Hide()
    else
        frame:Show()
    end
end

local function hookBagsBar()
    do -- Hook to hide BagsBar
        hooksecurefunc(BagsBar, "Show", function(self)
            if S.settings.bags.bagsBar then
                self:Hide()
            end
        end)
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Open and close with Blizzard's bags
local function matchBlizzard() window:SetShown(IsAnyStandardHeldBagOpen()) end

local BLIZZARD_BAG_FUNCTIONS = { "OpenAllBags", "CloseAllBags", "ToggleAllBags", "OpenBackpack",
    "CloseBackpack", "ToggleBackpack", "OpenBag", "CloseBag", "ToggleBag" }

-- The first time on a character, SnugTools' saved bags come along, if it's loaded
local function newCharData()
    local old = SnugToolsCharDB or {}
    return {
        bagOrder = old.bagOrder or {},
        bagLocks = old.bagLocks or {},
        sort     = old.sort or {},
    }
end

function module:enable()
    SnugUXCharDB = SnugUXCharDB or newCharData()

    -- Blizzard's windows stay "open" out of sight, so its bag code works as always
    local hidden = CreateFrame("Frame")
    hidden:Hide()
    ContainerFrameCombinedBags:SetParent(hidden)
    for i = 1, NUM_CONTAINER_FRAMES do _G["ContainerFrame" .. i]:SetParent(hidden) end

    for _, name in ipairs(BLIZZARD_BAG_FUNCTIONS) do
        hooksecurefunc(name, matchBlizzard)
    end
end

S.controls.bags.hideSets:onChange(S.bags.redraw)
S.controls.bags.reagentBelow:onChange(S.bags.redraw)
S.controls.bags.ammoBelow:onChange(S.bags.redraw)
S.controls.bags.locksBelow:onChange(S.bags.redraw)
S.controls.bags.bougieSlots:onChange(S.bags.redraw)

S.register.playerLogin(_bagsBar)
S.controls.bags.bagsBar:onChange(_bagsBar)

S.register.playerLogin(hookBagsBar)

-- Bags changing or locks clearing can mean the broom's moves have landed
S.register.event("BAG_UPDATE_DELAYED", function()
    forgetLandedMoves()
    S.bags.redraw()
end)
S.register.event("ITEM_LOCK_CHANGED", function() -- an item you pick up greys out
    forgetLandedMoves()
    S.bags.redraw()
end)
S.register.event("INVENTORY_SEARCH_UPDATE", S.bags.redraw) -- the search box
S.register.event("CURSOR_CHANGED", showAmmoDrop)           -- picking up or putting down ammo
S.register.event("EQUIPMENT_SETS_CHANGED", S.bags.redraw)  -- a set saved or edited: its gear changes
