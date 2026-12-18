--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: the Vault's window
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- The Vault's own window, in the style mock's look: a dark dialog box with
-- soft-edged panels, every position and size rounded to whole screen pixels
-- so borders come out the same width at any UI scale.
--
-- It opens mid-screen with your bags and drags anywhere; it stays put until
-- a reload. Shift-B opens it (Bindings.xml: set once, then yours to change),
-- and so do clicking the To vault title in Sort and /vault. It closes with
-- the bags, and on Escape. Closing it forgets the request group picked for
-- this sitting (requests.lua).
--
-- Tabs along the top: Main (vaultmain.lua), Recipes (tabrecipes.lua),
-- Storage (tabstorage.lua) and Stowing (vaultstowing.lua). It opens on Main.
-- Main and Stowing fill everything under the tabs (storage.page).
--
-- Recipes and Storage share the network panel, with the details panel under
-- it for the picked character (you, to start).
--   The network panel: totals along the top (Storage: spaces, slots and
--   slots free to use; Recipes: crafters and professions). The bus, First at
--   the left, Last at the right. Every linked character's box wires onto it:
--   crafters with recipes in the row below, everyone else in the row above,
--   each row evenly spaced, by the tab's priority, those without the tab's
--   role last and dimmed. Each priority sits in a pill on the bus.
--   A box: its name (gold for you), then on Storage a bar of its room (used,
--   kept free, free to use) and "N avail.", "Full" or "No space yet"; on
--   Recipes its professions. The picked one is edged in gold.
--   Click a box to pick that character. Double-click a dimmed one to go to
--   the other tab with it picked.
--   On Storage, Optimize storage in the corner, greyed until it's built.
--   The details panel: the picked character's name, "(you)" or a link back
--   to you, and Unlink for you. Then, when it isn't linked for the tab's
--   role, the link card, with the priority to link at; otherwise the tab's
--   own (vault.detailTab).
--
-- Tradeoff: more than about five characters in one row and the boxes overlap.

local vault = {}
S.vault = vault

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Sizes, in UI units. Each is rounded to whole screen pixels where it's used.
local WINDOW_WIDTH = 640
local WINDOW_HEIGHT = 760
local EDGE_PADDING = 22
local CONTENT_WIDTH = WINDOW_WIDTH - EDGE_PADDING * 2
local TITLE_HEADER_WIDTH = 256
local TITLE_HEADER_HEIGHT = 64
local TITLE_HEADER_RISE = 12     -- how far the title header sits above the window
local TITLE_TEXT_TOP = 14
local CLOSE_BUTTON_INSET = 4
local TABS_TOP = 30
local TAB_HEIGHT = 24
local TAB_GAP = 4
local SECTION_GAP = 8

local NETWORK_PANEL_HEIGHT = 236
local TOTALS_TOP = 10
local NODE_WIDTH = 108
local NODE_HEIGHT = 46
local NODE_TOP = 40
local NODE_TEXT_INSET = 6
local NODE_FILL_BAR_TOP = 21
local WIRE_WIDTH = 2
local WIRE_LENGTH = 16
local BUS_HEIGHT = 22
local BUS_SIDE_INSET = 10
local BUS_LABEL_INSET = 6
local PILL_WIDTH = 30
local PILL_HEIGHT = 18
local FILL_BAR_HEIGHT = 4
local NOBODY_LINKED_BELOW_BUS = 10
local OPTIMIZE_BUTTON_WIDTH = 140
local OPTIMIZE_BUTTON_HEIGHT = 22
local OPTIMIZE_BUTTON_INSET = 8

local DETAIL_INSET = 12
local DETAIL_BACK_LINK_TOP = 14
local DETAIL_YOU_TAG_GAP = 8
local DETAIL_FIRST_ROW_TOP = 40  -- the first thing under the name
local DETAIL_ROW_GAP = 6
local TEXT_LINK_HEIGHT = 16
local TEXT_LINK_PADDING = 4
local STEPPER_WIDTH = 200
local STEPPER_LABEL_GAP = 8
local STEPPER_BUTTON_WIDTH = 22
local STEPPER_BUTTON_HEIGHT = 20
local STEPPER_BUTTON_GAP = 4
local STEPPER_VALUE_WIDTH = 30
local LINK_BUTTON_WIDTH = 150
local LINK_BUTTON_HEIGHT = 22
local SCROLL_BAR_WIDTH = 6
local SCROLL_BAR_GAP = 8
local SCROLL_STEP = 40           -- how far one turn of the mouse wheel scrolls

local DIMMED_ALPHA = 0.35

-- The game lays out its UI as if the screen were this many units tall
local UI_REFERENCE_HEIGHT = 768

-- Soft, rounded borders come from the tooltip border texture
local SOFT_BORDER_FILE = "Interface\\Tooltips\\UI-Tooltip-Border"
local PANEL_EDGE_SIZE = 14
local BOX_EDGE_SIZE = 10
local SMALL_EDGE_SIZE = 8

