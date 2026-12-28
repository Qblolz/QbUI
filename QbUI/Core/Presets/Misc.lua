local ADDON_NAME, ns = ...

local core = ns.core

local FRAME_SCALE = 1.2
local FSTACK_SCALE = 1.5
local fstackAttempts = 0

local SCALED_FRAMES = {
    "QuestLogFrame",
    "QuestLogDetailFrame",
    "WatchFrame",
    "SpellBookFrame",
    "CharacterFrame",
    "PlayerTalentFrame",
    "AchievementFrame",
    "LookingForGuildFrame",
    "PVEFrame",
    "PetJournalParent",
    "EncounterJournal",
    "StoreFrame",
    "MerchantFrame",
    "GossipFrame",
    "ClassTrainerFrame",
    "QuestFrame",
    "InspectFrame",
    "ReforgingFrame",
    "ItemSocketingFrame",
    "FriendsFrame",
    "SettingsPanel",
    "MacroFrame",
}

local TOOLTIPS = {
    "GameTooltip",
    "ItemRefTooltip",
    "ShoppingTooltip1",
    "ShoppingTooltip2",
    "ShoppingTooltip3",
    "SocialToastAnchorFrame",
}

local setupDone = false

local function ResizeTooltip(tooltip)
    if tooltip and tooltip.SetScale then
        tooltip:SetScale(FRAME_SCALE)
    end
end

local function ApplyFrameScale()
    for index = 1, #SCALED_FRAMES do
        local frame = _G[SCALED_FRAMES[index]]
        if frame and frame.SetScale then
            frame:SetScale(FRAME_SCALE)
        end
    end
end

local function SetupTooltips()
    for index = 1, #TOOLTIPS do
        local tooltip = _G[TOOLTIPS[index]]
        if tooltip and tooltip.HookScript and not tooltip.__qbuiMiscHooked then
            tooltip.__qbuiMiscHooked = true
            tooltip:HookScript("OnShow", ResizeTooltip)
        end
    end
end

local function SetupFrameStack()
    local tooltip = _G.FrameStackTooltip
    if not tooltip then
        if fstackAttempts < 10 and C_Timer and C_Timer.After then
            fstackAttempts = fstackAttempts + 1
            C_Timer.After(1, SetupFrameStack)
        end
        return
    end

    if not tooltip.__qbuiScaled then
        tooltip.__qbuiScaled = true
        tooltip:SetScale(FSTACK_SCALE)
        if tooltip.HookScript then
            tooltip:HookScript("OnShow", function(self)
                self:SetScale(FSTACK_SCALE)
            end)
        end
    end
end

local function SetupOnce()
    if setupDone then
        return
    end
    setupDone = true

    SetupTooltips()
    SetupFrameStack()

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:SetScript("OnEvent", function()
        core:RunOutOfCombat(function()
            ApplyFrameScale()
            SetupTooltips()
            SetupFrameStack()
        end)
    end)
end

local function ReapplyWatchFrame()
    local watchFrame = _G.WatchFrame
    if watchFrame and watchFrame.SetScale then
        watchFrame:SetScale(FRAME_SCALE)
    end
end

ns.RegisterPreset("Preset-Misc", function()
    SetupOnce()
    ApplyFrameScale()
    core:ScheduleTimer(ReapplyWatchFrame, 5)
end)
