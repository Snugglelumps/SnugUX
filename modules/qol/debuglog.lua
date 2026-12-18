--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Debug log
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("debuglog", {
    group = "qol",
    title = "Debug Log",
    blurb = "Saves blocked actions and SnugUX errors for fixing bugs, and turns on the game's taint log. /snuglog clear empties it.",
})

-- What we need to chase bugs like the bag taint, saved where it can be read
-- from outside the game: WTF\Account\<account>\SavedVariables\SnugUX.lua.
-- The game only writes that on reload or logout, so reload after it happens.
--
-- Kept, newest last, up to MAX:
--   blocked  the game stopped an addon doing something protected
--            (ADDON_ACTION_BLOCKED / _FORBIDDEN): which addon, what, where,
--            in combat or not, and what's under the mouse. For that frame
--            and its parent, every value an addon wrote on it, by addon.
--            That's how the bag one showed: Blizzard reads isExtended off
--            the button you clicked, and the button says who last set it.
--   error    a Lua error that mentions SnugUX, with its stack. Needs
--            BugGrabber, which catches errors for BugSack.
--   note     anything a module passes to S.log while we're chasing a bug
--
-- It also keeps the game's own taint log on (taintLog 1): the full story of
-- what tainted what, in Logs\taint.log, also written on reload. Setting it
-- once at login didn't take, so it checks every few seconds and sets it
-- until it reads 1, and notes in the log when it does.
--
-- SnugUXLogDB (account wide) = { entries = { { time, kind, ... } } }
-- /snuglog shows how many there are, /snuglog clear empties it.

local MAX = 200
local TAINT_CHECK = 5 -- seconds between checks until taintLog reads 1

local function add(entry)
    if SnugUXLogDB == nil or not S.settings.debuglog.enabled then return end
    entry.time = date("%Y-%m-%d %H:%M:%S")
    local entries = SnugUXLogDB.entries
    table.insert(entries, entry)
    while #entries > MAX do table.remove(entries, 1) end
end

-- A note from anywhere in SnugUX: S.log("bags", "redrew slot", bag, slot)
function S.log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    add({ kind = "note", text = table.concat(parts, " ") })
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Who touched the frame under the mouse
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

-- { key = "addon that wrote it" } for every value on the frame an addon wrote
local function taintedKeys(frame)
    local keys = {}
    for key in pairs(frame) do
        if type(key) == "string" then
            local secure, by = issecurevariable(frame, key)
            if not secure then keys[key] = by or "?" end
        end
    end
    return keys
end

local function describe(frame)
    if frame == nil then return nil end
    return {
        name = frame:GetDebugName(),
        tainted = taintedKeys(frame),
    }
end

local function underMouse()
    local foci = GetMouseFoci()
    local frame = foci and foci[1]
    if frame == nil or frame:IsForbidden() then return nil end
    return { frame = describe(frame), parent = describe(frame:GetParent()) }
end

local function onBlocked(event, addon, action)
    add({
        kind = "blocked",
        event = event,
        addon = addon,
        action = action,
        combat = InCombatLockdown(),
        zone = GetZoneText(),
        mouse = underMouse(),
    })
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Errors, through BugGrabber
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function onError(_, bug)
    local text = (bug.message or "") .. (bug.stack or "")
    if not text:find(addonName, 1, true) then return end
    add({ kind = "error", message = bug.message, stack = bug.stack, locals = bug.locals })
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Keeping the taint log on
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function keepTaintLogOn()
    local ticker
    ticker = C_Timer.NewTicker(TAINT_CHECK, function()
        if C_CVar.GetCVar("taintLog") == "1" then
            S.log("taintLog is on")
            ticker:Cancel()
        else
            C_CVar.SetCVar("taintLog", "1")
        end
    end)
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.playerLogin(function()
    SnugUXLogDB = SnugUXLogDB or { entries = {} }
    keepTaintLogOn()
    if BugGrabber and BugGrabber.RegisterCallback then
        BugGrabber.RegisterCallback(S, "BugGrabber_BugGrabbed", onError)
    end
end)

S.register.event("ADDON_ACTION_BLOCKED", function(...) onBlocked("ADDON_ACTION_BLOCKED", ...) end)
S.register.event("ADDON_ACTION_FORBIDDEN", function(...) onBlocked("ADDON_ACTION_FORBIDDEN", ...) end)

SLASH_SNUGLOG1 = "/snuglog"
SlashCmdList.SNUGLOG = function(msg)
    if msg == "clear" then
        SnugUXLogDB.entries = {}
        S.core.print("Debug log cleared.")
    else
        S.core.print(#SnugUXLogDB.entries .. " entries. Reload to save them; /snuglog clear empties it.")
    end
end