-- Colors: red, green, blue, alpha
vault.COLOR_PANEL_BACKGROUND = { 0.06, 0.06, 0.07, 0.92 }
vault.COLOR_PANEL_BORDER = { 0.55, 0.48, 0.32, 1 }
vault.COLOR_BOX_BACKGROUND = { 0.12, 0.12, 0.13, 0.95 }
vault.COLOR_BOX_BORDER = { 0.45, 0.45, 0.48, 1 }
vault.COLOR_SELECTED_BORDER = { 1.00, 0.82, 0.00, 1 }
vault.COLOR_ON_NETWORK_BORDER = { 0.36, 0.77, 0.66, 1 }
vault.COLOR_ON_NETWORK_BACKGROUND = { 0.10, 0.18, 0.16, 0.95 }
vault.COLOR_WIRE_ACTIVE = { 0.36, 0.77, 0.66, 1 }
vault.COLOR_WIRE_DIMMED = { 0.35, 0.35, 0.38, 1 }
vault.COLOR_BUS_FILL = { 0.08, 0.13, 0.12, 1 }
vault.COLOR_FILL_USED = { 0.75, 0.58, 0.25, 1 }
vault.COLOR_FILL_KEPT = { 0.40, 0.40, 0.43, 1 }
vault.COLOR_FILL_AVAIL = { 0.36, 0.77, 0.66, 1 }
vault.COLOR_FILL_TRACK = { 0.03, 0.03, 0.03, 1 }
vault.COLOR_EMPTY_SLOT = { 0.03, 0.03, 0.04, 1 }
vault.COLOR_FILLED_SLOT = { 0.62, 0.48, 0.24, 1 }
vault.COLOR_DOT_OFF = { 0.40, 0.40, 0.43, 1 }
vault.COLOR_TEXT_AVAIL = { 0.45, 0.85, 0.72 }
vault.COLOR_TEXT_FULL = { 1.00, 0.55, 0.20 }
vault.COLOR_TEXT_MUTED = { 0.60, 0.60, 0.62 }
vault.COLOR_TEXT_PROFESSION = { 0.78, 0.70, 0.95 }
vault.COLOR_TEXT_GOLD = { 1.00, 0.82, 0.00 }
vault.COLOR_ROW_HOVER = { 1, 1, 1, 0.06 }
vault.COLOR_TOOLTIP_HEADING = { 1.00, 0.82, 0.00 }

-- For the tab files
vault.CONTENT_WIDTH = CONTENT_WIDTH
vault.DETAIL_INSET = DETAIL_INSET
vault.DETAIL_FIRST_ROW_TOP = DETAIL_FIRST_ROW_TOP
vault.DETAIL_ROW_GAP = DETAIL_ROW_GAP
vault.STEPPER_HEIGHT = STEPPER_BUTTON_HEIGHT
vault.SCROLL_BAR_SPACE = SCROLL_BAR_WIDTH + SCROLL_BAR_GAP
vault.BOX_EDGE_SIZE = BOX_EDGE_SIZE
vault.SMALL_EDGE_SIZE = SMALL_EDGE_SIZE
vault.DIMMED_ALPHA = DIMMED_ALPHA

S.storage.VAULT_WIDTH = CONTENT_WIDTH -- Main's grid and Stowing's list fit to it

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Screen pixels
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- One UI unit is usually not one screen pixel: it depends on the screen
-- height and the UI scale. A border that starts part-way into a screen pixel
-- comes out a pixel thinner on one side. So positions and sizes go through
-- vault.snap, which rounds them to whole screen pixels, measured each time
-- the window opens.

local window = CreateFrame("Frame", "SnugUXVault", UIParent, "BackdropTemplate")
vault.window = window
S.storage.vaultWindow = window -- the craft preview opens over it (vaultcraft.lua)

local unitsPerScreenPixel = 1

local function measureScreenPixel()
    local _, screenHeight = GetPhysicalScreenSize()
    unitsPerScreenPixel = UI_REFERENCE_HEIGHT / screenHeight / window:GetEffectiveScale()
end

function vault.snap(value)
    return math.floor(value / unitsPerScreenPixel + 0.5) * unitsPerScreenPixel
end

-- Never thinner than one screen pixel, so thin lines can't vanish
function vault.snapAtLeastOnePixel(value)
    return math.max(unitsPerScreenPixel, vault.snap(value))
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Building blocks
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

function vault.setBorderColor(frame, color)
    frame:SetBackdropBorderColor(color[1], color[2], color[3], color[4])
end

function vault.setBackgroundColor(frame, color)
    frame:SetBackdropColor(color[1], color[2], color[3], color[4])
end

-- Every soft box is remembered so its border can be snapped again each time
-- the window opens: the UI scale may have changed since
local softBoxes = {}

local function applySoftBackdrop(softBox)
    local edgeSize = vault.snap(softBox.edgeSize)
    local inset = vault.snap(softBox.edgeSize / 3)
    softBox.frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = SOFT_BORDER_FILE,
        edgeSize = edgeSize,
        insets = { left = inset, right = inset, top = inset, bottom = inset },
    })
    vault.setBackgroundColor(softBox.frame, softBox.backgroundColor)
    vault.setBorderColor(softBox.frame, softBox.borderColor)
end

-- The frame must be made with "BackdropTemplate"
function vault.makeSoftBox(frame, backgroundColor, borderColor, edgeSize)
    local softBox = { frame = frame, backgroundColor = backgroundColor, borderColor = borderColor, edgeSize = edgeSize }
    table.insert(softBoxes, softBox)
    applySoftBackdrop(softBox)
end

-- "Label  [-] 12 [+]". Its value goes in stepper.valueText.
function vault.makeStepper(parent, labelText, onDown, onUp)
    local stepper = CreateFrame("Frame", nil, parent)
    stepper:SetSize(STEPPER_WIDTH, STEPPER_BUTTON_HEIGHT)

    stepper.label = stepper:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepper.label:SetPoint("LEFT", stepper, "LEFT", 0, 0)
    stepper.label:SetText(labelText)

    local downButton = CreateFrame("Button", nil, stepper, "UIPanelButtonTemplate")
    downButton:SetSize(STEPPER_BUTTON_WIDTH, STEPPER_BUTTON_HEIGHT)
    downButton:SetPoint("LEFT", stepper.label, "RIGHT", STEPPER_LABEL_GAP, 0)
    downButton:SetText("-")
    downButton:SetScript("OnClick", onDown)

    stepper.valueText = stepper:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    stepper.valueText:SetPoint("LEFT", downButton, "RIGHT", STEPPER_BUTTON_GAP, 0)
    stepper.valueText:SetWidth(STEPPER_VALUE_WIDTH)
    stepper.valueText:SetJustifyH("CENTER")

    local upButton = CreateFrame("Button", nil, stepper, "UIPanelButtonTemplate")
    upButton:SetSize(STEPPER_BUTTON_WIDTH, STEPPER_BUTTON_HEIGHT)
    upButton:SetPoint("LEFT", stepper.valueText, "RIGHT", STEPPER_BUTTON_GAP, 0)
    upButton:SetText("+")
    upButton:SetScript("OnClick", onUp)

    return stepper
end

