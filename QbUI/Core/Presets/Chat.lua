local ADDON_NAME, ns = ...

local CHAT_FONT_SIZE = 16
local DEFAULT_ALPHA = DEFAULT_CHATFRAME_ALPHA or 0.25

-- Mirrors WTF\Account\QBIFRE\Reborn\Qb\chat-cache.txt
-- Snapshot date: 2026-10-22
-- alpha is stored in the cache as a 0..255 value.
-- Tab order follows the DOCKED values from the cache: main chat dock with
-- "Группа" as the only undocked window.
local CHAT_WINDOWS = {
    {
        name = "Общий",
        alpha = 153 / 255,
        docked = true,
        select = true,
        position = { "BOTTOMLEFT", 0.015253, 0.038737 },
        size = { 608.000061, 175.574066 },
        messages = {
            "SYSTEM", "SYSTEM_NOMENU", "SAY", "EMOTE", "YELL", "OFFICER",
            "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_WHISPER",
            "MONSTER_BOSS_EMOTE", "MONSTER_BOSS_WHISPER", "ERRORS", "AFK", "DND",
            "IGNORED", "BG_HORDE", "BG_ALLIANCE", "BG_NEUTRAL", "COMBAT_FACTION_CHANGE",
            "SKILL", "LOOT", "MONEY", "CHANNEL", "ACHIEVEMENT", "TARGETICONS",
            "BN_WHISPER_INFORM", "BN_CONVERSATION", "BN_INLINE_TOAST_ALERT",
            "BN_WHISPER_PLAYER_OFFLINE",
        },
    },
    {
        name = "Журнал боя",
        alpha = 130 / 255,
        docked = true,
        messages = {
            "OPENING", "TRADESKILLS", "PET_INFO", "COMBAT_XP_GAIN",
            "COMBAT_HONOR_GAIN", "COMBAT_MISC_INFO",
        },
    },
    {
        name = "Группа",
        alpha = 119 / 255,
        docked = false,
        position = { "BOTTOMLEFT", 0.015253, 0.245863 },
        size = { 445.536896, 171.391159 },
        messages = {
            "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
            "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER",
        },
    },
    {
        name = "Гильдия",
        alpha = 119 / 255,
        docked = true,
        messages = { "GUILD", "GUILD_ACHIEVEMENT" },
    },
    {
        name = "/w",
        alpha = 104 / 255,
        docked = true,
        messages = { "WHISPER", "CHANNEL", "BN_WHISPER" },
    },
    {
        name = "LFG",
        alpha = 124 / 255,
        docked = true,
        messages = { "CHANNEL" },
        channels = { "Мир" },
    },
    {
        name = "LFG H",
        alpha = 124 / 255,
        docked = true,
        messages = { "CHANNEL" },
        channels = { "Мир(О)" },
    },
    {
        name = "LFG A",
        alpha = 132 / 255,
        docked = true,
        messages = { "CHANNEL" },
        channels = { "Мир(А)" },
    },
}

local channelRetryScheduled = false

local function FindChatWindowByName(name)
    if not FCF_GetChatWindowInfo then
        return nil
    end
    for index = 1, NUM_CHAT_WINDOWS do
        local frame = _G["ChatFrame" .. index]
        if frame then
            local ok, windowName = pcall(FCF_GetChatWindowInfo, index)
            if ok and windowName == name then
                return frame, index
            end
        end
    end
    return nil
end

local function EnsureChatWindow(def)
    local frame = FindChatWindowByName(def.name)
    if not frame and FCF_OpenNewWindow then
        local created = FCF_OpenNewWindow(def.name)
        frame = created or FindChatWindowByName(def.name)
        if frame and FCF_SetWindowName then
            FCF_SetWindowName(frame, def.name)
        end
    end
    return frame
end

