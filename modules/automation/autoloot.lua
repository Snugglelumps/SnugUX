--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Keep auto loot on
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("autoloot", {
    group   = "automation",
    title   = "Keep Auto Loot On",
    blurb   = "Turns on Blizzard's auto loot whenever it's off.",
    default = false,
    was     = { "qol", "autoLoot" },
})

-- Turning the module off leaves Blizzard's setting as it is; turn it off
-- there if you want.
S.register.playerLogin(function()
    if not GetCVarBool("autoLootDefault") then
        SetCVar("autoLootDefault", "1")
    end
end)
