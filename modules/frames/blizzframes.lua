--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Globals, locals, you name it
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Settings and Controls
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local module = S.core.declareModule("blizzframes", {
    group = "frames",
    title = "Blizzard Frames",
    blurb = "Hides and tidies up bits of Blizzard's default UI.",
})

module:section("Chat")
module:checkbox("socialButton", {
    label   = "Disable Social Button",
    default = true,
})

module:checkbox("chatButtonFrame", {
    label   = "Disable Chat Button Frame",
    default = true,
})

module:checkbox("chatTabHighlight", {
    label   = "Disable Chat Tab Highlights",
    default = true,
})

module:section("Damage Meter")
module:checkbox("damageMeterHeader", {
    label   = "Disable Damage Meter Header",
    default = true,
})

module:section("Miscellaneous")

module:checkbox("microMenu", {
    label = "Disable Micro Menu",
    default = true,
})

module:checkbox("stanceButtons", {
    label = "Disable Stance Buttons",
    default = true,
})

--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  WORK: Chat Frames
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###

local function formatChat()
    local partFrames = {
        "TopTexture",
        "BottomTexture",
        "RightTexture",
        "LeftTexture",
        "Background",
        "TopRightTexture",
        "TopLeftTexture",
        "BottomLeftTexture",
        "BottomRightTexture"
    }

    -- sets alpha to 0 and hooks aphla changes to 0 for errything in chatTextures
    for i = 1, NUM_CHAT_WINDOWS do
        for _, part in ipairs(partFrames) do
            local frame = _G["ChatFrame" .. i .. part]

            frame:SetAlpha(0)

            hooksecurefunc(frame, "SetAlpha", function(self)
                if self:GetAlpha() ~= 0 then
                    self:SetAlpha(0)
                end
            end)
        end
    end

    local frames = {
        ChatFrame1EditBoxFocusLeft,
        ChatFrame1EditBoxFocusRight,
        ChatFrame1EditBoxFocusMid,
    }

    for _, frame in ipairs(frames) do
        frame:SetAlpha(0)

        hooksecurefunc(frame, "SetAlpha", function(self)
            if self:GetAlpha() ~= 0 then
                self:SetAlpha(0)
            end
        end)
    end

    local chatPieces = {
        ChatFrame1EditBoxLeft,
        ChatFrame1EditBoxMid,
        ChatFrame1EditBoxRight,
    }

    ChatFrame1EditBox:HookScript("OnEditFocusGained", function()
        for _, frame in ipairs(chatPieces) do
            frame:SetAlpha(0.8)
        end
    end)
    ChatFrame1EditBox:HookScript("OnEditFocusLost", function()
        for _, frame in ipairs(chatPieces) do
            frame:SetAlpha(0)
        end
    end)
end


local function _chatButtonFrame()
    local record = S.settings.blizzframes
    local frame = ChatFrame1ButtonFrame
    if record.chatButtonFrame then
        frame:Hide()
    else
        frame:Show()
    end
end


local function _socialButton()
    local record = S.settings.blizzframes
    local frame = QuickJoinToastButton
    if record.socialButton then
        frame:Hide()
    else
        frame:Show()
    end
end

local CHAT_ELEMENTS = {
    "",
    "Highlight",
    "Active",
}

local function _chatTabHighlight()
    for i = 1, 9 do
        if S.settings.blizzframes.chatTabHighlight then
            for _, element in ipairs(CHAT_ELEMENTS) do
                _G["ChatFrame" .. i .. "Tab"][element .. "Middle"]:Hide()
                _G["ChatFrame" .. i .. "Tab"][element .. "Right"]:Hide()
                _G["ChatFrame" .. i .. "Tab"][element .. "Left"]:Hide()
            end
        else
            _G["ChatFrame" .. i .. "Tab"].Middle:Show()
            _G["ChatFrame" .. i .. "Tab"].Right:Show()
            _G["ChatFrame" .. i .. "Tab"].Left:Show()
        end
    end
end
S.register.playerLogin(_chatTabHighlight)

S.register.playerLogin(function()
    hooksecurefunc("FCFTab_UpdateColors", _chatTabHighlight)
end)
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  WORK: Damage Meter
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###


local function formatDamageMeter()
    local frames = {
        DamageMeterSessionWindow1.MinimizeContainer.Background,
        DamageMeterSessionWindow1.MinimizeContainer.NotActive,
    }

    -- sets alpha to 0 and hooks aphla changes to 0 for errything in chatTextures
    for _, frame in ipairs(frames) do
        frame:SetAlpha(0)

        hooksecurefunc(frame, "SetAlpha", function(self)
            if self:GetAlpha() ~= 0 then
                self:SetAlpha(0)
            end
        end)
    end
end


local function _damageMeterHeader()
    local record = S.settings.blizzframes
    local frame = DamageMeterSessionWindow1
    if record.damageMeterHeader then
        frame.Header:Hide()
    else
        frame.Header:Show()
    end
end


local function _microMenu()
    local record = S.settings.blizzframes
    local frame = MicroMenu
    if record.microMenu then
        frame:Hide()
    else
        frame:Show()
    end
end


-- Stance buttons are secure, so Hide() is blocked in combat and Blizzard shows them again
-- whenever stances update. Parked in a hidden frame instead, they stay hidden whatever Blizzard does.
-- Tradeoff: moving secure buttons is blocked in combat too, so a change made in combat waits for a /reload.
local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()

local stanceBarParent = nil

local function _stanceButtons()
    if InCombatLockdown() then
        return
    end

    if stanceBarParent == nil then
        stanceBarParent = StanceButton1:GetParent()
    end

    for i = 1, 5 do
        local button = _G["StanceButton" .. i]
        if S.settings.blizzframes.stanceButtons then
            button:SetParent(hiddenParent)
        else
            button:SetParent(stanceBarParent)
        end
    end
end


local function hookHides()
    do -- Hook to hide MicroMenu
        hooksecurefunc(MicroMenu, "Show", function(self)
            if S.settings.blizzframes.microMenu then
                self:Hide()
            end
        end)
    end
end


--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###
--==# Bindings/events
--==###====---- - - -  -  -  -   -   -    -     -   -  -  -  -  - - - ----====###

S.register.playerLogin(formatChat)

S.register.playerLogin(_chatButtonFrame)
S.controls.blizzframes.chatButtonFrame:onChange(_chatButtonFrame)

S.controls.blizzframes.socialButton:onChange(_socialButton)
S.register.playerLogin(_socialButton)

S.register.playerLogin(formatDamageMeter)

S.register.playerLogin(_damageMeterHeader)
S.controls.blizzframes.damageMeterHeader:onChange(_damageMeterHeader)

S.register.playerLogin(_microMenu)
S.controls.blizzframes.microMenu:onChange(_microMenu)

S.register.playerLogin(_stanceButtons)
S.controls.blizzframes.stanceButtons:onChange(_stanceButtons)

S.register.playerLogin(hookHides)


S.controls.blizzframes.chatTabHighlight:onChange(_chatTabHighlight)