--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Teeth
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

-- You get an item with a tooth in its name: a big alert mid-screen, with a
-- sound. Loot, quest rewards and crafting all count, since they all post a
-- loot line in chat. Other people's loot doesn't.

local WORDS = { "tooth", "teeth", "fang", "tusk", "molar", "canine", "incisor",
    "cuspid", "denture", "chomper", "gnasher" }

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.core.declareModule("teeth", {
    group = "qol",
    title = "Teeth",
    blurb = "A big alert whenever you get a tooth or fang.",
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function isTooth(name)
    name = name:lower()
    for _, word in ipairs(WORDS) do
        if name:find(word, 1, true) then return true end
    end
    return false
end

-- The 12th value is who got it
local function onLoot(_, text, ...)
    local guid = select(11, ...)
    if guid ~= UnitGUID("player") then return end

    local link = text:match("|Hitem:.-|h%[.-%]|h")
    if link == nil then return end
    local name = link:match("%[(.-)%]")
    if not isTooth(name) then return end

    RaidNotice_AddMessage(RaidWarningFrame, "TEETH! " .. link, ChatTypeInfo["RAID_WARNING"])
    PlaySound(SOUNDKIT.RAID_WARNING)
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.event("CHAT_MSG_LOOT", onLoot)
