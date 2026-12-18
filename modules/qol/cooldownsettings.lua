--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  /cd: cooldown settings
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("cooldownsettings", {
    group = "qol",
    title = "/cd for Cooldown Settings",
    blurb = "/cd opens or shuts Blizzard's Advanced Cooldown Settings window.",
})

-- In combat it waits, and opens once combat's over.
local cooldownsQueued = false

local function toggleCooldownSettings()
    if InCombatLockdown() then
        cooldownsQueued = true
        S.core.print("Cooldown settings will open when combat ends.")
        return
    end
    CooldownViewerSettings:TogglePanel()
end

-- At login, so with the module off there's no /cd
S.register.playerLogin(function()
    SLASH_SNUGUXCOOLDOWNS1 = "/cd"
    SlashCmdList.SNUGUXCOOLDOWNS = toggleCooldownSettings
end)

S.register.event("PLAYER_REGEN_ENABLED", function()
    if cooldownsQueued then
        cooldownsQueued = false
        CooldownViewerSettings:ShowUIPanel()
    end
end)
