--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Pet food
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- A hunter's nudge to feed the pet. When the pet drops below happy, a small
-- Feed Pet icon shows beside the pet frame's mood icon. Click it and the pet eats.
--
-- It starts small and quiet. Left alone, it grows over 15 minutes, and once
-- it's full size it starts to pulse. Gold while the pet's content, coral once
-- it's unhappy. Click it and it goes grey and small while the pet eats, a swipe
-- counting down the meal, and the click does nothing, so the pet can't be fed
-- twice. Meal done and still not happy: it's back in colour, asking again.
-- Happy: it's gone, and the next time it starts small.
-- (Fed by hand while happy, it shows grey for that meal too.)
--
-- The food: Forever tells us which items the pet will eat (CanPetEatItem), so
-- no food lists. Of what's in your bags, the one a vendor pays least for goes
-- first, and on a tie the smaller stack, to clear partial stacks. Cheap food
-- is usually low level food, which fills the pet less: it may take two feeds
-- where good food takes one, and that's the trade for keeping the good stuff.
--
-- It's a secure button, so the game lets one click cast Feed Pet on that bag
-- slot. Secure buttons can't be changed in a fight, and you can't feed then
-- anyway, so it hides in combat and only changes outside it.
-- (The pet's right-click menu can't do this: menus can't cast spells.)

local FEED_PET    = 6991    -- the spell
local FEED_EFFECT = 1539    -- the buff on the pet while it eats

local SMALL        = 18     -- pixels, when it first shows
local BIG          = 40     -- pixels, after GROW_SECONDS
local GROW_SECONDS = 15 * 60
local GAP          = 4      -- between Blizzard's mood icon (already right of the pet frame) and ours

local contentColor = { 1.000, 0.820, 0.000 }   -- gold
local unhappyColor = { 1.000, 0.467, 0.443 }   -- #FF7771, the rep bar's coral

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("petfood", {
    group = "qol",
    title = "Pet Food",
    blurb = "Hunters: a Feed Pet icon by the pet frame when your pet isn't happy. One click feeds it.",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  The icon
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local button = CreateFrame("Button", "SnugUXFeedPet", UIParent, "SecureActionButtonTemplate")
button:SetFrameStrata("MEDIUM")
button:SetSize(SMALL, SMALL)
-- Down and up both: the game fires on whichever your "cast on key down" says
button:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
button:Hide()

-- A one pixel tinted edge, the icon inside it
local edge = button:CreateTexture(nil, "BACKGROUND")
edge:SetAllPoints()
edge:SetTexture("Interface\\Buttons\\WHITE8X8")

local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetPoint("TOPLEFT", 1, -1)
icon:SetPoint("BOTTOMRIGHT", -1, 1)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)   -- trims the icon's own border

-- The pulse, once it's full size: a soft glow around it, breathing
local glow = button:CreateTexture(nil, "OVERLAY")
glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
glow:SetBlendMode("ADD")
glow:SetPoint("CENTER")
glow:SetAlpha(0)

local pulse = glow:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(0)
fade:SetToAlpha(0.9)
fade:SetDuration(0.8)

-- The meal counting down, over the icon while the pet eats
local swipe = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
swipe:SetAllPoints(icon)
swipe:SetHideCountdownNumbers(true)

local isHunter    = false   -- set at login
local eating      = nil     -- the eating buff, while the pet eats
local hungrySince = nil     -- GetTime() when it showed, nil while hidden
local happiness   = 3       -- 1 unhappy, 2 content, 3 happy
local food        = nil     -- { bag, slot, itemID, count } aimed at, nil if none

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The Feed Pet Effect buff while the pet's eating, nil when it isn't
local function eatingAura()
    return C_UnitAuras.GetAuraDataBySpellName("pet", C_Spell.GetSpellName(FEED_EFFECT), "HELPFUL")
end

-- The cheapest thing in your bags the pet will eat, by what a vendor pays for it,
-- then the smaller stack
local function findFood()
    local best, bestPrice = nil, 0

    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info ~= nil and C_PetInfo.CanPetEatItem(info.itemID) then
                local price = select(11, C_Item.GetItemInfo(info.itemID)) or 0
                if best == nil or price < bestPrice or (price == bestPrice and info.stackCount < best.count) then
                    best = { bag = bag, slot = slot, itemID = info.itemID, count = info.stackCount }
                    bestPrice = price
                end
            end
        end
    end

    return best
end

-- Points the click at the food. With none, the click does nothing.
local function aim()
    food = findFood()

    if food == nil then
        button:SetAttribute("type1", nil)
        icon:SetDesaturated(true)
        return
    end

    button:SetAttribute("type1", "spell")
    button:SetAttribute("spell1", FEED_PET)
    button:SetAttribute("target-bag1", food.bag)
    button:SetAttribute("target-slot1", food.slot)
    icon:SetDesaturated(false)
end

-- How big and loud it is, from how long it's been waiting
local function grow()
    if hungrySince == nil or InCombatLockdown() then return end

    local progress = math.min((GetTime() - hungrySince) / GROW_SECONDS, 1)
    local size = SMALL + (BIG - SMALL) * progress
    button:SetSize(size, size)
    glow:SetSize(size * 1.8, size * 1.8)

    if progress == 1 and not pulse:IsPlaying() then pulse:Play() end
end

local function hide()
    hungrySince = nil
    pulse:Stop()
    UnregisterStateDriver(button, "visibility")
    button:Hide()
end

-- Beside the mood icon, shown, except in a fight, and the game does that part itself
local function putUp()
    button:ClearAllPoints()
    button:SetPoint("LEFT", PetFrameHappiness, "RIGHT", GAP, 0)
    icon:SetTexture(C_Spell.GetSpellTexture(FEED_PET))
    RegisterStateDriver(button, "visibility", "[combat] hide; show")
end

-- Asking to be clicked: in the mood's colour, growing from when it first asked
local function showHungry()
    if hungrySince == nil then hungrySince = GetTime() end

    local color = happiness == 1 and unhappyColor or contentColor
    edge:SetVertexColor(unpack(color))
    glow:SetVertexColor(unpack(color))
    swipe:Clear()

    aim()
    grow()
    putUp()
end

-- The pet's eating: grey, with a click that does nothing, so it can't be fed twice.
-- The swipe counts down the meal. You've answered it, so it's small again, and if
-- the pet still isn't happy when the meal's done, it starts growing over.
local function showEating(aura)
    hungrySince = nil
    pulse:Stop()
    button:SetAttribute("type1", nil)
    button:SetSize(SMALL, SMALL)
    icon:SetDesaturated(true)
    edge:SetVertexColor(0.4, 0.4, 0.4)
    swipe:SetCooldown(aura.expirationTime - aura.duration, aura.duration)
    putUp()
end

-- Whether it should be up, and how
local function refresh()
    if not isHunter or InCombatLockdown() then return end

    local _, hunterPet = HasPetUI()
    if not hunterPet or UnitIsDeadOrGhost("pet") or not C_SpellBook.IsSpellKnown(FEED_PET) then
        hide()
        return
    end

    happiness = C_PetInfo.GetPetHappiness() or 3
    eating = eatingAura()

    if eating ~= nil then
        showEating(eating)
    elseif happiness == 3 then
        hide()
    else
        showHungry()
    end
end

-- Right before the click, in case the bags moved since we aimed
button:SetScript("PreClick", function()
    if not InCombatLockdown() then aim() end
end)

button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Feed " .. (UnitName("pet") or "your pet"))
    if happiness == 1 then
        GameTooltip:AddLine("Unhappy", unpack(unhappyColor))
    elseif happiness == 2 then
        GameTooltip:AddLine("Content", unpack(contentColor))
    else
        GameTooltip:AddLine("Happy", 1, 1, 1)
    end

    if eating ~= nil then
        GameTooltip:AddLine("Eating. Feed it again once this is done.", 0.6, 0.6, 0.6)
    elseif food ~= nil then
        local name = C_Item.GetItemInfo(food.itemID) or "?"
        GameTooltip:AddLine(name .. "  x" .. food.count, 1, 1, 1)
    else
        GameTooltip:AddLine("Nothing in your bags it'll eat", 0.6, 0.6, 0.6)
    end

    GameTooltip:Show()
end)

button:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Registrations
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- The ticker grows it, and does nothing while it's hidden
S.register.playerLogin(function()
    isHunter = select(2, UnitClass("player")) == "HUNTER"
    refresh()
    C_Timer.NewTicker(1, grow)
end)

S.register.event("UNIT_HAPPINESS", refresh)
S.register.event("UNIT_PET", refresh)
S.register.event("BAG_UPDATE_DELAYED", refresh)
S.register.event("GET_ITEM_INFO_RECEIVED", refresh)   -- an item's level wasn't loaded yet
S.register.event("PLAYER_REGEN_ENABLED", refresh)
S.register.event("UNIT_AURA", function(_, unit)
    if unit == "pet" then refresh() end
end)
