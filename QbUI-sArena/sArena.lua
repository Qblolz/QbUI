local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local retryCount = 0

local function Merge(dst, src)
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
    local sArena = _G.sArena
    if not sArena or not sArena.db or not sArena.db.profile then
        return false, "sArena is not initialized"
    end

    if type(QbUISirArenaPresetDB) ~= "table" then
        return false, "preset data is missing"
    end

    Merge(sArena.db.profile, QbUISirArenaPresetDB)

    if sArena.RefreshConfig then
        sArena:RefreshConfig()
    end

    return true
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "sArena",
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

    local function TryApply()
        local applied, reason = ApplyPreset()
        if applied then
            retryCount = 0
            return
        end

        if retryCount < 20 and C_Timer and C_Timer.After then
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
        name = "sArena",
        args = {
            enabled = {
                type = "toggle",
                name = "Enable sArena preset",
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
                name = "Apply sArena preset",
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
    if event == "ADDON_LOADED" and addonName ~= "sArena_SirusReborn" and addonName ~= ADDON_NAME then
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
