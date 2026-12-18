--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Globals, locals, you name it
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- what the dropdowns show -> the actual frame. bars 1 and 2 are off limits.
local BARS = {
    ["Action Bar 3"] = "MultiBarBottomRight",
    ["Action Bar 4"] = "MultiBarRight",
    ["Action Bar 5"] = "MultiBarLeft",
    ["Action Bar 6"] = "MultiBar5",
    ["Action Bar 7"] = "MultiBar6",
    ["Action Bar 8"] = "MultiBar7",
}

local BAR_OPTIONS = {
    "Action Bar 3",
    "Action Bar 4",
    "Action Bar 5",
    "Action Bar 6",
    "Action Bar 7",
    "Action Bar 8",
}

local SLOTS = { "bar1", "bar2", "bar3" }

-- the windows the bars tag along with. both are load on demand.
local HOSTS = { "PlayerSpellsFrame", "CollectionsJournal" }

local BUTTONS     = 12   -- per bar
local BUTTON_SIZE = 36
local BUTTON_GAP  = 4    -- between buttons inside a bar
local PADDING     = 10   -- container edge -> buttons
local BAR_GAP     = 10   -- between bars

-- borrowed from the xp bar so it all feels like one thing
local borderTop    = CreateColor(0.337, 0.388, 1.000, 1)   -- #5663FF
local borderBottom = CreateColor(0.776, 0.380, 1.000, 1)   -- #C661FF

local container

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.declareModule("spellbookbars", {
    group = "bars",
    title = "Spellbook Bars",
    blurb = "Action bars that only show up next to the spellbook.",
})

module:section("Bars")

module:slider("count", {
    label   = "Number of Bars",
    tooltip = "How many bars sit next to the spellbook.",
    default = 3,
    min     = 1,
    max     = 3,
    step    = 1,
    commit  = "reload",
})

module:slider("columns", {
    label   = "Columns per Bar",
    tooltip = "Wrap each bar's 12 buttons into more columns so the whole thing is shorter.",
    default = 2,
    min     = 1,
    max     = 3,
    step    = 1,
})

-- reload on these too, a bar we let go of keeps our hide driver until then

module:dropdown("bar1", {
    label   = "Column 1",
    tooltip = "Which action bar sits closest to the spellbook.",
    default = "Action Bar 6",
    options = BAR_OPTIONS,
    commit  = "reload",
})

module:dropdown("bar2", {
    label   = "Column 2",
    tooltip = "Which action bar sits in the second column.",
    default = "Action Bar 7",
    options = BAR_OPTIONS,
    commit  = "reload",
})

