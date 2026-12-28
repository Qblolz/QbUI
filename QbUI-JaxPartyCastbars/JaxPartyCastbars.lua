local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local MAX_RETRIES = 20
local retryCount = 0

-- Snapshot source: WTF\Account\QBIFRE\SavedVariables\JaxPartyCastbars.lua
-- ("Default" profile), 2026-12-24.
local defaults = {
    enabled = true,
    offsetX = 177.86,
    offsetY = 0,
    scale = 1,
    attachPointBar = "CENTER",
    attachPointFrame = "CENTER",
    selfCasts = false,
}

local attachValues = {
    CENTER = "CENTER",
    TOP = "TOP",
    RIGHT = "RIGHT",
    BOTTOM = "BOTTOM",
    LEFT = "LEFT",
    TOPRIGHT = "TOPRIGHT",
    TOPLEFT = "TOPLEFT",
    BOTTOMRIGHT = "BOTTOMRIGHT",
    BOTTOMLEFT = "BOTTOMLEFT",
}

local function GetJax()
    return _G.JaxPartyCastBars
end

local function ApplyPreset(module)
    local jax = GetJax()
    local db = jax and jax.db
    if not db or not db.profile then
        return false, "JaxPartyCastbars is not initialized"
    end

    local settings = module.settings or defaults
    local profile = db.profile
    profile.offsetX = tonumber(settings.offsetX) or defaults.offsetX
    profile.offsetY = tonumber(settings.offsetY) or defaults.offsetY
    profile.scale = tonumber(settings.scale) or defaults.scale
    profile.attachPointBar = attachValues[settings.attachPointBar] and settings.attachPointBar or defaults.attachPointBar
    profile.attachPointFrame = attachValues[settings.attachPointFrame] and settings.attachPointFrame or defaults.attachPointFrame
    profile.selfCasts = settings.selfCasts and true or false

    local jpc = _G.JPC
    if jpc and jpc.UpdateBars then
        jpc:UpdateBars()
    end

    return true
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "JaxPartyCastbars",
    defaults = defaults,
})

ns.module = Module

function Module:Apply()
    if self.settings.enabled == false then
        return
    end

    retryCount = 0

    local function TryApply()
        local applied = ApplyPreset(self)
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

    local function opt(key, option)
        return core:Option(module, key, option)
    end

    return {
        type = "group",
        name = self.name,
        args = {
            enabled = opt("enabled", {
                type = "toggle",
                name = "Enable JaxPartyCastbars preset",
                order = 1,
                width = "full",
            }),
            apply = {
                type = "execute",
                name = "Apply JaxPartyCastbars preset",
                order = 2,
                width = "full",
                func = function()
                    module:Apply()
                end,
            },
            offsetX = opt("offsetX", {
                type = "range",
                name = "X offset",
                order = 3,
                width = "full",
                min = -100,
                max = 300,
                step = 1,
            }),
            offsetY = opt("offsetY", {
                type = "range",
                name = "Y offset",
                order = 4,
                width = "full",
                min = -100,
                max = 300,
                step = 1,
            }),
            scale = opt("scale", {
                type = "range",
                name = "Scale",
                order = 5,
                width = "full",
                min = 0.1,
                max = 3,
                step = 0.05,
            }),
            attachPointBar = opt("attachPointBar", {
                type = "select",
                name = "Raid frame attach point",
                order = 6,
                width = "full",
                values = attachValues,
                style = "dropdown",
            }),
            attachPointFrame = opt("attachPointFrame", {
                type = "select",
                name = "Spell bar attach point",
                order = 7,
                width = "full",
                values = attachValues,
                style = "dropdown",
            }),
            selfCasts = opt("selfCasts", {
                type = "toggle",
                name = "Show my own casts",
                order = 8,
                width = "full",
            }),
        },
    }
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, addonName)
    if event == "ADDON_LOADED" and addonName ~= "JaxPartyCastbars" and addonName ~= ADDON_NAME then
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
