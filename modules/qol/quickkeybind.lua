--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  /kb: Quick Keybind Mode
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("quickkeybind", {
    group = "qol",
    title = "/kb for Quick Keybind",
    blurb = "/kb opens Blizzard's Quick Keybind Mode, and saves your bindings when you close it.",
})

local BINDING_UI_ADDONS = { "Blizzard_QuickKeybind", "Blizzard_BindingUI", "Blizzard_Settings" }

local keybindHooked = false

local function loadBindingUI()
    if QuickKeybindFrame then
        return true
    end

    for _, addon in ipairs(BINDING_UI_ADDONS) do
        C_AddOns.LoadAddOn(addon)
        if QuickKeybindFrame then
            return true
        end
    end

    return QuickKeybindFrame ~= nil
end

local function hookQuickKeybindFrame()
    if keybindHooked then return end
    keybindHooked = true

    QuickKeybindFrame:HookScript("OnHide", function()
        SaveBindings(GetCurrentBindingSet())
    end)
end

local function enterQuickKeybindMode()
    if InCombatLockdown() then
        S.core.print("Can't change keybindings during combat.")
        return
    end

    if not loadBindingUI() then
        S.core.print("Quick Keybind Mode isn't available.")
        return
    end

    hookQuickKeybindFrame()
    ShowUIPanel(QuickKeybindFrame)
end

-- At login, so with the module off there's no /kb
S.register.playerLogin(function()
    SLASH_SNUGUXKEYBIND1 = "/kb"
    SlashCmdList.SNUGUXKEYBIND = enterQuickKeybindMode
end)