local function ApplyWindowStyle(frame, def)
    if FCF_SetChatWindowFontSize then
        FCF_SetChatWindowFontSize(nil, frame, CHAT_FONT_SIZE)
    end
    if FCF_SetWindowColor then
        FCF_SetWindowColor(frame, 0, 0, 0)
    end
    if FCF_SetWindowAlpha then
        FCF_SetWindowAlpha(frame, def.alpha or DEFAULT_ALPHA)
    end
    if FCF_SetLocked then
        FCF_SetLocked(frame, true)
    end
    if FCF_SetUninteractable then
        pcall(FCF_SetUninteractable, frame, false)
    end
end

local function ApplyWindowMessages(frame, def)
    if ChatFrame_RemoveAllMessageGroups then
        ChatFrame_RemoveAllMessageGroups(frame)
    end
    if ChatFrame_AddMessageGroup then
        for _, group in ipairs(def.messages or {}) do
            pcall(ChatFrame_AddMessageGroup, frame, group)
        end
    end
end

local function HasChannel(frame, channel)
    if not frame.channelList then
        return false
    end
    for _, value in pairs(frame.channelList) do
        if value == channel then
            return true
        end
    end
    return false
end

-- Only adds channels that are already joined, so the saved channel list is
-- never wiped while a custom channel is still being joined on login.
local function ApplyWindowChannels(frame, def)
    if not ChatFrame_AddChannel then
        return
    end
    for _, channel in ipairs(def.channels or {}) do
        if not HasChannel(frame, channel) then
            pcall(ChatFrame_AddChannel, frame, channel)
        end
    end
end

local function GetDockFrameCount()
    if FCFDock_GetChatFrames and GENERAL_CHAT_DOCK then
        local ok, frames = pcall(FCFDock_GetChatFrames, GENERAL_CHAT_DOCK)
        if ok and frames then
            return #frames
        end
    end
    return 0
end

local function ApplyDocking(frame, def)
    if def.docked then
        if not frame.isDocked and FCF_DockFrame then
            FCF_DockFrame(frame, GetDockFrameCount() + 1, false)
        end
    elseif frame.isDocked and FCF_UnDockFrame then
        FCF_UnDockFrame(frame)
    end
end

local function ApplyWindowGeometry(frame, def)
    -- Chat positions and sizes are owned by EditMode/layout, not by QbUI.
    return
end

local function EnsureChannels()
    for _, def in ipairs(CHAT_WINDOWS) do
        local frame = def.channels and FindChatWindowByName(def.name)
        if frame then
            ApplyWindowChannels(frame, def)
        end
    end
end

local function ApplyChatWindows()
    local frames = {}
    for _, def in ipairs(CHAT_WINDOWS) do
        local frame = EnsureChatWindow(def)
        if frame then
            frames[def.name] = frame
            ApplyWindowStyle(frame, def)
            ApplyWindowMessages(frame, def)
            ApplyWindowChannels(frame, def)
        end
    end

    for _, def in ipairs(CHAT_WINDOWS) do
        local frame = frames[def.name]
        if frame then
            ApplyDocking(frame, def)
        end
    end

    for _, def in ipairs(CHAT_WINDOWS) do
        local frame = frames[def.name]
        if frame and def.position then
            ApplyWindowGeometry(frame, def)
        end
    end

    local main = frames["Общий"]
    if main and FCF_SelectDockFrame then
        pcall(FCF_SelectDockFrame, main)
    end

    local group = frames["Группа"]
    if group then
        if not group.isDocked then
            if FCF_SetTabPosition then
                pcall(FCF_SetTabPosition, group, 0)
            end
            group:Show()
            local tab = _G[group:GetName() .. "Tab"]
            if tab then
                tab:Show()
            end
        end
    end

    -- Custom channels can still be joining right after login, retry once.
    if not channelRetryScheduled and ns.core and ns.core.ScheduleTimer then
        channelRetryScheduled = true
        ns.core:ScheduleTimer(function()
            channelRetryScheduled = false
            EnsureChannels()
        end, 5)
    end
end

ns.RegisterPreset("Preset-Chat", ApplyChatWindows)