-- A small gold text-only link, white while hovered, right-aligned in itself.
-- Set its words with vault.setTextLink.
function vault.makeTextLink(parent)
    local link = CreateFrame("Button", nil, parent)
    link.text = link:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    link.text:SetPoint("RIGHT", link, "RIGHT", 0, 0)
    link:SetScript("OnEnter", function(self)
        self.text:SetTextColor(1, 1, 1)
    end)
    link:SetScript("OnLeave", function(self)
        self.text:SetTextColor(vault.COLOR_TEXT_GOLD[1], vault.COLOR_TEXT_GOLD[2], vault.COLOR_TEXT_GOLD[3])
    end)
    return link
end

-- Its words, gold, and its size to fit them
function vault.setTextLink(link, words, height)
    link.text:SetText(words)
    link.text:SetTextColor(vault.COLOR_TEXT_GOLD[1], vault.COLOR_TEXT_GOLD[2], vault.COLOR_TEXT_GOLD[3])
    link:SetSize(vault.snap(link.text:GetStringWidth() + TEXT_LINK_PADDING), height)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Scroll areas
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- A scrolling area as on Main: the mouse wheel scrolls it, and a thin bar to
-- its right shows where you are, when there's more than fits. Fill
-- scrollArea.content, set its height, then call vault.updateScrollBar.
-- Anything in it that takes the mouse needs vault.scrollWithWheel too.
function vault.makeScrollArea(parent)
    local scrollArea = CreateFrame("ScrollFrame", nil, parent)
    scrollArea.content = CreateFrame("Frame", nil, scrollArea)
    scrollArea:SetScrollChild(scrollArea.content)
    scrollArea.track = parent:CreateTexture(nil, "ARTWORK")
    scrollArea.track:SetColorTexture(vault.COLOR_FILL_TRACK[1], vault.COLOR_FILL_TRACK[2], vault.COLOR_FILL_TRACK[3], 1)
    scrollArea.thumb = parent:CreateTexture(nil, "OVERLAY")
    scrollArea.thumb:SetColorTexture(vault.COLOR_BOX_BORDER[1], vault.COLOR_BOX_BORDER[2], vault.COLOR_BOX_BORDER[3], 1)
    vault.scrollWithWheel(scrollArea, scrollArea)
    return scrollArea
end

-- The mouse wheel over this frame scrolls the area
function vault.scrollWithWheel(frame, scrollArea)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        local furthest = math.max(scrollArea.content:GetHeight() - scrollArea:GetHeight(), 0)
        local scroll = scrollArea:GetVerticalScroll() - delta * SCROLL_STEP
        scrollArea:SetVerticalScroll(vault.snap(math.min(math.max(scroll, 0), furthest)))
        vault.updateScrollBar(scrollArea)
    end)
end

-- After its content changes: kept in range, and the bar shown only when needed
function vault.updateScrollBar(scrollArea)
    local shownHeight = scrollArea:GetHeight()
    local contentHeight = scrollArea.content:GetHeight()
    local furthest = math.max(contentHeight - shownHeight, 0)
    if scrollArea:GetVerticalScroll() > furthest then
        scrollArea:SetVerticalScroll(furthest)
    end
    if furthest == 0 then
        scrollArea.track:Hide()
        scrollArea.thumb:Hide()
        return
    end
    local barWidth = vault.snapAtLeastOnePixel(SCROLL_BAR_WIDTH)
    scrollArea.track:ClearAllPoints()
    scrollArea.track:SetPoint("TOPLEFT", scrollArea, "TOPRIGHT", vault.snap(SCROLL_BAR_GAP), 0)
    scrollArea.track:SetPoint("BOTTOMLEFT", scrollArea, "BOTTOMRIGHT", vault.snap(SCROLL_BAR_GAP), 0)
    scrollArea.track:SetWidth(barWidth)
    local thumbHeight = vault.snap(shownHeight * shownHeight / contentHeight)
    local thumbTop = vault.snap((shownHeight - thumbHeight) * scrollArea:GetVerticalScroll() / furthest)
    scrollArea.thumb:ClearAllPoints()
    scrollArea.thumb:SetPoint("TOPLEFT", scrollArea.track, "TOPLEFT", 0, -thumbTop)
    scrollArea.thumb:SetSize(barWidth, thumbHeight)
    scrollArea.track:Show()
    scrollArea.thumb:Show()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The window
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

window:SetPoint("CENTER")
window:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
window:SetFrameStrata("MEDIUM")
window:SetToplevel(true)
window:SetClampedToScreen(true)
window:SetMovable(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
window:Hide()
table.insert(UISpecialFrames, "SnugUXVault")
S.bags.window:HookScript("OnHide", function() window:Hide() end)

-- Its top-left corner exactly on a screen pixel, so everything in it lines up
local function snapWindowPosition()
    local left = window:GetLeft()
    local top = window:GetTop()
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", vault.snap(left), vault.snap(top))
end

window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    snapWindowPosition()
end)

local titleHeader = window:CreateTexture(nil, "ARTWORK")
titleHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
titleHeader:SetSize(TITLE_HEADER_WIDTH, TITLE_HEADER_HEIGHT)
titleHeader:SetPoint("TOP", window, "TOP", 0, TITLE_HEADER_RISE)

local titleText = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
titleText:SetPoint("TOP", titleHeader, "TOP", 0, -TITLE_TEXT_TOP)
titleText:SetText("Vault")

local closeButton = CreateFrame("Button", nil, window, "UIPanelCloseButton")
closeButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -CLOSE_BUTTON_INSET, -CLOSE_BUTTON_INSET)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Tabs, and who's picked
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local TAB_NAMES = { "Main", "Recipes", "Storage", "Stowing" }
local ROLE_OF_TAB = { Recipes = "crafting", Storage = "storage" }
local OTHER_TAB = { Recipes = "Storage", Storage = "Recipes" }

local currentTab = "Main"
local pickedCharacter = nil -- the character in the details panel; nil is you

function vault.pickedName()
    if pickedCharacter == nil then
        return S.storage.me
    end
    return pickedCharacter
end

