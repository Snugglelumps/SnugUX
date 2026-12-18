--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Storage: routing, where everything goes
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("storage")

-- Two things move items around the network, worked out fresh from what
-- everyone holds every time they're asked for, so nothing is ever ticked off:
-- once an item lands, it's simply not short anymore.
--
--   1. Open requests (requests.lua), oldest first. A request's item goes to
--      its group's characters, the first of them before the next, until they
--      hold the request's amount. It comes from linked characters outside the
--      group, in network order. A storage character takes only what it has
--      room for, past its keep-free slots; anyone else takes it all.
--   2. Categories stored on a character (categories.lua). A storage character
--      holding an item whose category is stored on someone else sends it
--      there, as far as there's room. An item with an open request ignores
--      its category until the request closes.
--
-- Mail on its way counts as the recipient's, so what's in the mail is never
-- sent twice.
--
-- Where something goes when it's mailed with no request asking for it, the
-- first that applies:
--   the group of the oldest open request for it that's for someone (its first
--   character), then its category's character, then:
--   To vault (homeOf): the primary, who puts it away
--   Put away (belongsTo): the first storage character, by priority, with room

local storage = S.storage
local routing = {}
S.routing = routing

local function stackSize(itemID)
    return C_Item.GetItemMaxStackSizeByID(itemID) or 1
end

-- Every move: { [holder] = { [to] = { [itemID] = count } } }
function routing.moves()
    local moves = {}
    local left = {}       -- [holder][itemID] = how many aren't moving yet
    local coming = {}     -- [to][itemID] = how many are moving there
    local slotsTaken = {} -- [to] = slots the moves will fill

    local function leftWith(holder)
        left[holder] = left[holder] or storage.held(holder)
        return left[holder]
    end

    -- How many more of it a character can take
    local function room(to, itemID)
        if not S.network.hasRole(to, "storage") then return math.huge end
        local slots = S.network.slotsAvail(to, itemID) - (slotsTaken[to] or 0)
        return math.max(slots, 0) * stackSize(itemID)
    end

    local function move(holder, to, itemID, count)
        moves[holder] = moves[holder] or {}
        moves[holder][to] = moves[holder][to] or {}
        moves[holder][to][itemID] = (moves[holder][to][itemID] or 0) + count
        leftWith(holder)[itemID] = leftWith(holder)[itemID] - count
        coming[to] = coming[to] or {}
        coming[to][itemID] = (coming[to][itemID] or 0) + count
        slotsTaken[to] = (slotsTaken[to] or 0) + math.ceil(count / stackSize(itemID))
    end

    -- 1. Open requests
    local requested = {} -- [itemID] = true with any open request
    for _, request in ipairs(S.requests.all()) do
        local itemID = request.itemID
        requested[itemID] = true
        local characters = S.requests.group(request.group).characters
        local inGroup = {}
        local have = 0
        for _, name in ipairs(characters) do
            inGroup[name] = true
            have = have + storage.holds(name, itemID) + ((coming[name] or {})[itemID] or 0)
        end
        local need = request.amount - have
        for _, to in ipairs(characters) do
            for _, holder in ipairs(S.network.linked()) do
                if not inGroup[holder] then
                    local count = math.min(need, leftWith(holder)[itemID] or 0, room(to, itemID))
                    if count > 0 then
                        move(holder, to, itemID, count)
                        need = need - count
                    end
                end
            end
        end
    end

    -- 2. Categories stored on a character
    for _, holder in ipairs(S.network.withRole("storage")) do
        for itemID, count in pairs(leftWith(holder)) do
            local to = S.categories.storedOnFor(itemID)
            if to ~= nil and to ~= holder and not requested[itemID] then
                local give = math.min(count, room(to, itemID))
                if give > 0 then move(holder, to, itemID, give) end
            end
        end
    end

    return moves
end

-- What one character should mail: { [to] = { [itemID] = count } }
function routing.movesFrom(holder)
    return routing.moves()[holder] or {}
end

-- What's coming to you, by who has it: { [holder] = { [itemID] = count } }
function routing.waitingOn()
    local waiting = {}
    for holder, sends in pairs(routing.moves()) do
        if holder ~= storage.me and sends[storage.me] then waiting[holder] = sends[storage.me] end
    end
    return waiting
end

-- The first character of the oldest open request for it that's for someone,
-- else its category's character, else nil
local function sentTo(itemID)
    for _, request in ipairs(S.requests.all()) do
        local characters = S.requests.group(request.group).characters
        if request.itemID == itemID and #characters > 0 then return characters[1] end
    end
    return S.categories.storedOnFor(itemID)
end

-- Where it's sent on purpose: Send mails it from your bags without it being on
-- To vault (bagsort.lua). Nil to keep it.
function routing.routedTo(itemID)
    local to = sentTo(itemID)
    if to == storage.me then return nil end
    return to
end

-- Where To vault mails it, or nil to keep it (or with no primary yet)
function routing.homeOf(itemID)
    local to = sentTo(itemID) or S.network.primary()
    if to == storage.me then return nil end
    return to
end

-- Where Put away sends it. inMailOf: the character whose mail it's in now,
-- where its slot is already counted. Nil: no room anywhere.
function routing.belongsTo(itemID, inMailOf)
    local to = sentTo(itemID)
    if to ~= nil then return to end
    for _, name in ipairs(S.network.withRole("storage")) do
        local room = S.network.room(name, itemID)
        if name == inMailOf then room = room + 1 end
        if room > 0 then return name end
    end
end