module:dropdown("bar3", {
    label   = "Column 3",
    tooltip = "Which action bar sits in the third column.",
    default = "Action Bar 8",
    options = BAR_OPTIONS,
    commit  = "reload",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Respect my utillitaaahhh
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- the bars we've actually taken, in slot order
local function chosenBars()
    local control = S.settings.spellbookbars
    local bars = {}

    for i = 1, control.count do
        table.insert(bars, _G[BARS[control[SLOTS[i]]]])
    end

    return bars
end

local function firstFreeBar()
    local control = S.settings.spellbookbars

    for _, option in ipairs(BAR_OPTIONS) do
        local taken = false

        for _, slot in ipairs(SLOTS) do
            if control[slot] == option then
                taken = true
            end
        end

        if not taken then return option end
    end
end

-- same bar in two slots? bump the other slot to something unused
local function validateSlot(changed)
    local control = S.settings.spellbookbars

    for _, slot in ipairs(SLOTS) do
        if slot ~= changed and control[slot] == control[changed] then
            S.controls.spellbookbars[slot]:SetValue(firstFreeBar())
        end
    end
end

-- 1px line, colored however the caller wants
local function line(parent, layer)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    return tex
end

-- put a frame at x, y (from the container's top left, in container pixels).
-- the buttons live on their bars and can be scaled differently, so we
-- convert everything into the frame's own units first.
local function place(frame, x, y, size)
    local containerScale = container:GetEffectiveScale()

    if size then
        local parentScale = frame:GetParent():GetEffectiveScale()
        frame:SetScale(size * containerScale / (frame:GetWidth() * parentScale))
    end

    local k = containerScale / frame:GetEffectiveScale()

    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", container, "TOPLEFT", x * k, -y * k)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  WORK: Spellbook Bars
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function createContainer()
    -- free floating now, refresh() decides who we stick to
    container = CreateFrame("Frame", "SnugUXSpellbookBars", UIParent)
    container:SetFrameStrata("LOW")
    container:Hide()

    container.bg = container:CreateTexture(nil, "BACKGROUND")
    container.bg:SetAllPoints()

    -- border: solid caps, gradient down the sides
    local top = line(container, "BORDER")
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(1)
    top:SetVertexColor(borderTop:GetRGBA())

    local bottom = line(container, "BORDER")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(1)
    bottom:SetVertexColor(borderBottom:GetRGBA())

    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local edge = line(container, "BORDER")
        edge:SetPoint("TOP" .. side)
        edge:SetPoint("BOTTOM" .. side)
        edge:SetWidth(1)
        edge:SetGradient("VERTICAL", borderBottom, borderTop)
    end
end

-- straight up steals the anchors' opacity so everything matches
local function updateBackground()
    if not container then return end
    container.bg:SetColorTexture(0, 0, 0, S.settings.anchors.anchorAlpha)
end


-- the actual layout. bars sit side by side, each one a little grid that
-- fills top to bottom, then the next column. container hugs the result.
local function layoutBars()
    if InCombatLockdown() or not container then return end

    local bars = chosenBars()
    local cols = S.settings.spellbookbars.columns
    local rows = math.ceil(BUTTONS / cols)
    local step = BUTTON_SIZE + BUTTON_GAP

    local barWidth = cols * step - BUTTON_GAP

    container:SetSize(
        PADDING * 2 + #bars * barWidth + (#bars - 1) * BAR_GAP,
        PADDING * 2 + rows * step - BUTTON_GAP
    )

    for b, bar in ipairs(bars) do
        local barX = PADDING + (b - 1) * (barWidth + BAR_GAP)

        place(bar, barX, PADDING)

        for i = 1, BUTTONS do
            local button = _G[bar:GetName() .. "Button" .. i]
            local col = math.floor((i - 1) / rows)
            local row = (i - 1) % rows

            place(button, barX + col * step, PADDING + row * step, BUTTON_SIZE)
        end
    end
end


local function showSpellbookBars()
    if InCombatLockdown() then return end

    for _, bar in ipairs(chosenBars()) do
        UnregisterStateDriver(bar, "visibility")
        bar:Show()
    end

    layoutBars()
end

local function hideSpellbookBars()
    for _, bar in ipairs(chosenBars()) do
        RegisterStateDriver(bar, "visibility", "hide")
    end
end

-- whichever open host reaches furthest right, so we never sit on top of the other one
local function currentHost()
    local best, bestRight

    for _, name in ipairs(HOSTS) do
        local frame = _G[name]

        if frame and frame:IsShown() and frame:GetRight() then
            local right = frame:GetRight() * frame:GetEffectiveScale()

            if not best or right > bestRight then
                best, bestRight = frame, right
            end
        end
    end

    return best
end

local function refresh()
    if InCombatLockdown() or not container then return end
    if EditModeManagerFrame:IsEditModeActive() then return end -- edit mode does its own thing

    local host = currentHost()

    if host then
        container:ClearAllPoints()
        container:SetPoint("TOPLEFT", host, "TOPRIGHT", 2, 0)
        container:Show()
        showSpellbookBars()
    else
        container:Hide()
        hideSpellbookBars()
    end
end

-- blizzard shuffles panels around right after they show, so wait a frame
-- before deciding who's rightmost
local function deferredRefresh()
    C_Timer.After(0, refresh)
end


-- edit mode "Bar Visible" has to be Always for our bars, otherwise blizzard
-- hides them behind our back (spellbook just happened to override it)
local function forceAlwaysVisible()
    if InCombatLockdown() then return end

    local layoutInfo = C_EditMode.GetLayouts()
    local layout = S.core.activeLayout(layoutInfo)
    if not layout then return end

    local always = Enum.ActionBarVisibleSetting.Always
    local changed = false

    for _, bar in ipairs(chosenBars()) do
        local system = S.core.findSystem(layout, bar)
        local entry = system and S.core.findSetting(system, Enum.EditModeActionBarSetting.VisibleSetting)

        if entry and entry.value ~= always then
            entry.value = always
            changed = true
        end
    end

    if changed then
        C_EditMode.SaveLayouts(layoutInfo)
        S.core.requestReload()
        S.core.print("set your spellbook bars to always visible in Edit Mode, reload to apply.")
    end
end

local function hookSpellbook()
    createContainer()
    updateBackground()

    hideSpellbookBars()
    hooksecurefunc(EditModeManagerFrame, "EnterEditMode", showSpellbookBars)
    hooksecurefunc(EditModeManagerFrame, "ExitEditMode", refresh)
    hooksecurefunc(EditModeManagerFrame, "ExitEditMode", forceAlwaysVisible)

    -- hosts are load on demand, keep looking until we've hooked them all
    local hooked = {}
    local ticker
    ticker = C_Timer.NewTicker(.1, function()
        local done = true

        for _, name in ipairs(HOSTS) do
            local frame = _G[name]

            if frame and not hooked[name] then
                hooked[name] = true
                frame:HookScript("OnShow", deferredRefresh)
                frame:HookScript("OnHide", deferredRefresh)
                deferredRefresh()
            end

            if not hooked[name] then done = false end
        end

        if done then ticker:Cancel() end
    end)

    -- blizzard re-lays out its bars whenever edit mode pokes them. we go after.
    for _, bar in ipairs(chosenBars()) do
        if bar.UpdateGridLayout then
            hooksecurefunc(bar, "UpdateGridLayout", layoutBars)
        end

        -- blizzard hides bars on its own sometimes (mounting, for one). if
        -- that happens while we're showing, put them back next frame.
        -- container check keeps our own hide from looping.
        local function reshow()
            if container:IsShown() then deferredRefresh() end
        end

        hooksecurefunc(bar, "Hide", reshow)
        hooksecurefunc(bar, "SetShown", function(_, shown)
            if not shown then reshow() end
        end)
    end
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.controls.spellbookbars.bar1:onChange(function() validateSlot("bar1") end)
S.controls.spellbookbars.bar2:onChange(function() validateSlot("bar2") end)
S.controls.spellbookbars.bar3:onChange(function() validateSlot("bar3") end)

S.controls.spellbookbars.columns:onChange(layoutBars)

S.controls.anchors.anchorAlpha:onChange(updateBackground)

S.register.playerLogin(hookSpellbook)

-- opened/closed a book mid fight? catch up once it's over
S.register.event("PLAYER_REGEN_ENABLED", refresh)

-- fires at login once layouts exist, and whenever they change
S.register.event("EDIT_MODE_LAYOUTS_UPDATED", forceAlwaysVisible)