local tabButtons = {}
for _, tabName in ipairs(TAB_NAMES) do
    local tabButton = CreateFrame("Button", nil, window, "BackdropTemplate")
    vault.makeSoftBox(tabButton, vault.COLOR_BOX_BACKGROUND, vault.COLOR_BOX_BORDER, BOX_EDGE_SIZE)
    tabButton.label = tabButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tabButton.label:SetPoint("CENTER")
    tabButton.label:SetText(tabName)
    tabButton.tabName = tabName
    tabButton:SetScript("OnClick", function()
        currentTab = tabName
        -- Someone without this tab's role can't be picked on it
        local role = ROLE_OF_TAB[currentTab]
        if role ~= nil and pickedCharacter ~= nil and not S.network.hasRole(pickedCharacter, role) then
            pickedCharacter = nil
        end
        vault.draw()
    end)
    table.insert(tabButtons, tabButton)
end

local function drawTabs()
    for _, tabButton in ipairs(tabButtons) do
        if tabButton.tabName == currentTab then
            tabButton.label:SetFontObject("GameFontHighlight")
            vault.setBorderColor(tabButton, vault.COLOR_SELECTED_BORDER)
        else
            tabButton.label:SetFontObject("GameFontNormal")
            vault.setBorderColor(tabButton, vault.COLOR_BOX_BORDER)
        end
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The network panel
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local networkPanel = CreateFrame("Frame", nil, window, "BackdropTemplate")
vault.makeSoftBox(networkPanel, vault.COLOR_PANEL_BACKGROUND, vault.COLOR_PANEL_BORDER, PANEL_EDGE_SIZE)

local totalsText = networkPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
totalsText:SetPoint("TOP", networkPanel, "TOP", 0, -TOTALS_TOP)

local bus = CreateFrame("Frame", nil, networkPanel, "BackdropTemplate")
vault.makeSoftBox(bus, vault.COLOR_BUS_FILL, vault.COLOR_WIRE_ACTIVE, BOX_EDGE_SIZE)

local busFirstLabel = bus:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
busFirstLabel:SetPoint("LEFT", bus, "LEFT", BUS_LABEL_INSET, 0)
busFirstLabel:SetText("First")
local busLastLabel = bus:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
busLastLabel:SetPoint("RIGHT", bus, "RIGHT", -BUS_LABEL_INSET, 0)
busLastLabel:SetText("Last")

local nobodyLinkedText = networkPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
nobodyLinkedText:SetPoint("TOP", bus, "BOTTOM", 0, -NOBODY_LINKED_BELOW_BUS)
nobodyLinkedText:SetText("Nobody's linked yet")

-- Greyed: Optimize storage isn't built yet
local optimizeButton = CreateFrame("Button", nil, networkPanel, "UIPanelButtonTemplate")
optimizeButton:SetText("Optimize storage")
optimizeButton:Disable()
optimizeButton:SetMotionScriptsWhileDisabled(true)
optimizeButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Optimize storage")
    GameTooltip:AddLine("Not built yet.", vault.COLOR_TEXT_MUTED[1], vault.COLOR_TEXT_MUTED[2], vault.COLOR_TEXT_MUTED[3])
    GameTooltip:Show()
end)
optimizeButton:SetScript("OnLeave", GameTooltip_Hide)

-- How far down the network panel the bus's top edge sits: set by the layout
local busTop = 0

local function makeFillBar(parent)
    local fillBar = {}
    fillBar.track = parent:CreateTexture(nil, "ARTWORK")
    fillBar.track:SetColorTexture(vault.COLOR_FILL_TRACK[1], vault.COLOR_FILL_TRACK[2], vault.COLOR_FILL_TRACK[3], 1)
    fillBar.usedPart = parent:CreateTexture(nil, "OVERLAY")
    fillBar.usedPart:SetColorTexture(vault.COLOR_FILL_USED[1], vault.COLOR_FILL_USED[2], vault.COLOR_FILL_USED[3], 1)
    fillBar.keptPart = parent:CreateTexture(nil, "OVERLAY")
    fillBar.keptPart:SetColorTexture(vault.COLOR_FILL_KEPT[1], vault.COLOR_FILL_KEPT[2], vault.COLOR_FILL_KEPT[3], 1)
    fillBar.availPart = parent:CreateTexture(nil, "OVERLAY")
    fillBar.availPart:SetColorTexture(vault.COLOR_FILL_AVAIL[1], vault.COLOR_FILL_AVAIL[2], vault.COLOR_FILL_AVAIL[3], 1)
    return fillBar
end

-- The three parts side by side, each a whole number of screen pixels wide
local function setFillBar(fillBar, barWidth, slots, used, keptFree, avail)
    local barHeight = vault.snapAtLeastOnePixel(FILL_BAR_HEIGHT)
    fillBar.track:SetSize(barWidth, barHeight)
    local usedWidth = 0
    local keptWidth = 0
    local availWidth = 0
    if slots > 0 then
        usedWidth = vault.snap(barWidth * used / slots)
        keptWidth = vault.snap(barWidth * keptFree / slots)
        availWidth = vault.snap(barWidth * avail / slots)
    end
    -- A texture can't be 0 wide, so an empty part is a sliver too thin to see
    fillBar.usedPart:SetSize(math.max(usedWidth, 0.01), barHeight)
    fillBar.keptPart:SetSize(math.max(keptWidth, 0.01), barHeight)
    fillBar.availPart:SetSize(math.max(availWidth, 0.01), barHeight)
    fillBar.usedPart:SetPoint("TOPLEFT", fillBar.track, "TOPLEFT", 0, 0)
    fillBar.keptPart:SetPoint("TOPLEFT", fillBar.usedPart, "TOPRIGHT", 0, 0)
    fillBar.availPart:SetPoint("TOPLEFT", fillBar.keptPart, "TOPRIGHT", 0, 0)
end

local function showFillBar(fillBar, isShown)
    fillBar.track:SetShown(isShown)
    fillBar.usedPart:SetShown(isShown)
    fillBar.keptPart:SetShown(isShown)
    fillBar.availPart:SetShown(isShown)
end

