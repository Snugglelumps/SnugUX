--[[--------------------------------------------------------------------------
    SnugUX :: core.lua

    Core's whole job:

      1. Let modules register themselves.
      2. Hold the saved variables.
      3. Turn declared settings into Blizzard Settings controls.
      4. Run each control's callbacks when it changes.
      5. Call module:enable() at PLAYER_LOGIN.
      6. Open the settings window.

    Three things to know:

        S.controls     the modules, keyed by name -- each module is also
                        its own set of controls, keyed by control name,
                        shown on its group's page (GROUPS, below)
        S.settings     their persistent values
        module         the code that owns a feature

    Startup order:

        files load           modules declare themselves and their settings
        ADDON_LOADED         saved variables exist, controls get built
        PLAYER_LOGIN         module:enable() runs
----------------------------------------------------------------------------]]

local addonName, S = ...
local registerFrame = CreateFrame("Frame")

_G.SnugUX = S

S.core     = {}
S.controls = {}      -- name -> module (each module is also its own page of controls)
S.frames   = {}      -- name -> frame
S.settings = nil     -- set at ADDON_LOADED

S.register = {}

-- textbox rows, sized like Blizzard's checkbox rows
local TEXTBOX_ROW_HEIGHT = 26
local TEXTBOX_WIDTH      = 200
local TEXTBOX_HEIGHT     = 20


S.core.moduleOrder = {}
S.core.root        = nil
S.core.needsReload = false

function S.core.print(...)
    print("|cff66ccffSnugUX|r:", ...)
end


local playerLoginHandlers = {}
local addonLoadedHandlers = {}
local xpEventHandlers = {}

-- files load one at a time and each declares its module up top, so whatever
-- was declared last owns the handlers being registered. nil = core, always on.
local currentModule

local function isOn(module)
    return not module or (S.settings and S.settings[module.name].enabled)
end


function S.register.playerLogin(...)
    for _, fn in ipairs({...}) do
        table.insert(playerLoginHandlers, { fn = fn, module = currentModule })
    end
end

function S.register.addonLoaded(...)
    for _, fn in ipairs({...}) do
        table.insert(addonLoadedHandlers, { fn = fn, module = currentModule })
    end
end

function S.register.event(event, ...)
    if not xpEventHandlers[event] then
        xpEventHandlers[event] = {}
        registerFrame:RegisterEvent(event)
    end

    for _, fn in ipairs({...}) do
        table.insert(xpEventHandlers[event], { fn = fn, module = currentModule })
    end
end
--[[--------------------------------------------------------------------------
    Controls

    A control is created the moment a module declares it, so you can attach
    callbacks at file load. The api files it, you don't name it:

        module:slider("width", { default = 420 })
        S.controls.anchors.width:onChange(update_anchor)    -- the control
        S.settings.anchors.width                            -- its value

    The Blizzard widget behind it isn't built until ADDON_LOADED, when the
    saved variables and the settings page exist. Until then control.setting
    is nil -- read S.settings instead.
----------------------------------------------------------------------------]]


local function addControl(module, key, wtype, def)
    def = def or {}

    if S.controls[module.name][key] then
        error("duplicate setting: " .. module.name .. "." .. key)
    end

    local control = {
        module   = module,
        key      = key,
        wtype    = wtype,
        def      = def,

        setting  = nil,    -- the Blizzard object, set at build time
        handlers = {},
    }

        -- Run fn whenever this setting changes. Returns self so you can chain.
    function control:onChange(...)
        for i = 1, select("#", ...) do
            table.insert(self.handlers, (select(i, ...)))
        end
        return self
    end

    function control:GetValue()
        return self.setting:GetValue()
    end

    function control:SetValue(value)
        self.setting:SetValue(value)
    end

    S.controls[module.name][key] = control
    table.insert(module.items, control)
end

--  The settings window has one page per group, in this order. Each module
--  lives in a group, and a module's files live in modules/<group>/.
local GROUPS = {
    { key = "frames",     title = "Frames" },
    { key = "bars",       title = "Bars" },
    { key = "bags",       title = "Bags" },
    { key = "vault",      title = "Vault" },
    { key = "qol",        title = "Quality of Life" },
    { key = "automation", title = "Automation" },
}

