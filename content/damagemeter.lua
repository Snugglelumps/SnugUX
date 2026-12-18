--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Blizzard's damage meter, as content for an anchor region
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("anchors")

local OFFSETS = { top = 0, right = 0, bottom = 0, left = 0 }

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function place(rect)
    if C_CVar.GetCVar("damageMeterEnabled") == "0" then
        C_CVar.SetCVar("damageMeterEnabled", "1")
    end

    local frame = DamageMeterSessionWindow1

    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, rect.corner, rect.x, rect.y)
    frame:SetSize(rect.width, rect.height)
    frame:SetClampedToScreen(false)

    local setting = Enum.EditModeDamageMeterSetting
    S.core.injectLayout(frame, rect, {
        [setting.FrameWidth]  = rect.width,
        [setting.FrameHeight] = rect.height,
    })
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Registration
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.anchors.register("Damage Meter", {
    offsets = OFFSETS,
    place   = place,
})