-- A storage character's room: slots on the network, then used (mail on its
-- way counts as used), kept free, and free to use
local function roomOf(name)
    local slots, free = S.network.slots(name)
    local keptFree = math.min(S.network.keepFree(name), free)
    local avail = S.network.slotsAvail(name)
    return slots, slots - keptFree - avail, keptFree, avail
end

local function professionNames(name)
    local names = {}
    for _, profession in ipairs(S.network.professions(name)) do
        table.insert(names, profession.name)
    end
    return table.concat(names, ", ")
end

-- Boxes are made once and reused on every draw
local nodes = {}

local function getNode(nodeIndex)
    if nodes[nodeIndex] then
        return nodes[nodeIndex]
    end
    local node = CreateFrame("Button", nil, networkPanel, "BackdropTemplate")
    node:RegisterForClicks("LeftButtonUp")
    vault.makeSoftBox(node, vault.COLOR_BOX_BACKGROUND, vault.COLOR_BOX_BORDER, BOX_EDGE_SIZE)

    node.nameText = node:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    node.nameText:SetJustifyH("LEFT")
    node.nameText:SetWordWrap(false)
    node.fillBar = makeFillBar(node)
    node.detailText = node:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    node.detailText:SetJustifyH("LEFT")
    node.detailText:SetWordWrap(false)

    node.wire = networkPanel:CreateTexture(nil, "ARTWORK")
    node.pill = CreateFrame("Frame", nil, networkPanel, "BackdropTemplate")
    node.pill:SetFrameLevel(bus:GetFrameLevel() + 2)
    vault.makeSoftBox(node.pill, vault.COLOR_PANEL_BACKGROUND, vault.COLOR_WIRE_ACTIVE, SMALL_EDGE_SIZE)
    node.pill.text = node.pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    node.pill.text:SetPoint("CENTER", node.pill, "CENTER", 0, 0)

    -- node.characterName and node.hasRole are set on every draw
    node:SetScript("OnClick", function(self)
        if self.hasRole then
            pickedCharacter = self.characterName
            vault.draw()
        end
    end)
    node:SetScript("OnDoubleClick", function(self)
        if not self.hasRole then
            currentTab = OTHER_TAB[currentTab]
            pickedCharacter = self.characterName
            vault.draw()
        end
    end)
    node:SetScript("OnEnter", function(self)
        if not self.hasRole then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Double-click to open in " .. OTHER_TAB[currentTab])
            GameTooltip:Show()
        end
    end)
    node:SetScript("OnLeave", GameTooltip_Hide)

    nodes[nodeIndex] = node
    return node
end

-- Below the bus: crafters with recipes registered
local function isBelowBus(name)
    return S.network.hasRole(name, "crafting") and next(S.recipes.of(name)) ~= nil
end

-- By the role's priority; those without it last, by name
local function sortByPriority(names, role)
    table.sort(names, function(first, second)
        local firstPriority = math.huge
        local secondPriority = math.huge
        if S.network.hasRole(first, role) then
            firstPriority = S.network.priority(first, role)
        end
        if S.network.hasRole(second, role) then
            secondPriority = S.network.priority(second, role)
        end
        if firstPriority ~= secondPriority then
            return firstPriority < secondPriority
        end
        return first < second
    end)
end

