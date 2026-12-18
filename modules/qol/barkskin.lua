--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Furbolg Rep
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- A card in the tracker dock (trackerdock.lua, top left): how many more kills
-- to Honored, counting the beads they drop. For whichever furbolg faction is
-- on your experience bar, Barkskin Burrow or Timbermaw Hold; any other
-- faction hides it.
--
-- A kill is worth its rep, plus the beads it drops on average, times what a
-- bead turns in for. Beads in your bags count as rep already earned. If
-- they're more than enough, it says how many are spare after every turn-in
-- you need.
--
-- Learned as you play, saved per character and per faction:
--   rep a kill    the last gain under 50 (turn-ins and quests are bigger)
--   drop rate     beads looted / kills. It starts at the drop data's
--                 average, and your own kills take over: that start counts
--                 as 5 kills.
--
-- Turn-ins get 2% more per Diplomat rank (the legacy talent). Kill gains
-- need no Diplomat sum: the chat line already includes it.

local HONORED      = 9000       -- rep from Neutral to Honored
local DIPLOMAT     = 1225485    -- legacy talent, +2% rep a rank
local LEGACY       = 45         -- the legacy tree's trait system
local START_WEIGHT = 5          -- kills the starting drop rate counts as

-- turnIn: rep for one turn-in before Diplomat, perTurnIn: beads in one
local FACTIONS = {
    [2747] = { name = "Barkskin Burrow", beads = { 263439 },
               turnIn = 150, perTurnIn = 8, startRate = 0.55 },
    -- Deadwood Headdress Feather, Winterfall Spirit Beads: either turns in
    [576]  = { name = "Timbermaw Hold", beads = { 21377, 21383 },
               turnIn = 50, perTurnIn = 5, startRate = 0.25 },
}

local GREEN = CreateColor(0.45, 0.85, 0.35, 1)
local Card = S.Card

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("barkskin", {
    group = "qol",
    title = "Furbolg Rep",
    blurb = "Top left: kills to go to Honored with Barkskin Burrow or Timbermaw Hold, counting bead drops. Shows for the faction on your experience bar.",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local diplomat = 0
local panel

-- The rank bought in the legacy tree, read the way Questie reads it
local function readDiplomat()
    local configID = C_Traits.GetConfigIDBySystemID(LEGACY)
    if configID == nil then return 0 end
    for _, treeID in ipairs(C_Traits.GetConfigInfo(configID).treeIDs) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID)) do
            local node = C_Traits.GetNodeInfo(configID, nodeID)
            for _, entryID in ipairs(node.entryIDs) do
                local entry = C_Traits.GetEntryInfo(configID, entryID)
                local def = entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
                if def and def.spellID == DIPLOMAT then return node.currentRank end
            end
        end
    end
    return 0
end

local function line(font, y)
    local text = panel.body:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", Card.EDGE, -y)
    text:SetPoint("RIGHT", -Card.EDGE, 0)
    text:SetJustifyH("LEFT")
    return text
end

-- The card: the faction, rep to go and your standing in the header; under
-- it a bar through the standing you're in, the kills, and how it adds up
local function buildPanel()
    panel = Card.new(SnugUXBarkskinDB.card)
    panel:setAccent(GREEN)

    panel.bar = Card.bar(panel.body, Card.INNER, 14)
    panel.bar:SetPoint("TOPLEFT", Card.EDGE, -4)
    panel.kills = line("GameFontHighlightLarge", 26)
    panel.each  = line("GameFontDisableSmall", 50)
    panel.beads = line("GameFontDisableSmall", 64)
    panel.diplo = line("GameFontDisableSmall", 78)
    panel:setBodyHeight(98)

    panel:Hide()
    Card.place(panel, 10, { 12, -12 })
end

local function dataFor(factionID)
    local db = SnugUXBarkskinDB
    db[factionID] = db[factionID] or { kills = 0, beads = 0 }
    return db[factionID]
end

local function beadsInBags(info)
    local count = 0
    for _, itemID in ipairs(info.beads) do
        count = count + C_Item.GetItemCount(itemID)
    end
    return count
end

local function showSpare(info, toGo, inBags, perTurnIn)
    local turnIns = math.ceil(toGo / perTurnIn)
    local spare = inBags - turnIns * info.perTurnIn
    panel.kills:SetText("Beads get you there")
    panel.each:SetFormattedText("%d turn-ins: %d beads spare", turnIns, spare)
