local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local PRESET_PROFILE = "Default"
local MODULES = {
    "Swing", "Buff", "Interrupt", "Flight", "Pet", "Player", "GCD",
    "Focus", "Target", "Mirror", "Range", "Tradeskill", "Timer", "Latency",
    "EnemyCasts",
}

local VALUE_MAP = {
    ["Слева"] = "left",
    ["Справа"] = "right",
    ["Сверху"] = "up",
    ["Выше"] = "up",
    ["Снизу"] = "down",
    ["Игрок"] = "player",
    ["Сверху слева"] = "topleft",
    ["Сверху справа"] = "topright",
    ["Внизу слева"] = "bottomleft",
    ["Внизу справа"] = "bottomright",
    ["По центру"] = "center",
    ["Центр"] = "center",
}

local function NormalizeValue(value)
    if type(value) == "string" and VALUE_MAP[value] then
        return VALUE_MAP[value]
    end
    return value
end

local function Merge(dst, src)
    if type(src) ~= "table" or type(dst) ~= "table" then
        return
    end
    for key, value in pairs(src) do
        if type(value) == "table" then
            if type(dst[key]) ~= "table" then
                dst[key] = {}
            end
            Merge(dst[key], value)
        else
            dst[key] = NormalizeValue(value)
        end
    end
end

local function GetQuartz()
    return LibStub("AceAddon-3.0"):GetAddon("Quartz3", true)
end

local function ApplyPreset()
    if type(QuartzPresetDB) ~= "table" then
        return false, "preset data not loaded"
    end

    local quartz = GetQuartz()
    if not quartz or not quartz.db or not quartz.db.profile then
        return false, "Quartz is not initialized"
    end

    local profile = PRESET_PROFILE
    local source = QuartzPresetDB.profiles and QuartzPresetDB.profiles[profile]
    if not source then
        return false, "preset profile is missing"
    end

    local namespaceCount = 0
    for _ in pairs(quartz.db.children or {}) do
        namespaceCount = namespaceCount + 1
    end
    if namespaceCount == 0 then
        return false, "Quartz namespaces are not registered yet"
    end

    -- Root profile values (colors, cast time precision, etc.).
    Merge(quartz.db.profile, source)

    -- The source stores disabled modules as false. Rebuild the module table
    -- explicitly so modules added by newer Quartz versions keep their default.
    local sourceModules = source.modules or {}
    quartz.db.profile.modules = quartz.db.profile.modules or {}
    quartz.db.profile.modules["*"] = true
    for _, module in ipairs(MODULES) do
        quartz.db.profile.modules[module] = sourceModules[module] ~= false
    end
    quartz.db.profile.modules.EnemyCasts = false

    -- The player cast bar is the one module that must never end up disabled by
    -- a stale profile (e.g. when the "*" default key is missing).
    quartz.db.profile.modules.Player = true

    for namespaceName, preset in pairs(QuartzPresetDB.namespaces or {}) do
        -- Quartz3.db.namespaces contains raw SavedVariables tables; the
        -- namespace DB objects (with the active .profile table) are in
        -- Quartz3.db.children.
        local namespace = quartz.db.children and quartz.db.children[namespaceName]
        if namespace and namespace.profile and preset.profiles then
            Merge(namespace.profile, preset.profiles[profile])
        end
    end

    quartz:ApplySettings()
    return true
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "Quartz",
    defaults = {
        enabled = true,
    },
})

Module.settings = Module.settings or { enabled = true }
ns.module = Module

local retryCount = 0

function Module:Apply()
    if self.settings.enabled == false then
        return
    end
    local applied, reason = ApplyPreset()
    if applied then
        retryCount = 0
        return
    end
    if retryCount < 15 and C_Timer and C_Timer.After then
        retryCount = retryCount + 1
        C_Timer.After(1, function()
            if self.settings.enabled ~= false then
                self:Apply()
            end
        end)
    end
end

function Module:GetOptions()
    local module = self

    return {
        type = "group",
        name = self.name,
        args = {
            enabled = {
                type = "toggle",
                name = "Enable Quartz preset",
                order = 1,
                width = "full",
                get = function()
                    return module.settings.enabled ~= false
                end,
                set = function(_, value)
                    module.settings.enabled = value
                    module:Apply()
                end,
            },
            apply = {
                type = "execute",
                name = "Apply Quartz preset",
                order = 2,
                width = "full",
                func = function()
                    module:Apply()
                end,
            },
        },
    }
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, addonName)
    if event == "ADDON_LOADED" and addonName ~= "Quartz" and addonName ~= ADDON_NAME then
        return
    end
    local delay = event == "PLAYER_LOGIN" and 1 or 0
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            Module:Apply()
        end)
    else
        Module:Apply()
    end
end)

SLASH_QPRESET1 = "/qpreset"
SlashCmdList.QPRESET = function()
    local ok, reason = ApplyPreset()
    print("|cff00ffffQbUI-Quartz:|r preset " .. (ok and "applied" or ("failed: " .. tostring(reason))))
end
