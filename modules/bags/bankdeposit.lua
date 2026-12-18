--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bags: bank deposit
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("bankdeposit", {
    group = "bags",
    title = "Bank Deposit Button",
    blurb = "A button under your bank: fill your bank's reagent stacks from your bags, or shift-click to put every reagent in.",
})

-- One button under your bank.
--   Click        fill: every incomplete reagent stack in your bank gets
--                filled from your bags. It never starts a new stack.
--   Shift-click  everything the game calls a crafting reagent goes in.
-- While you hold Shift the button's label says so.
--
-- Filling moves one stack at a time. Each move locks both slots until the
-- server confirms it, so it waits for the locks to clear before the next.
-- Dropping a bag stack on a bank stack fills the bank stack to full; the
-- rest stays in your bags.

local TICK = 0.2       -- seconds between fill's moves
local MAX_MOVES = 200  -- your bags changing under it, like looting mid-move
local BUTTON_WIDTH = 130
local BUTTON_HEIGHT = 22
local FILL_TEXT = "Fill Reagents"
local DEPOSIT_TEXT = "Deposit Reagents" -- while Shift is held

local function eachSlot(firstBag, lastBag, fn)
    for bag = firstBag, lastBag do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then fn(bag, slot, info) end
        end
    end
end

-- Your bags, the reagent bag too: the broom keeps your reagents there
local function eachBagSlot(fn) eachSlot(0, NUM_TOTAL_BAG_FRAMES, fn) end
local function eachBankSlot(fn)
    eachSlot(Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_6, fn)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Fill Reagents
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The reagent stacks you carry, one per item, taken in the bag window's draw
-- order from the top of the grid down (where empty slots already live), not
-- in bag and slot order. Also says whether any was only waiting on a lock.
-- With the reagent bag drawn below the grid, it isn't in that order: its
-- stacks come last.
local function carriedReagents()
    local carried = {} -- [itemID] = { bag =, slot = }
    local waiting = false
    local order = SnugUXCharDB.bagOrder -- [spot] = { bag =, slot = }; spot 1 is bottom right
    local stacks = {}
    for spot = #order, 1, -1 do table.insert(stacks, order[spot]) end
    if S.settings.bags.reagentBelow then
        for slot = 1, C_Container.GetContainerNumSlots(NUM_TOTAL_BAG_FRAMES) do
            table.insert(stacks, { bag = NUM_TOTAL_BAG_FRAMES, slot = slot })
        end
    end
    for _, s in ipairs(stacks) do
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        if info ~= nil and S.bags.isReagent(info.itemID) then
            if info.isLocked then
                waiting = true
            elseif carried[info.itemID] == nil then
                carried[info.itemID] = s
            end
        end
    end
    return carried, waiting
end

-- The next move: a bank stack that isn't full, and a reagent stack of the
-- same item you carry, neither waiting on a move. nil when there's nothing
-- to do; also says whether anything was only waiting on a lock.
local function nextMove()
    local carried, waiting = carriedReagents()

    local move
    eachBankSlot(function(bag, slot, info)
        local full = info.stackCount >= C_Item.GetItemMaxStackSizeByID(info.itemID)
        if move == nil and not full and carried[info.itemID] ~= nil then
            if info.isLocked then
                waiting = true
            else
                move = { from = carried[info.itemID], bag = bag, slot = slot }
            end
        end
    end)
    return move, waiting
end

local ticker

local function stopFill()
    ticker:Cancel()
    ticker = nil
end

local function fill()
    if ticker ~= nil then return end
    local moves = 0
    ticker = C_Timer.NewTicker(TICK, function()
        local move, waiting = nextMove()
        if move == nil then
            if waiting == false then stopFill() end -- done; else wait for the locks
            return
        end
        ClearCursor()
        C_Container.PickupContainerItem(move.from.bag, move.from.slot)
        C_Container.PickupContainerItem(move.bag, move.slot)
        ClearCursor() -- anything left in hand goes back where it came from
        moves = moves + 1
        if moves >= MAX_MOVES then stopFill() end
    end)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Deposit Reagents
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- With the bank open, using an item moves it into the bank
local function depositReagents()
    eachBagSlot(function(bag, slot, info)
        if not info.isLocked and S.bags.isReagent(info.itemID) then
            C_Container.UseContainerItem(bag, slot, nil, Enum.BankType.Character)
        end
    end)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The button, under the bank
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- Hidden until the module's on: it rides along with the bank frame either way
local button = CreateFrame("Button", nil, BankFrame, "UIPanelButtonTemplate")
button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
button:SetPoint("TOPRIGHT", BankFrame, "BOTTOMRIGHT", 0, -2)
button:SetText(FILL_TEXT)
button:Hide()
button:SetScript("OnClick", function()
    if IsShiftKeyDown() then depositReagents() else fill() end
end)
button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FILL_TEXT)
    GameTooltip:AddLine("Fill the bank's incomplete reagent stacks from your bags. Never starts a new stack.", 1, 1, 1, true)
    GameTooltip:AddLine("Shift-click: put every crafting reagent from your bags in the bank.", 1, 1, 1, true)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.playerLogin(function() button:Show() end)

S.register.event("BANKFRAME_CLOSED", function()
    if ticker ~= nil then stopFill() end
end)

-- Holding Shift: the label says what a click will do now, and the button
-- stays lit as if hovered
S.register.event("MODIFIER_STATE_CHANGED", function()
    if IsShiftKeyDown() then
        button:SetText(DEPOSIT_TEXT)
        button:LockHighlight()
    else
        button:SetText(FILL_TEXT)
        button:UnlockHighlight()
    end
end)
