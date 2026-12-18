--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Quest item box
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- A small box with a button for each item this zone's quests give you to use:
-- the ones Blizzard's tracker gives a button. Click one to use it. Drag the box
-- by its edge to move it; the game remembers where. With none, it hides.
-- A quest's zone is the quest log header it sits under, like Zone Quests.
-- The game won't let addons add, change or move these buttons in combat, so
-- changes then wait for combat to end, and the box can't be dragged.

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("questitembox", {
    group = "qol",
    title = "Quest Item Box",
    blurb = "A box you can drag around, with a button for each quest item to use from this zone's quests.",
})

local BUTTON_SIZE = 36
local GAP = 4
local PADDING = 6 -- the box's edge round the buttons, where you grab it

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The box
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Named, so the game saves where you drag it
local box = CreateFrame("Frame", "SnugUXQuestItems", UIParent, "InsetFrameTemplate")
box:SetPoint("CENTER", 0, -200)
box:SetMovable(true)
box:SetClampedToScreen(true)
box:EnableMouse(true)
box:RegisterForDrag("LeftButton")
box:SetScript("OnDragStart", function(self)
    if InCombatLockdown() then return end
    self:StartMoving()
end)
box:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
box:Hide()

local buttons = {}

local function getButton(i)
    if buttons[i] == nil then
        local button = CreateFrame("Button", nil, box, "SecureActionButtonTemplate")
        button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
        button:SetPoint("LEFT", PADDING + (i - 1) * (BUTTON_SIZE + GAP), 0)
        button:RegisterForClicks("AnyUp", "AnyDown") -- it uses on whichever your key setting says
        button:SetAttribute("type", "item")

        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints()
        button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        button.count:SetPoint("BOTTOMRIGHT", -2, 2)
        button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        button.cooldown:SetAllPoints()
        button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(self.link)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        buttons[i] = button
    end
    return buttons[i]
end

-- Each quest item from a quest under this zone's header in the log, once
local function zoneQuestItems()
    local items, seen = {}, {}
    local here = GetZoneText()
    local zone
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info.isHeader then
            zone = info.title
        elseif zone == here then
            local link, icon = GetQuestLogSpecialItemInfo(i)
            if link ~= nil then
                local itemID = C_Item.GetItemInfoInstant(link)
                if seen[itemID] == nil then
                    seen[itemID] = true
                    table.insert(items, { itemID = itemID, link = link, icon = icon })
                end
            end
        end
    end
    return items
end

-- How many you have (charges count) and the cooldown. Only drawing, so it
-- works in combat too.
local function drawCounts()
    for _, button in ipairs(buttons) do
        if button:IsShown() then
            local count = C_Item.GetItemCount(button.itemID, false, true)
            if count > 1 then
                button.count:SetText(count)
            else
                button.count:SetText("")
            end
            local start, duration, enable = C_Container.GetItemCooldown(button.itemID)
            CooldownFrame_Set(button.cooldown, start, duration, enable)
        end
    end
end

-- A button per item, and the box sized round them. Out of combat only:
-- PLAYER_REGEN_ENABLED catches up.
local function update()
    if InCombatLockdown() then return end

    local items = zoneQuestItems()
    for i, item in ipairs(items) do
        local button = getButton(i)
        button.link = item.link
        button.itemID = item.itemID
        button:SetAttribute("item", "item:" .. item.itemID)
        button.icon:SetTexture(item.icon)
        button:Show()
    end
    for i = #items + 1, #buttons do buttons[i]:Hide() end

    box:SetShown(#items > 0)
    if #items > 0 then
        box:SetSize(2 * PADDING + #items * BUTTON_SIZE + (#items - 1) * GAP, BUTTON_SIZE + 2 * PADDING)
    end
    drawCounts()
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.event("QUEST_LOG_UPDATE", update)       -- quests taken, done or dropped
S.register.event("ZONE_CHANGED_NEW_AREA", update)  -- a new zone, new quests
S.register.event("BAG_UPDATE_DELAYED", update)     -- a quest item arriving or used up
S.register.event("PLAYER_REGEN_ENABLED", update)   -- what changed in combat
S.register.event("BAG_UPDATE_COOLDOWN", drawCounts)
