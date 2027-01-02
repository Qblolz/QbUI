local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local MAX_RETRIES = 20
local retryCount = 0

local function Copy(source)
    if type(source) ~= "table" then
        return source
    end
    local target = {}
    for key, value in pairs(source) do
        target[key] = Copy(value)
    end
    return target
end

local function Merge(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then
        return
    end
    for key, value in pairs(src) do
        if type(value) == "table" then
            if type(dst[key]) ~= "table" then
                dst[key] = {}
            end
            Merge(dst[key], value)
        else
            dst[key] = value
        end
    end
end

local function ApplyPreset()
    local preset = _G.QbUIAfflictedPresetDB
    if type(preset) ~= "table" then
        return false, "preset data is missing"
    end

    local Afflicted = _G.Afflicted
    local db = Afflicted and Afflicted.db
    if not db or type(db.profile) ~= "table" then
        return false, "Afflicted is not initialized"
    end
    if type(Afflicted.defaults) ~= "table" or type(Afflicted.defaults.profile) ~= "table" then
        return false, "Afflicted defaults are not ready"
    end

    local profile = db.profile
    for key in pairs(profile) do
        profile[key] = nil
    end

    Merge(profile, Copy(Afflicted.defaults.profile))
    Merge(profile, Copy(preset))

    if type(Afflicted.Reload) == "function" then
        Afflicted:Reload()
    end

    local registry = LibStub("AceConfigRegistry-3.0", true)
    if registry and registry.NotifyChange then
        registry:NotifyChange("Afflicted")
    end

    return true
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "Afflicted",
    defaults = {
        enabled = true,
    },
})

Module.settings = Module.settings or { enabled = true }
ns.module = Module

function Module:Apply()
    if self.settings.enabled == false then
        return
    end

    retryCount = 0

    local function TryApply()
        local applied, reason = ApplyPreset()
        if applied then
            retryCount = 0
            return
        end

        if retryCount < MAX_RETRIES and C_Timer and C_Timer.After then
            retryCount = retryCount + 1
            C_Timer.After(1, function()
                if self.settings.enabled ~= false then
                    TryApply()
                end
            end)
        end
    end

    core:RunOutOfCombat(TryApply)
end

function Module:GetOptions()
    local module = self

    return {
        type = "group",
        name = self.name,
        args = {
            enabled = {
                type = "toggle",
                name = "Enable Afflicted preset",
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
                name = "Apply Afflicted preset",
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
    if event == "ADDON_LOADED" and addonName ~= "Afflicted" and addonName ~= ADDON_NAME then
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

SLASH_QAFFPRESET1 = "/qaffpreset"
SlashCmdList["QAFFPRESET"] = function()
    local ok, reason = ApplyPreset()
    print("|cff00ffffQbUI-Afflicted:|r preset " .. (ok and "applied" or ("failed: " .. tostring(reason))))
end