end

local function showKills(info, db, left, perBead)
    local rate = (db.beads + info.startRate * START_WEIGHT) / (db.kills + START_WEIGHT)
    if db.killRep == nil then
        panel.kills:SetText("Kill one to learn")
        panel.each:SetFormattedText("Drops: %d%% (%d of %d kills)", rate * 100, db.beads, db.kills)
        return
    end
    local perKill = db.killRep + rate * perBead
    panel.kills:SetFormattedText("~%s kills", BreakUpLargeNumbers(math.ceil(left / perKill)))
    panel.each:SetFormattedText("%.1f a kill: %d + %d%% beads (%d kills)",
        perKill, db.killRep, rate * 100, db.kills)
end

local function update()
    local faction = C_Reputation.GetWatchedFactionData()
    local info = faction and FACTIONS[faction.factionID]
    local toGo = info and HONORED - faction.currentStanding
    if toGo == nil or toGo <= 0 then
        panel:Hide()
        return
    end
    panel:Show()

    local perTurnIn = info.turnIn * (1 + 0.02 * diplomat)
    local perBead = perTurnIn / info.perTurnIn
    local inBags = beadsInBags(info)

    panel.title:SetText(info.name)
    panel.iconFrame.icon:SetTexture(C_Item.GetItemIconByID(info.beads[1]))
    panel.sub:SetText(BreakUpLargeNumbers(toGo) .. " rep to Honored")
    local standing = FACTION_BAR_COLORS[faction.reaction]
    panel.note:SetText(_G["FACTION_STANDING_LABEL" .. faction.reaction])
    panel.note:SetTextColor(standing.r, standing.g, standing.b)
    local into = faction.currentStanding - faction.currentReactionThreshold
    local span = faction.nextReactionThreshold - faction.currentReactionThreshold
    panel.bar:set(into, span, BreakUpLargeNumbers(into) .. " / " .. BreakUpLargeNumbers(span), GREEN)
    panel.beads:SetFormattedText("%d beads in bags: %d rep", inBags, inBags * perBead)
    panel.diplo:SetFormattedText("Diplomat %d: +%d%%, %d a turn-in", diplomat, 2 * diplomat, perTurnIn)

    local left = toGo - inBags * perBead
    if left <= 0 then
        showSpare(info, toGo, inBags, perTurnIn)
    else
        showKills(info, dataFor(faction.factionID), left, perBead)
    end
end

-- "Reputation with Timbermaw Hold increased by 20."
local function onRep(_, text)
    local name, gain = text:match("Reputation with (.-) increased by (%d+)")
    if name == nil or tonumber(gain) >= 50 then return end
    for factionID, info in pairs(FACTIONS) do
        if info.name == name then
            local db = dataFor(factionID)
            db.killRep = tonumber(gain)
            db.kills = db.kills + 1
        end
    end
    update()
end

-- The 12th value is who got it
local function onLoot(_, text, ...)
    if select(11, ...) ~= UnitGUID("player") then return end
    local itemID = tonumber(text:match("|Hitem:(%d+):"))
    for factionID, info in pairs(FACTIONS) do
        if tContains(info.beads, itemID) then
            local db = dataFor(factionID)
            db.beads = db.beads + (tonumber(text:match("|rx(%d+)")) or 1)
        end
    end
    update()
end

local function onTalents()
    diplomat = readDiplomat()
    update()
end

local function onLogin()
    SnugUXBarkskinDB = SnugUXBarkskinDB or {}
    SnugUXBarkskinDB.card = SnugUXBarkskinDB.card or {}
    -- The first version saved Barkskin's numbers at the top
    local db = SnugUXBarkskinDB
    if db.kills then
        db[2747] = { kills = db.kills, beads = db.beads, killRep = db.killRep }
        db.kills, db.beads, db.killRep = nil, nil, nil
    end
    buildPanel()
    onTalents()
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.playerLogin(onLogin)
S.register.event("CHAT_MSG_COMBAT_FACTION_CHANGE", onRep)
S.register.event("CHAT_MSG_LOOT", onLoot)
-- Also fires when you pick a different faction for the experience bar
S.register.event("UPDATE_FACTION", function() if panel then update() end end)
S.register.event("BAG_UPDATE_DELAYED", function() if panel then update() end end)
S.register.event("TRAIT_CONFIG_UPDATED", function() if panel then onTalents() end end)
