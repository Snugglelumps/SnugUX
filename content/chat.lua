--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Chat, as content for an anchor region
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...
S.core.partOf("anchors")

local OFFSETS = { top = 2, right = 1, bottom = 1, left = 1 }

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Work
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function place(rect)
    local frame = ChatFrame1

    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, rect.corner, rect.x, rect.y)
    frame:SetSize(rect.width, rect.height)
    frame:SetClampedToScreen(false)

    -- moves the edit box to clear the tabs
    ChatFrame1EditBox:ClearAllPoints()
    ChatFrame1EditBox:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 25)
    ChatFrame1EditBox:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 10, 25)

    -- chat saves its size split into hundreds and the rest, 430 = 4 + 30
    local setting = Enum.EditModeChatFrameSetting
    S.core.injectLayout(frame, rect, {
        [setting.WidthHundreds]     = math.floor(rect.width / 100),
        [setting.WidthTensAndOnes]  = rect.width % 100,
        [setting.HeightHundreds]    = math.floor(rect.height / 100),
        [setting.HeightTensAndOnes] = rect.height % 100,
    })
end

--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Registration
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.anchors.register("Chat", {
    offsets = OFFSETS,
    place   = place,
})
