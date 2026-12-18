--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  globals/
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

local INSET = 2

-- content files (content/*.lua) register themselves here, see S.anchors.register
S.anchors = { available = {} }

-- "None" plus whatever content has registered itself
local function contentOptions()
    local names = {}

    for name in pairs(S.anchors.available) do
        table.insert(names, name)
    end

    table.sort(names)
    table.insert(names, 1, "None")
    return names
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.declareModule("anchors", {
    group = "frames",
    title = "Anchors",
    blurb = "Regions at the bottom corners that other frames attach to.",
})

module:section("Size")

module:slider("width", {
    label   = "Width",
    tooltip = "How wide both regions are.",
    default = 430,
    min     = 100,
    max     = 1200,
    step    = 10,
})

module:slider("height", {
    label   = "Height",
    tooltip = "How tall both regions are.",
    default = 210,
    min     = 50,
    max     = 600,
    step    = 10,
})


module:section("Content")

module:dropdown("leftContent", {
    label   = "Left Region",
    tooltip = "What fills the bottom left region.",
    default = "Chat",
    options = contentOptions,
})

module:dropdown("rightContent", {
    label   = "Right Region",
    tooltip = "What fills the bottom right region.",
    default = "Damage Meter",
    options = contentOptions,
})

module:section("Visuals")

module:slider("anchorAlpha", {
    label   = "Opacity",
    tooltip = "How opaque the Anchors are.",
    default = 0.5,
    min     = 0,
    max     = 1,
    step    = 0.01,
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Utilities
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- content calls this from its own file to show up in the dropdowns.
--  name     what the dropdown shows, registering the same name again replaces it
--  content  offsets   { top, right, bottom, left }, pixels to pull in from the region's edges
--           place     function(rect), put yourself there. rect is
--                     { corner, x, y, width, height } -- x, y is your bottom left,
--                     measured from that corner of the screen
function S.anchors.register(name, content)
    S.anchors.available[name] = content
end

-- the region as plain numbers, pulled in by the content's offsets.
-- content only ever gets these, never our frame.
local function rect(region, offsets)
    local corner, _, _, x, y = region:GetPoint(1)
    local width, height = region:GetSize()

    -- right regions hang off BOTTOMRIGHT, so x is their right edge. we want the left.
    if corner == "BOTTOMRIGHT" then
        x = x - width
    end

    return {
        corner = corner,
        x      = x + offsets.left,
        y      = y + offsets.bottom,
        width  = math.floor(width - offsets.left - offsets.right),
        height = math.floor(height - offsets.top - offsets.bottom),
    }
end

local function createAnchor(globalName, corner)
    local frame = CreateFrame("Frame", globalName, UIParent)

    frame:SetFrameStrata("BACKGROUND")
    frame:SetPoint(corner, UIParent, corner)

    -- frames cant hold a color on their own, so one flat texture edge to edge
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints()

    -- a shelf along the top: one real pixel, strong at the screen's corner, fading out
    -- towards the middle. Blue on the left, violet on the right, like the xp bar's fill.
    -- PixelUtil makes it one screen pixel at any UI scale. Snapping off so it doesn't smear.
    local shelf = frame:CreateTexture(nil, "BORDER")
    shelf:SetTexture("Interface\\Buttons\\WHITE8X8")
    shelf:SetPoint("TOPLEFT")
    shelf:SetPoint("TOPRIGHT")
    PixelUtil.SetHeight(shelf, 1)
    shelf:SetSnapToPixelGrid(false)
    shelf:SetTexelSnappingBias(0)

    if corner == "BOTTOMLEFT" then
        shelf:SetGradient("HORIZONTAL", CreateColor(0.337, 0.388, 1.000, 0.55), CreateColor(0.337, 0.388, 1.000, 0))
    else
        shelf:SetGradient("HORIZONTAL", CreateColor(0.776, 0.380, 1.000, 0), CreateColor(0.776, 0.380, 1.000, 0.55))
    end

    -- and one up the inside edge, strong at the bottom, fading out towards the top.
    -- The two shelves meet at the top inner corner, where both have faded to nothing.
    local post = frame:CreateTexture(nil, "BORDER")
    post:SetTexture("Interface\\Buttons\\WHITE8X8")
    PixelUtil.SetWidth(post, 1)
    post:SetSnapToPixelGrid(false)
    post:SetTexelSnappingBias(0)

    -- Vertical gradients go bottom colour, then top colour
    if corner == "BOTTOMLEFT" then
        post:SetPoint("TOPRIGHT")
        post:SetPoint("BOTTOMRIGHT")
        post:SetGradient("VERTICAL", CreateColor(0.337, 0.388, 1.000, 0.55), CreateColor(0.337, 0.388, 1.000, 0))
    else
        post:SetPoint("TOPLEFT")
        post:SetPoint("BOTTOMLEFT")
        post:SetGradient("VERTICAL", CreateColor(0.776, 0.380, 1.000, 0.55), CreateColor(0.776, 0.380, 1.000, 0))
    end

    return frame
end

StaticPopupDialogs["SNUGUX_DEFAULT_LAYOUT_WARNING"] = {
    text = "Anchors are enabled, but you're on a default layout. Switch to a custom layout for this addon to work.",
    button1 = "Okay",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function warnIfDefaultLayout()
    if not S.core.layoutIsCustom() then
        StaticPopup_Show("SNUGUX_DEFAULT_LAYOUT_WARNING")
    end
end


S.frames.leftAnchor = createAnchor("SnugUXLeftAnchor", "BOTTOMLEFT")
S.frames.rightAnchor = createAnchor("SnugUXRightAnchor", "BOTTOMRIGHT")

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  actual work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function _updateAnchorPosition()
    local left  = S.frames.leftAnchor
    local right = S.frames.rightAnchor

    local control = S.settings.anchors

    local width = control.width
    local height = control.height


    if not S.core.layoutIsCustom() then
        left:Hide()
        right:Hide()
        return
    end

    left:SetSize(width, height)
    right:SetSize(width, height)

    left:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", INSET, INSET)
    right:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -INSET, INSET)

    left:Show()
    right:Show()
end


local function _updateAnchorAppearance()
    if not S.core.layoutIsCustom() then return end

    local left  = S.frames.leftAnchor
    local right = S.frames.rightAnchor

    local alpha = S.settings.anchors.anchorAlpha

    left.bg:SetColorTexture(0, 0, 0, alpha)
    right.bg:SetColorTexture(0, 0, 0, alpha)
end


-- look up whatever each dropdown picked and hand it its rectangle
local function _placeContent()
    if not S.core.layoutIsCustom() or not S.core.editModeReady() then return end

    local regions = {
        leftContent  = S.frames.leftAnchor,
        rightContent = S.frames.rightAnchor,
    }

    for setting, region in pairs(regions) do
        local content = S.anchors.available[S.settings.anchors[setting]]

        if content then
            content.place(rect(region, content.offsets))
        end
    end
end


local function updateAnchors()
    _updateAnchorAppearance()
    _updateAnchorPosition()
    _placeContent()
end

local function validateLeftControl()
    if S.settings.anchors.leftContent == S.settings.anchors.rightContent then
        S.controls.anchors.rightContent:SetValue("None")
    end
end

local function validateRightControl()
    if S.settings.anchors.rightContent == S.settings.anchors.leftContent then
        S.controls.anchors.leftContent:SetValue("None")
    end
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.controls.anchors.width:onChange(updateAnchors)
S.controls.anchors.height:onChange(updateAnchors)
S.controls.anchors.anchorAlpha:onChange(updateAnchors)

S.controls.anchors.leftContent:onChange(
    updateAnchors,
    validateLeftControl
)
S.controls.anchors.rightContent:onChange(
    updateAnchors,
    validateRightControl
)

S.register.playerLogin(function()
    updateAnchors()

    hooksecurefunc(EditModeManagerFrame, "ExitEditMode", updateAnchors)
    hooksecurefunc(EditModeManagerFrame, "ExitEditMode", warnIfDefaultLayout)
end)

-- On a fresh start the layouts aren't loaded yet at login, so a custom one
-- looks like a default. This fires once they are, and whenever they change.
S.register.event("EDIT_MODE_LAYOUTS_UPDATED", function()
    updateAnchors()
    warnIfDefaultLayout()
end)