--  name   lowercase, unique. Keys S.controls and S.settings.
--  opts   group    which page it's on, a key from GROUPS
--         title    its name on that page
--         blurb    tooltip on its on/off checkbox
--         default  whether it starts on, true if not given
--         was      { module, key }: an old checkbox this module replaces.
--                  The first time, the module starts on or off as it was.
--
--  Every module gets an on/off checkbox on its group's page, saved as
--  S.settings[name].enabled. Toggling it asks for a reload. While it's off
--  the module's registered handlers don't run.
--
--  Every file declares its module, or says which one it's part of
--  (S.core.partOf), so a file never quietly joins whichever was declared
--  before it.
function S.core.declareModule(name, opts)
    if S.controls[name] then
        error("duplicate module: " .. name)
    end

    local module = {
        name    = name,
        group   = opts.group,
        title   = opts.title or name,
        blurb   = opts.blurb,
        default = opts.default ~= false,
        was     = opts.was,

        items  = {},     -- controls and section headers, in declaration order

        category = nil,  -- its group's page
        layout   = nil,
    }

    --  def   label, tooltip, default, commit ("live" or "reload")
    --        min / max / step    sliders
    --        options             dropdowns: array of strings, or a function
    --                            returning one
    function module:slider(key, def)
        addControl(self, key, "slider", def)
    end

    function module:checkbox(key, def)
        addControl(self, key, "checkbox", def)
    end

    function module:dropdown(key, def)
        addControl(self, key, "dropdown", def)
    end

    -- a line of text, saved as you type. default is a string.
    function module:textbox(key, def)
        addControl(self, key, "textbox", def)
    end

    -- A header above the next declared control.
    function module:section(text)
        table.insert(self.items, { section = text })
    end

    S.controls[name] = module
    currentModule = module

    table.insert(S.core.moduleOrder, module)

    return module
end

-- A file that belongs to a module declared in an earlier file: what it
-- registers is that module's, and it can add settings to that module's.
function S.core.partOf(name)
    currentModule = S.controls[name]
    return currentModule
end


--[[--------------------------------------------------------------------------
    Building the settings page
----------------------------------------------------------------------------]]

local function buildControl(module, control)
    local db  = S.settings[module.name]
    local def = control.def
    local key = control.key

    if db[key] == nil then
        db[key] = def.default
    end

    control.setting = Settings.RegisterAddOnSetting(
        module.category,
        addonName .. "_" .. module.name .. "_" .. key,   -- globally unique id
        key,
        db,
        type(def.default),
        def.label or key,
        def.default
    )

    control.setting:SetValueChangedCallback(function(_, value)
        if def.commit == "reload" then
            S.core.requestReload()
        end

        for i = 1, #control.handlers do
            control.handlers[i](value)
        end
    end)

    if control.wtype == "checkbox" then
        Settings.CreateCheckbox(module.category, control.setting, def.tooltip)

    elseif control.wtype == "slider" then
        local options = Settings.CreateSliderOptions(def.min, def.max, def.step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        Settings.CreateSlider(module.category, control.setting, options, def.tooltip)

    elseif control.wtype == "dropdown" then
        local function getOptions()
            local container = Settings.CreateControlTextContainer()
            local list = def.options

            if type(list) == "function" then
                list = list()
            end

            for i = 1, #list do
                container:Add(list[i], list[i])
            end

            return container:GetData()
        end

        Settings.CreateDropdown(module.category, control.setting, getOptions, def.tooltip)

    elseif control.wtype == "textbox" then
        -- Blizzard has no text box row, so: their plain row (label, tooltip,
        -- hover) with an edit box where a checkbox would sit. Rows are pooled
        -- and handed to other settings, so the box hides when the row is let go.
        local initializer = Settings.CreateElementInitializer("SettingsListElementTemplate", {
            name    = def.label or key,
            tooltip = def.tooltip,
        })

        function initializer:GetExtent()
            return TEXTBOX_ROW_HEIGHT
        end

        function initializer:InitFrame(frame)
            -- the plain row has the mixin's OnLoad but never runs it (only the
            -- templates built on it do), and Init needs what it sets up
            if not frame.cbrHandles then
                frame:OnLoad()
            end
            frame:Init(self)

            if not frame.snugBox then
                frame.snugBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
                frame.snugBox:SetSize(TEXTBOX_WIDTH, TEXTBOX_HEIGHT)
                frame.snugBox:SetPoint("LEFT", frame, "CENTER", -80 + 6, 0) -- 6: the template's left border
                frame.snugBox:SetAutoFocus(false)
                frame.snugBox:SetScript("OnEnterPressed", EditBox_ClearFocus)
            end

            local box = frame.snugBox
            box:SetText(control.setting:GetValue())
            box:SetScript("OnTextChanged", function(_, userInput)
                if userInput then control.setting:SetValue(box:GetText()) end
            end)
            box:Show()
        end

        function initializer:Resetter(frame)
            frame:Release()
            frame.snugBox:Hide()
        end

        module.layout:AddInitializer(initializer)

    else
        error("unknown widget type: " .. tostring(control.wtype))
    end
