--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Zygor map clicks
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- A checkbox in the world map's bottom-left corner: whether shift-clicking the
-- map sets a Zygor waypoint. Off, the map ignores Zygor on shift-click; its
-- guides still set their own waypoints as always. Starts off, remembered.
--
-- How: Zygor checks the map for shift-clicks every frame, but skips that
-- whenever its OverlayProvider has an onCanvasClickHandler. That's where its
-- newer click handler would live, and Zygor turned that one off in 11.0
-- (taint), so the field is only ever empty. Setting it is the off switch.
-- Nothing of Zygor's is edited, so its updates don't undo this.

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("zygormap", {
    group = "qol",
    title = "Zygor Map Clicks",
    blurb = "A checkbox on the world map that turns Zygor's shift-click waypoints on or off.",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Zygor's map overlay, or nil when Zygor isn't loaded
local function overlay()
    local zgv = ZygorGuidesViewer
    return zgv and zgv.Pointer and zgv.Pointer.OverlayProvider
end

local function apply()
    overlay().onCanvasClickHandler = (not S.settings.zygormap.clicks) or nil
end

local function addCheckbox()
    local box = CreateFrame("CheckButton", nil, WorldMapFrame, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("BOTTOMLEFT", WorldMapFrame.ScrollContainer, "BOTTOMLEFT", 4, 4)
    box:SetFrameLevel(WorldMapFrame.ScrollContainer:GetFrameLevel() + 100)   -- over the map's pins
    box:SetChecked(S.settings.zygormap.clicks == true)

    local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", box, "RIGHT", 2, 0)
    label:SetText("Zygor waypoint on shift-click")
    label:SetShadowOffset(1, -1)

    box:SetScript("OnClick", function(self)
        S.settings.zygormap.clicks = self:GetChecked()
        apply()
    end)
end

-- No Zygor, nothing to switch
local function setUp()
    if overlay() == nil then return end
    apply()
    addCheckbox()
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.playerLogin(setUp)
