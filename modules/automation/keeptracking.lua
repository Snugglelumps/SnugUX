--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Keep tracking after death
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("keeptracking", {
    group   = "automation",
    title   = "Keep Tracking After Death",
    blurb   = "Turns your minimap tracking back on after you're resurrected.",
    default = false,
    was     = { "qol", "keepTracking" },
})

-- Dying turns tracking off, maybe before any death event fires, so we keep a
-- copy of what's on whenever it changes while alive, and put it back after.

local tracked = {} -- tracking list indexes that were on

local function rememberTracking()
    if UnitIsDeadOrGhost("player") then return end

    wipe(tracked)
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local info = C_Minimap.GetTrackingInfo(i)
        if info and info.active then
            tracked[#tracked + 1] = i
        end
    end
end

local function restoreTracking()
    if UnitIsDeadOrGhost("player") then return end

    for _, i in ipairs(tracked) do
        C_Minimap.SetTracking(i, true)
    end
end

S.register.playerLogin(rememberTracking)
S.register.event("MINIMAP_UPDATE_TRACKING", rememberTracking)
S.register.event("PLAYER_ALIVE", restoreTracking)   -- resurrected without releasing
S.register.event("PLAYER_UNGHOST", restoreTracking) -- back from being a ghost