-- One row of boxes, above or below the bus, evenly spaced. Returns the next
-- box's index.
local function placeRow(names, role, isAboveBus, firstNodeIndex)
    local panelWidth = vault.snap(CONTENT_WIDTH)
    local nodeWidth = vault.snap(NODE_WIDTH)
    local nodeHeight = vault.snap(NODE_HEIGHT)
    local textInset = vault.snap(NODE_TEXT_INSET)
    local wireWidth = vault.snapAtLeastOnePixel(WIRE_WIDTH)
    local wireLength = vault.snap(WIRE_LENGTH)
    local pillWidth = vault.snap(PILL_WIDTH)
    local pillHeight = vault.snap(PILL_HEIGHT)
    local busLeft = vault.snap(BUS_SIDE_INSET)
    local spacing = (panelWidth - #names * nodeWidth) / (#names + 1)
    local nodeIndex = firstNodeIndex

    for position, name in ipairs(names) do
        local node = getNode(nodeIndex)
        local nodeLeft = vault.snap(spacing + (position - 1) * (nodeWidth + spacing))
        local wireLeft = vault.snap((nodeWidth - wireWidth) / 2)
        local pillLeftOnBus = vault.snap(nodeLeft + nodeWidth / 2 - pillWidth / 2 - busLeft)
        local pillOverhang = vault.snap(pillHeight / 2)
        node.characterName = name
        node.hasRole = S.network.hasRole(name, role)

        node:SetSize(nodeWidth, nodeHeight)
        node.wire:SetSize(wireWidth, wireLength)
        node.pill:SetSize(pillWidth, pillHeight)
        node:ClearAllPoints()
        node.wire:ClearAllPoints()
        node.pill:ClearAllPoints()
        if isAboveBus then
            node:SetPoint("TOPLEFT", networkPanel, "TOPLEFT", nodeLeft, -vault.snap(NODE_TOP))
            node.wire:SetPoint("TOPLEFT", node, "BOTTOMLEFT", wireLeft, 0)
            node.pill:SetPoint("TOPLEFT", bus, "TOPLEFT", pillLeftOnBus, pillOverhang)
        else
            local belowRowTop = busTop + vault.snap(BUS_HEIGHT) + wireLength
            node:SetPoint("TOPLEFT", networkPanel, "TOPLEFT", nodeLeft, -belowRowTop)
            node.wire:SetPoint("BOTTOMLEFT", node, "TOPLEFT", wireLeft, 0)
            node.pill:SetPoint("BOTTOMLEFT", bus, "BOTTOMLEFT", pillLeftOnBus, -pillOverhang)
        end

        node.nameText:ClearAllPoints()
        node.nameText:SetPoint("TOPLEFT", node, "TOPLEFT", textInset, -textInset)
        node.nameText:SetPoint("TOPRIGHT", node, "TOPRIGHT", -textInset, -textInset)
        node.detailText:ClearAllPoints()
        node.detailText:SetPoint("BOTTOMLEFT", node, "BOTTOMLEFT", textInset, textInset)
        node.detailText:SetPoint("BOTTOMRIGHT", node, "BOTTOMRIGHT", -textInset, textInset)
        node.fillBar.track:ClearAllPoints()
        node.fillBar.track:SetPoint("TOPLEFT", node, "TOPLEFT", textInset, -vault.snap(NODE_FILL_BAR_TOP))

        node.nameText:SetText(name)
        if name == S.storage.me then
            node.nameText:SetTextColor(vault.COLOR_TEXT_GOLD[1], vault.COLOR_TEXT_GOLD[2], vault.COLOR_TEXT_GOLD[3])
        else
            node.nameText:SetTextColor(1, 1, 1)
        end

        if S.network.hasRole(name, "storage") then
            local slots, used, keptFree, avail = roomOf(name)
            setFillBar(node.fillBar, nodeWidth - textInset * 2, slots, used, keptFree, avail)
            showFillBar(node.fillBar, true)
            if slots == 0 then
                node.detailText:SetText("No space yet")
                node.detailText:SetTextColor(vault.COLOR_TEXT_MUTED[1], vault.COLOR_TEXT_MUTED[2], vault.COLOR_TEXT_MUTED[3])
            elseif avail == 0 then
                node.detailText:SetText("Full")
                node.detailText:SetTextColor(vault.COLOR_TEXT_FULL[1], vault.COLOR_TEXT_FULL[2], vault.COLOR_TEXT_FULL[3])
            else
                node.detailText:SetText(avail .. " avail.")
                node.detailText:SetTextColor(vault.COLOR_TEXT_AVAIL[1], vault.COLOR_TEXT_AVAIL[2], vault.COLOR_TEXT_AVAIL[3])
            end
        else
            showFillBar(node.fillBar, false)
            node.detailText:SetText(professionNames(name))
            node.detailText:SetTextColor(vault.COLOR_TEXT_PROFESSION[1], vault.COLOR_TEXT_PROFESSION[2], vault.COLOR_TEXT_PROFESSION[3])
        end

        if node.hasRole then
            node.pill.text:SetText(S.network.priority(name, role))
            node:SetAlpha(1)
            node.pill:SetAlpha(1)
            node.wire:SetAlpha(1)
            node.wire:SetColorTexture(vault.COLOR_WIRE_ACTIVE[1], vault.COLOR_WIRE_ACTIVE[2], vault.COLOR_WIRE_ACTIVE[3], 1)
            vault.setBorderColor(node.pill, vault.COLOR_WIRE_ACTIVE)
        else
            node.pill.text:SetText("-")
            node:SetAlpha(DIMMED_ALPHA)
            node.pill:SetAlpha(DIMMED_ALPHA)
            node.wire:SetAlpha(DIMMED_ALPHA)
            node.wire:SetColorTexture(vault.COLOR_WIRE_DIMMED[1], vault.COLOR_WIRE_DIMMED[2], vault.COLOR_WIRE_DIMMED[3], 1)
            vault.setBorderColor(node.pill, vault.COLOR_WIRE_DIMMED)
        end

        if node.hasRole and name == vault.pickedName() then
            vault.setBorderColor(node, vault.COLOR_SELECTED_BORDER)
        else
            vault.setBorderColor(node, vault.COLOR_BOX_BORDER)
        end

        node:Show()
        node.wire:Show()
        node.pill:Show()
        nodeIndex = nodeIndex + 1
    end
    return nodeIndex
end

local function drawNetwork(role)
    local aboveRow = {}
    local belowRow = {}
    for _, name in ipairs(S.network.linked()) do
        if isBelowBus(name) then
            table.insert(belowRow, name)
        else
            table.insert(aboveRow, name)
        end
    end
    sortByPriority(aboveRow, role)
    sortByPriority(belowRow, role)

    for _, node in ipairs(nodes) do
        node:Hide()
        node.wire:Hide()
        node.pill:Hide()
    end
    local nextNodeIndex = placeRow(aboveRow, role, true, 1)
    placeRow(belowRow, role, false, nextNodeIndex)
    nobodyLinkedText:SetShown(#aboveRow + #belowRow == 0)

    if role == "storage" then
        local spaces = 0
        local totalSlots = 0
        local totalAvail = 0
        for _, name in ipairs(S.network.withRole("storage")) do
            for _ in pairs(S.storage.character(name).networkBags) do
                spaces = spaces + 1
            end
            local slots, _, _, avail = roomOf(name)
            totalSlots = totalSlots + slots
            totalAvail = totalAvail + avail
        end
        totalsText:SetText("Spaces  |cffffffff" .. spaces .. "|r      Slots  |cffffffff" .. totalSlots
            .. "|r      Slots avail.  |cff73d9b8" .. totalAvail .. "|r")
        optimizeButton:Show()
    else
        local crafters = S.network.withRole("crafting")
        local professions = {}
        local professionCount = 0
        for _, name in ipairs(crafters) do
            for _, profession in ipairs(S.network.professions(name)) do
                if professions[profession.name] == nil then
                    professions[profession.name] = true
                    professionCount = professionCount + 1
                end
            end
        end
        totalsText:SetText("Crafters  |cffffffff" .. #crafters .. "|r      Professions  |cffffffff" .. professionCount .. "|r")
        optimizeButton:Hide()
    end
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The details panel
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local detailPanel = CreateFrame("Frame", nil, window, "BackdropTemplate")
vault.makeSoftBox(detailPanel, vault.COLOR_PANEL_BACKGROUND, vault.COLOR_PANEL_BORDER, PANEL_EDGE_SIZE)

local detailName = detailPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
detailName:SetPoint("TOPLEFT", detailPanel, "TOPLEFT", DETAIL_INSET, -DETAIL_INSET)

local detailYouTag = detailPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
detailYouTag:SetPoint("LEFT", detailName, "RIGHT", DETAIL_YOU_TAG_GAP, 0)
detailYouTag:SetText("|cffffd100(you)|r")

-- Top right: back to you when it's someone else, Unlink when it's you
local backLink = vault.makeTextLink(detailPanel)
backLink:SetPoint("TOPRIGHT", detailPanel, "TOPRIGHT", -DETAIL_INSET, -DETAIL_BACK_LINK_TOP)
backLink:SetScript("OnClick", function()
    pickedCharacter = nil
    vault.draw()
end)

local unlinkLink = vault.makeTextLink(detailPanel)
unlinkLink:SetPoint("TOPRIGHT", detailPanel, "TOPRIGHT", -DETAIL_INSET, -DETAIL_BACK_LINK_TOP)
unlinkLink:SetScript("OnClick", function()
    S.network.unlink(S.storage.me, ROLE_OF_TAB[currentTab])
end)

-- The link card: you, not linked for the tab's role
local LINK_CARD_WORDS = {
    storage = { text = "Not on the network for storage.", priority = "Storage priority", button = "Link to network" },
    crafting = { text = "Not on the network as a crafter.", priority = "Crafting priority", button = "Link as crafter" },
}

local linkCard = CreateFrame("Frame", nil, detailPanel)
linkCard:SetAllPoints()

local linkCardText = linkCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
linkCardText:SetPoint("TOPLEFT", linkCard, "TOPLEFT", DETAIL_INSET, -DETAIL_FIRST_ROW_TOP)

local linkCardPriority = vault.makeStepper(linkCard, "Priority",
    function()
        S.network.stepPriority(S.storage.me, ROLE_OF_TAB[currentTab], -1)
    end,
    function()
        S.network.stepPriority(S.storage.me, ROLE_OF_TAB[currentTab], 1)
    end)
linkCardPriority:SetPoint("TOPLEFT", linkCardText, "BOTTOMLEFT", 0, -DETAIL_ROW_GAP)

local linkButton = CreateFrame("Button", nil, linkCard, "UIPanelButtonTemplate")
linkButton:SetSize(LINK_BUTTON_WIDTH, LINK_BUTTON_HEIGHT)
linkButton:SetPoint("TOPLEFT", linkCardPriority, "BOTTOMLEFT", 0, -DETAIL_ROW_GAP * 2)
linkButton:SetScript("OnClick", function()
    S.network.link(S.storage.me, ROLE_OF_TAB[currentTab])
end)

local function drawDetailHeader(role)
    local name = vault.pickedName()
    local isYou = name == S.storage.me
    detailName:SetText(name)
    detailYouTag:SetShown(isYou)
    backLink:SetShown(not isYou)
    unlinkLink:SetShown(isYou and S.network.hasRole(name, role))
    vault.setTextLink(backLink, "< Back to " .. S.storage.me, TEXT_LINK_HEIGHT)
    vault.setTextLink(unlinkLink, "Unlink", TEXT_LINK_HEIGHT)
end

local function drawLinkCard(role)
    linkCardText:SetText(LINK_CARD_WORDS[role].text)
    linkCardPriority.label:SetText(LINK_CARD_WORDS[role].priority)
    linkCardPriority.valueText:SetText(S.network.priority(S.storage.me, role))
    linkButton:SetText(LINK_CARD_WORDS[role].button)
end

-- Recipes and Storage: a frame filling the details panel, under the name.
-- The tab's file sets frame.drawDetail(the picked character's name). While
-- it's the tab and the picked character has the tab's role, the frame is
-- shown and drawDetail is called on every draw.
local detailTabs = {} -- [tab name] = frame

function vault.detailTab(tabName)
    local frame = CreateFrame("Frame", nil, detailPanel)
    frame:SetAllPoints()
    detailTabs[tabName] = frame
    return frame
end

-- Main and Stowing: a frame filling everything under the tabs, shown and
-- drawn (drawPage()) while it's the tab
local pageArea = CreateFrame("Frame", nil, window)
local pages = {} -- [tab name] = { frame, drawPage }

function S.storage.page(tabName, drawPage)
    local frame = CreateFrame("Frame", nil, pageArea)
    frame:SetAllPoints()
    pages[tabName] = { frame = frame, drawPage = drawPage }
    return frame
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Layout: every fixed piece on whole screen pixels, each time it opens
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function layOutFixedPieces()
    window:SetSize(vault.snap(WINDOW_WIDTH), vault.snap(WINDOW_HEIGHT))
    snapWindowPosition()
    for _, softBox in ipairs(softBoxes) do
        applySoftBackdrop(softBox)
    end

    local contentLeft = vault.snap(EDGE_PADDING)
    local contentWidth = vault.snap(CONTENT_WIDTH)
    local tabGap = vault.snap(TAB_GAP)
    local tabWidth = vault.snap((contentWidth - tabGap * (#tabButtons - 1)) / #tabButtons)
    for tabIndex, tabButton in ipairs(tabButtons) do
        tabButton:SetSize(tabWidth, vault.snap(TAB_HEIGHT))
        tabButton:ClearAllPoints()
        tabButton:SetPoint("TOPLEFT", window, "TOPLEFT", contentLeft + (tabIndex - 1) * (tabWidth + tabGap), -vault.snap(TABS_TOP))
    end

    local underTabsTop = vault.snap(TABS_TOP) + vault.snap(TAB_HEIGHT) + vault.snap(SECTION_GAP)
    pageArea:SetSize(contentWidth, vault.snap(WINDOW_HEIGHT) - underTabsTop - vault.snap(EDGE_PADDING))
    pageArea:ClearAllPoints()
    pageArea:SetPoint("TOPLEFT", window, "TOPLEFT", contentLeft, -underTabsTop)

    networkPanel:SetSize(contentWidth, vault.snap(NETWORK_PANEL_HEIGHT))
    networkPanel:ClearAllPoints()
    networkPanel:SetPoint("TOPLEFT", window, "TOPLEFT", contentLeft, -underTabsTop)

    busTop = vault.snap(NODE_TOP) + vault.snap(NODE_HEIGHT) + vault.snap(WIRE_LENGTH)
    bus:SetSize(contentWidth - vault.snap(BUS_SIDE_INSET) * 2, vault.snap(BUS_HEIGHT))
    bus:ClearAllPoints()
    bus:SetPoint("TOPLEFT", networkPanel, "TOPLEFT", vault.snap(BUS_SIDE_INSET), -busTop)

    optimizeButton:SetSize(vault.snap(OPTIMIZE_BUTTON_WIDTH), vault.snap(OPTIMIZE_BUTTON_HEIGHT))
    optimizeButton:ClearAllPoints()
    optimizeButton:SetPoint("BOTTOMRIGHT", networkPanel, "BOTTOMRIGHT", -vault.snap(OPTIMIZE_BUTTON_INSET), vault.snap(OPTIMIZE_BUTTON_INSET))

    local detailTop = underTabsTop + vault.snap(NETWORK_PANEL_HEIGHT) + vault.snap(SECTION_GAP)
    detailPanel:SetSize(contentWidth, vault.snap(WINDOW_HEIGHT) - detailTop - vault.snap(EDGE_PADDING))
    detailPanel:ClearAllPoints()
    detailPanel:SetPoint("TOPLEFT", window, "TOPLEFT", contentLeft, -detailTop)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Drawing
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Everything that changes something calls it, through storage.changed()
function vault.draw()
    if not window:IsVisible() then
        return
    end
    drawTabs()
    for tabName, page in pairs(pages) do
        page.frame:SetShown(tabName == currentTab)
        if tabName == currentTab then
            page.drawPage()
        end
    end

    local role = ROLE_OF_TAB[currentTab]
    networkPanel:SetShown(role ~= nil)
    detailPanel:SetShown(role ~= nil)
    if role == nil then
        return
    end
    drawNetwork(role)
    drawDetailHeader(role)
    local name = vault.pickedName()
    local isLinked = S.network.hasRole(name, role)
    linkCard:SetShown(not isLinked)
    if not isLinked then
        drawLinkCard(role)
    end
    for tabName, detailFrame in pairs(detailTabs) do
        local isShown = isLinked and tabName == currentTab
        detailFrame:SetShown(isShown)
        if isShown then
            detailFrame.drawDetail(name)
        end
    end
end

S.storage.onChange(vault.draw)
window:SetScript("OnShow", function()
    measureScreenPixel()
    layOutFixedPieces()
    vault.draw()
end)
window:SetScript("OnHide", function()
    S.requests.sessionGroup = nil
end)
S.register.event("GET_ITEM_INFO_RECEIVED", function()
    vault.draw()
end)

-- With your bags
function S.storage.openWindow()
    OpenAllBags()
    window:Show()
end

function S.storage.toggle()
    if window:IsShown() then
        window:Hide()
    else
        S.storage.openWindow()
    end
end

SLASH_SNUGVAULT1 = "/vault"
SlashCmdList.SNUGVAULT = S.storage.toggle

-- Shift-B, once: after that it's in the game's Key Bindings, yours to change.
-- Says what Shift-B did before, since that's a setting of yours it replaced.
BINDING_NAME_SNUGUX_VAULT = "Open the Vault"
S.register.playerLogin(function()
    if SnugUXStorageDB.vaultKeySet then
        return
    end
    SnugUXStorageDB.vaultKeySet = true
    if GetBindingKey("SNUGUX_VAULT") then
        return
    end
    local was = GetBindingAction("SHIFT-B")
    SetBinding("SHIFT-B", "SNUGUX_VAULT")
    SaveBindings(GetCurrentBindingSet())
    local wasText = ""
    if was ~= "" then
        wasText = " (it was " .. (GetBindingName(was) or was) .. ")"
    end
    print("|cffffd100SnugUX:|r Shift-B opens the Vault" .. wasText .. ".")
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The old look's pieces, for Main, Stowing and the craft preview until
--==#  they're rebuilt in this one
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local OLD_OUTLINE = 2                       -- an edge's thickness
local OLD_GOLD = { 1, 0.82, 0 }
local OLD_PANEL = { 0.13, 0.13, 0.14 }      -- a sunken box's background

-- Drawn where it falls, blurred over the pixels it straddles, rather than
-- snapped. A texture, or every texture of a frame.
function S.storage.soften(region)
    if region:IsObjectType("Texture") then
        region:SetSnapToPixelGrid(false)
        region:SetTexelSnappingBias(0)
        return
    end
    for _, child in ipairs({ region:GetRegions() }) do
        if child:IsObjectType("Texture") then
            S.storage.soften(child)
        end
    end
end

-- An edge round a frame, soft, gold unless given a color. Returns something
-- to :Show() and :Hide().
function S.storage.outline(frame, color)
    color = color or OLD_GOLD
    local edges = {}
    local function edge(firstPoint, secondPoint, width, height)
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(color[1], color[2], color[3], 0.9)
        texture:SetPoint(firstPoint)
        texture:SetPoint(secondPoint)
        if width then
            texture:SetWidth(width)
        else
            texture:SetHeight(height)
        end
        S.storage.soften(texture)
        table.insert(edges, texture)
    end
    edge("TOPLEFT", "TOPRIGHT", nil, OLD_OUTLINE)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, OLD_OUTLINE)
    edge("TOPLEFT", "BOTTOMLEFT", OLD_OUTLINE)
    edge("TOPRIGHT", "BOTTOMRIGHT", OLD_OUTLINE)
    return {
        Show = function() for _, texture in ipairs(edges) do texture:Show() end end,
        Hide = function() for _, texture in ipairs(edges) do texture:Hide() end end,
        SetShown = function(_, shown) for _, texture in ipairs(edges) do texture:SetShown(shown) end end,
    }
end

-- A scroll frame whose bar shows only when there's something to scroll
function S.storage.scrollFrame(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local function showBar()
        scroll.ScrollBar:SetShown(scroll:GetVerticalScrollRange() > 0.5)
    end
    scroll:HookScript("OnScrollRangeChanged", showBar)
    showBar()
    return scroll
end

-- A flat fill behind a frame, soft-edged
function S.storage.backing(frame)
    local fill = frame:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    S.storage.soften(fill)
    return fill
end

-- A sunken box, flat: the game's inset, its marble swapped for one color
function S.storage.inset(parent)
    local box = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    box.Bg:SetColorTexture(OLD_PANEL[1], OLD_PANEL[2], OLD_PANEL[3], 1)
    return box
end