end

-- A module's on/off checkbox, on its group's page
local function buildModuleToggle(module, label)
    local setting = Settings.RegisterAddOnSetting(
        module.category,
        addonName .. "_" .. module.name .. "_enabled",
        "enabled",
        S.settings[module.name],
        "boolean",
        label,
        module.default
    )
    setting:SetValueChangedCallback(S.core.requestReload)

    Settings.CreateCheckbox(module.category, setting, module.blurb)
end

-- The module's saved table, and whether it's on: as it was saved, else as
-- the old checkbox it replaces was, else its default
local function loadModuleSettings(module)
    local db = S.settings[module.name] or {}
    S.settings[module.name] = db
    if db.enabled ~= nil then return end

    local old = module.was and S.settings[module.was[1]]
    if old and old[module.was[2]] ~= nil then
        db.enabled = old[module.was[2]] == true
    else
        db.enabled = module.default
    end
end

-- One page per group. Modules with no settings come first, a checkbox each.
-- Then each module with settings gets a header, its on/off checkbox and its
-- settings. Settings are built whether the module's on or off, so other
-- modules can always read them.
local function buildGroupPage(group)
    local category, layout = Settings.RegisterVerticalLayoutSubcategory(S.core.root, group.title)
    group.category = category

    local modules = {}
    for _, module in ipairs(S.core.moduleOrder) do
        if module.group == group.key then
            module.category, module.layout = category, layout
            table.insert(modules, module)
        end
    end

    for _, module in ipairs(modules) do
        if #module.items == 0 then buildModuleToggle(module, module.title) end
    end

    for _, module in ipairs(modules) do
        if #module.items > 0 then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(module.title))
            buildModuleToggle(module, "Enabled")
            for _, item in ipairs(module.items) do
                if item.section then
                    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(item.section))
                else
                    buildControl(module, item)
                end
            end
        end
    end
end


--[[--------------------------------------------------------------------------
    Startup
----------------------------------------------------------------------------]]


registerFrame:RegisterEvent("ADDON_LOADED")
registerFrame:RegisterEvent("PLAYER_LOGIN")

registerFrame:SetScript("OnEvent", function(_, event, ...)
    local arg1 = ...

    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end

        SnugUXDB = SnugUXDB or {}
        S.settings = SnugUXDB

        local rootLayout
        S.core.root, rootLayout = Settings.RegisterVerticalLayoutCategory("SnugUX")
        Settings.RegisterAddOnCategory(S.core.root)

        rootLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Pick a page under SnugUX on the left"))

        for _, module in ipairs(S.core.moduleOrder) do
            loadModuleSettings(module)
        end
        for _, group in ipairs(GROUPS) do
            buildGroupPage(group)
        end

        for i = 1, #addonLoadedHandlers do
            local handler = addonLoadedHandlers[i]
            if isOn(handler.module) then handler.fn() end
        end

    elseif event == "PLAYER_LOGIN" then

        for i = 1, #S.core.moduleOrder do
            local module = S.core.moduleOrder[i]
            if module.enable and isOn(module) then
                module:enable()
            end
        end

        for i = 1, #playerLoginHandlers do
            local handler = playerLoginHandlers[i]
            if isOn(handler.module) then handler.fn() end
        end
    end

    local list = xpEventHandlers[event]

    if list then
        for i = 1, #list do
            local handler = list[i]
            if isOn(handler.module) then handler.fn(event, ...) end
        end
    end
end)


--[[--------------------------------------------------------------------------
    Edit Mode layouts

    C_EditMode.GetLayouts() hands back a fresh copy every call. Its layouts
    list skips the presets, but activeLayout counts them.
----------------------------------------------------------------------------]]

-- the active layout out of layoutInfo, nil on a preset (cant save to those anyway)
function S.core.activeLayout(layoutInfo)
    local presets = #EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    return layoutInfo.layouts[layoutInfo.activeLayout - presets]
end

function S.core.layoutIsCustom()
    return S.core.activeLayout(C_EditMode.GetLayouts()) ~= nil
end

-- a frame's entry in a layout
function S.core.findSystem(layout, frame)
    for _, system in ipairs(layout.systems) do
        if system.system == frame.system and system.systemIndex == frame.systemIndex then
            return system
        end
    end
