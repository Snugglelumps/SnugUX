--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Zone quests
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- Two buttons by the tracker's top header (All Objectives), beside its
-- collapse button. They stay there when the game hides the tracker, so you
-- can always get your quests back.
--   map: the tracker shows only this zone's quests. Other zones' get
--        untracked, this zone's get tracked. Turns No quests off.
--   No quests: a switch, remembered. On, every quest gets untracked, and any
--        that gets tracked later (accepting one, or progress on one) is
--        untracked again straight away. Bright while on, grey while off.
--
-- A quest's zone is the quest log header it sits under. Class quests sit under
-- the class name, so they never count as this zone's.

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("zonequests", {
    group = "qol",
    title = "Zone Quests",
    blurb = "Buttons on the quest tracker: track only this zone's quests, or none at all.",
})

local BUTTON_SIZE = 16
local BUTTON_GAP = 4
local ZONE_ICON = "Interface\\Icons\\INV_Misc_Map_01"
local NONE_ICON = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"   -- the loot roll "pass" X

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local noneButton -- below; it shows whether No quests is on

-- Every quest in the log, with the header above it as its zone
local function questsWithZones()
    local quests = {}
    local zone
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info.isHeader then
            zone = info.title
        else
            table.insert(quests, { id = info.questID, zone = zone })
        end
    end
    return quests
end

-- Backwards, because untracking one shifts the ones after it down an index.
-- Each untrack fires QUEST_WATCH_LIST_CHANGED straight away, which with No
-- quests on calls this again from inside the loop. The inner run would empty
-- the list under the outer one, which then asks for a quest that's gone, so
-- the inner run does nothing.
local untracking = false
local function untrackAll()
    if untracking then return end
    untracking = true
    for i = C_QuestLog.GetNumQuestWatches(), 1, -1 do
        C_QuestLog.RemoveQuestWatch(C_QuestLog.GetQuestIDForQuestWatchIndex(i))
    end
    untracking = false
end

-- Untracks first, so the tracker's watch limit has room for this zone's
local function trackOnlyThisZone()
    local here = GetZoneText()
    local quests = questsWithZones()
    for _, quest in ipairs(quests) do
        if quest.zone ~= here then C_QuestLog.RemoveQuestWatch(quest.id) end
    end
    for _, quest in ipairs(quests) do
        if quest.zone == here then C_QuestLog.AddQuestWatch(quest.id) end
    end
end

-- Bright while on
local function showNoneState()
    noneButton:GetNormalTexture():SetDesaturated(not S.settings.zonequests.noQuests)
    noneButton:SetAlpha(S.settings.zonequests.noQuests and 1 or 0.5)
end

local function setNoQuests(on)
    S.settings.zonequests.noQuests = on
    showNoneState()
end

-- The game hides the whole tracker, header and all, once nothing is tracked.
-- So the buttons belong to UIParent and are only placed by the header: a
-- hidden frame still has a position, so they stay put and stay clickable.
local function makeButton(icon)
    local button = CreateFrame("Button", nil, UIParent)
    -- A layer above the tracker's. Within its layer the tracker re-levels its
    -- sections as it updates, and ShortestPath's Journey header ended up over
    -- the buttons, taking their clicks. HIGH is still under dialogs and menus.
    button:SetFrameStrata("HIGH")
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetNormalTexture(icon)
    button:SetHighlightTexture(icon, "ADD")
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

local function addButtons()
    local zoneButton = makeButton(ZONE_ICON)
    zoneButton:SetPoint("RIGHT", ObjectiveTrackerFrame.Header.MinimizeButton, "LEFT", -BUTTON_GAP, 0)
    zoneButton:SetScript("OnClick", function()
        setNoQuests(false)
        trackOnlyThisZone()
    end)
    zoneButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Track only " .. GetZoneText() .. " quests")
        GameTooltip:Show()
    end)

    noneButton = makeButton(NONE_ICON)
    noneButton:SetPoint("RIGHT", zoneButton, "LEFT", -BUTTON_GAP, 0)
    noneButton:SetScript("OnClick", function()
        setNoQuests(not S.settings.zonequests.noQuests)
        if S.settings.zonequests.noQuests then untrackAll() end
    end)
    noneButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(S.settings.zonequests.noQuests and "No quests: on" or "No quests: off")
        GameTooltip:AddLine("While on, no quest stays tracked.", 1, 1, 1)
        GameTooltip:Show()
    end)
    showNoneState()
end

-- No tracker, nothing to put the buttons on
local function setUp()
    if ObjectiveTrackerFrame == nil then return end
    addButtons()
    if S.settings.zonequests.noQuests then untrackAll() end
end

-- Something got tracked while No quests is on
local function onWatchListChanged()
    if S.settings.zonequests.noQuests then untrackAll() end
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.playerLogin(setUp)
S.register.event("QUEST_WATCH_LIST_CHANGED", onWatchListChanged)
