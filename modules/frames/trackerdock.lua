--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Tracker dock
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("trackerdock", {
    group = "frames",
    title = "Tracker Dock",
    blurb = "Stacks the corner trackers (Furbolg Rep, Tier Zero) in one column top left. Drag any of them to move the lot.",
})

-- The trackers' corner: one column top left, each tracker under the last,
-- shown ones only, so a tracker hiding closes the gap. Dragging any of them
-- moves the whole column, and where it's left is saved.
--
-- Other addons join with SnugUX.dock.add(frame, order) at login. It says
-- false with this module off, and they place themselves instead. Most use
-- SnugCard (snugcard.lua), which does that for them.
--
-- Order, top down: Furbolg Rep 10, Lists 20 (lists.lua), Tier Zero 30.
--
-- S.settings.trackerdock.at = { x, y } of the column's top left

local GAP = 8
local START = { 12, -12 }

local anchor = CreateFrame("Frame", nil, UIParent)
anchor:SetSize(1, 1)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)
anchor:SetPoint("TOPLEFT", START[1], START[2])

local docked = {} -- { frame =, order = }, top down

local function layout()
    local above
    for _, entry in ipairs(docked) do
        local frame = entry.frame
        if frame:IsShown() then
            frame:ClearAllPoints()
            if above then
                frame:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -GAP)
            else
                frame:SetPoint("TOPLEFT", anchor)
            end
            above = frame
        end
    end
end

local dock = {}
S.dock = dock

-- False with the dock off: the frame places itself
function dock.add(frame, order)
    if not S.settings.trackerdock.enabled then return false end
    table.insert(docked, { frame = frame, order = order })
    table.sort(docked, function(a, b) return a.order < b.order end)
    frame:HookScript("OnShow", layout)
    frame:HookScript("OnHide", layout)
    layout()
    return true
end

function dock.startMoving()
    anchor:StartMoving()
end

-- Saved by its top left, then pinned there again
function dock.stopMoving()
    anchor:StopMovingOrSizing()
    local at = { anchor:GetLeft(), anchor:GetTop() - UIParent:GetHeight() }
    S.settings.trackerdock.at = at
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", at[1], at[2])
end

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Bindings/events
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

S.register.playerLogin(function()
    local at = S.settings.trackerdock.at or START
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", at[1], at[2])
end)
