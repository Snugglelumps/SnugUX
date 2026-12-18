--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Auto accept quests
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("autoaccept", {
    group   = "automation",
    title   = "Auto Accept Quests",
    blurb   = "Accepts every quest you open.",
    default = false,
    was     = { "qol", "autoAccept" },
})

S.register.event("QUEST_DETAIL", function()
    AcceptQuest()
end)
