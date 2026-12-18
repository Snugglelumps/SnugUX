--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Auto bank
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("autobank", {
    group = "automation",
    title = "Auto Bank",
    blurb = "Talking to a banker opens your bank straight away.",
})

-- Talking to an NPC who can open your bank picks that option for you. A bank
-- option is the one with Blizzard's banker icon, whatever it says, so it works
-- whatever language the text is in, and on an NPC who has other options too.
-- Moved here from SnugTools.

local BANKER_ICON = GetFileIDFromPath("Interface\\GossipFrame\\BankerGossipIcon")

S.register.event("GOSSIP_SHOW", function()
    for _, option in ipairs(C_GossipInfo.GetOptions()) do
        if option.icon == BANKER_ICON then
            C_GossipInfo.SelectOption(option.gossipOptionID)
            return
        end
    end
end)
