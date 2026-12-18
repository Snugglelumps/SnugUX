--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags: Utilities
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("bags")

-- The Utilities page of the bag window's side (bags.lua): a list of tools in
-- a sunken box. Click one and it opens in the list's place, at its own size,
-- with a word at the top back to the list: the quest item check
-- (questcheck.lua) and the vendor check (vendorcheck.lua). Picking Utilities along the side's
-- top always shows the list.

local LIST_WIDTH = 284  -- like Sort and Delete
local HEADER = 24       -- the line above, like Sort's hint line
local ROW_HEIGHT = 40
local ROW_ICON = 28
local ROW_INSET = 8     -- the rows from the box's edges

local page = S.bags.newPage("Utilities", LIST_WIDTH)

local hint = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hint:SetPoint("TOPLEFT", 4, -6)
hint:SetText("Click one to open it.")

local back = CreateFrame("Button", nil, page)
back:SetNormalFontObject(GameFontNormalSmall)
back:SetHighlightFontObject(GameFontHighlightSmall)
back:SetText("< Utilities")
back:SetSize(back:GetFontString():GetStringWidth(), HEADER - 8)
back:SetPoint("TOPLEFT", 4, -4)
back:Hide()

-- The Auction House's list background, like Sort's boxes
local listBox = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
listBox:SetPoint("TOPLEFT", 0, -HEADER)
listBox:SetPoint("BOTTOMRIGHT")
local art = listBox:CreateTexture(nil, "BACKGROUND", nil, 2)
art:SetAtlas("auctionhouse-background-index")
art:SetPoint("TOPLEFT", 3, -3)
art:SetPoint("BOTTOMRIGHT", -3, 3)

local utilities = {}    -- in the order they're listed

-- Shows one tool at its size, or nil for the list
local function open(utility)
    hint:SetShown(utility == nil)
    listBox:SetShown(utility == nil)
    back:SetShown(utility ~= nil)
    for _, other in ipairs(utilities) do other:SetShown(other == utility) end
    if utility == nil then
        page:SetWidth(LIST_WIDTH)
        page.minHeight = 0
    else
        page:SetWidth(utility.width)
        page.minHeight = utility.minHeight
    end
    S.bags.showPage(page) -- slides to the new width and grows to the new height
end

back:SetScript("OnClick", function() open(nil) end)
page.tab:HookScript("OnClick", function() open(nil) end)

-- A tool, and its row in the list, after the ones before it. It's width wide,
-- and the window grows to give the page minHeight. The tool fills the page
-- under the top line.
function S.bags.newUtility(name, icon, blurb, width, minHeight)
    local utility = CreateFrame("Frame", nil, page)
    utility:SetPoint("TOPLEFT", 0, -HEADER)
    utility:SetPoint("BOTTOMRIGHT")
    utility:Hide()
    utility.width = width
    utility.minHeight = minHeight

    local row = CreateFrame("Button", nil, listBox)
    row:SetSize(LIST_WIDTH - 2 * ROW_INSET, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", ROW_INSET, -ROW_INSET - #utilities * ROW_HEIGHT)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetAtlas("auctionhouse-ui-row-highlight")
    hover:SetBlendMode("ADD")

    local rowIcon = row:CreateTexture(nil, "ARTWORK")
    rowIcon:SetSize(ROW_ICON, ROW_ICON)
    rowIcon:SetPoint("LEFT", 4, 0)
    rowIcon:SetTexture(icon)
    rowIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local rowName = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rowName:SetPoint("TOPLEFT", rowIcon, "TOPRIGHT", 8, -1)
    rowName:SetText(name)

    local rowBlurb = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rowBlurb:SetPoint("BOTTOMLEFT", rowIcon, "BOTTOMRIGHT", 8, 1)
    rowBlurb:SetText(blurb)

    row:SetScript("OnClick", function() open(utility) end)

    table.insert(utilities, utility)
    return utility
end

-- Out to this tool, opening the bags if they're shut
function S.bags.showUtility(utility)
    OpenAllBags()
    open(utility)
end