end

-- one { setting, value } entry out of that system's settings
function S.core.findSetting(system, setting)
    for _, entry in ipairs(system.settings) do
        if entry.setting == setting then
            return entry
        end
    end
end

-- edit mode is set up and we're not in combat
function S.core.editModeReady()
    return not InCombatLockdown() and EditModeManagerFrame.accountSettings ~= nil
end

-- write a frame into the layout the same way blizzard does when you place it
-- by hand: ONE point plus its size settings. edit mode only understands one
-- point, a second one (anchorInfo2) never gets cleared and stretches the frame.
-- blizzards layout must NEVER name our frames either, edit mode looks them up
-- as globals we created and that taints it (export/share breaks). UIParent only.
local function saveLayout(frame, rect, sizes)
    if not S.core.editModeReady() then return end

    local layoutInfo = C_EditMode.GetLayouts()
    local layout = S.core.activeLayout(layoutInfo)
    if not layout then return end

    local system = S.core.findSystem(layout, frame)
    if not system then return end

    -- SaveLayouts taints blizzards copy of the layout (breaks export/share),
    -- so only save when something actually changed. after the first time it
    -- basically never does.
    local changed = false

    local current = system.anchorInfo
    if system.isInDefaultPosition or system.anchorInfo2 or not current
       or current.point ~= "BOTTOMLEFT"
       or current.relativeTo ~= "UIParent"
       or current.relativePoint ~= rect.corner
       or math.abs(current.offsetX - rect.x) > 0.1   -- blizzard rounds these
       or math.abs(current.offsetY - rect.y) > 0.1 then
        system.anchorInfo = {
            point = "BOTTOMLEFT",
            relativeTo = "UIParent",
            relativePoint = rect.corner,
            offsetX = rect.x,
            offsetY = rect.y,
        }
        system.anchorInfo2 = nil   -- leftover from when we pinned two corners
        system.isInDefaultPosition = false
        changed = true
    end

    for setting, value in pairs(sizes) do
        local entry = S.core.findSetting(system, setting)

        if not entry then
            table.insert(system.settings, { setting = setting, value = value })
            changed = true
        elseif entry.value ~= value then
            entry.value = value
            changed = true
        end
    end

    if changed then
        C_EditMode.SaveLayouts(layoutInfo)
    end
end

-- save a frame at rect into the layout, debounced so dragging a slider
-- doesnt save fifty times. sizes is { [setting enum] = value }.
function S.core.injectLayout(frame, rect, sizes)
    if frame.snugTimer then
        frame.snugTimer:Cancel()
    end

    frame.snugTimer = C_Timer.NewTimer(0.5, function()
        saveLayout(frame, rect, sizes)
    end)
end

--[[--------------------------------------------------------------------------
    Reload button

    Lives next to the settings Close button, only shows once something
    asked for a reload. needsReload sticks around for the whole session, so
    closing settings without reloading still shows it next time.
----------------------------------------------------------------------------]]

local reloadButton

local function updateReloadButton()
    if not reloadButton then return end
    reloadButton:SetShown(S.core.needsReload)
end

function S.core.requestReload()
    S.core.needsReload = true
    updateReloadButton()
end

local function createReloadButton()
    local closeButton = SettingsPanel.CloseButton

    reloadButton = CreateFrame("Button", nil, SettingsPanel, "UIPanelButtonTemplate")
    reloadButton:SetSize(closeButton:GetSize())
    reloadButton:SetPoint("RIGHT", closeButton, "LEFT", -4, 0)
    reloadButton:SetText("Reload UI")
    reloadButton:SetScript("OnClick", ReloadUI)

    SettingsPanel:HookScript("OnShow", updateReloadButton)
    updateReloadButton()
end
S.register.playerLogin(createReloadButton)

--[[--------------------------------------------------------------------------
    Opening the window
----------------------------------------------------------------------------]]

-- name: a group or a module, which opens its group's page. Nothing or
-- anything else: the main page.
function S.core.openSettings(name)
    local target = S.core.root

    for _, group in ipairs(GROUPS) do
        if group.key == name then target = group.category end
    end
    local module = S.controls[name]
    if module and module.category then
        target = module.category
    end

    Settings.OpenToCategory(target:GetID())
end

SLASH_SNUGUX1 = "/sux"
SLASH_SNUGUX2 = "/snug"

SlashCmdList.SNUGUX = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")

    if msg == "" then
        S.core.openSettings()
    else
        S.core.openSettings(msg)
    end
end