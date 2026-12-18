--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Auto turn in quests
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("autoturnin", {
    group   = "automation",
    title   = "Auto Complete Quests",
    blurb   = "Turns in finished quests, unless you have a reward to choose or the quest costs gold.",
    default = false,
    was     = { "qol", "autoComplete" },
})

S.register.event("QUEST_PROGRESS", function()
    if IsQuestCompletable() and GetQuestMoneyToGet() == 0 then
        CompleteQuest()
    end
end)

-- with 0 or 1 choices, the count is also the right reward index
S.register.event("QUEST_COMPLETE", function()
    local choices = GetNumQuestChoices()
    if choices <= 1 then
        GetQuestReward(choices)
    end
end)
