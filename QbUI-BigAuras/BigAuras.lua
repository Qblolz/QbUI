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

-- Build a fresh unit profile from BigAuras' own defaults, but reset spell
-- priorities to the canonical BigAurasSpells table. The snapshot only stores
-- the overrides from the saved profile; spells absent from it must stay at the
-- addon's normal priority instead of inheriting stale overrides from the
-- current profile.
local function BuildUnitProfile(BigAuras, unit)
    local defaults = BigAuras.defaults and BigAuras.defaults.profile and BigAuras.defaults.profile[unit]
    local unitProfile = Copy(defaults or {})

    local spells = _G.BigAurasSpells and _G.BigAurasSpells.spells
    if type(spells) == "table" then
        unitProfile.spells = Copy(spells)
    else
        unitProfile.spells = unitProfile.spells or {}
    end

    local categories = _G.BigAurasCategories
    if type(categories) == "table" then
        unitProfile.categories = Copy(categories)
    end
    if type(unitProfile.categories) == "table" then
        for _, category in pairs(unitProfile.categories) do
            if type(category) == "table" and category.sArenaHighlight == nil then
                category.sArenaHighlight = true
            end
        end
    end

    return unitProfile
end

local function ApplyPreset()
    local preset = _G.QbUIBigAurasPresetDB
    if type(preset) ~= "table" then
        return false, "preset data is missing"
    end

    local BigAuras = _G.BigAuras
    local db = BigAuras and BigAuras.db
    if not db or type(db.profile) ~= "table" then
        return false, "BigAuras is not initialized"
    end
    if not (BigAuras.GetUnits and _G.BigAurasSpells and _G.BigAurasSpells.spells) then
        return false, "BigAuras spell data is not ready"
    end

    local profile = db.profile
    local minimap = type(profile.minimap) == "table" and profile.minimap or {}

    -- Preserve the minimap table reference: LibDBIcon keeps it from
    -- Config:OnInitialize, so replacing it would leave the minimap button on
    -- a stale table.
    for key in pairs(profile) do
        profile[key] = nil
    end
    profile.minimap = minimap
    for key in pairs(minimap) do
        minimap[key] = nil
    end
    minimap.hide = false

    local units = BigAuras:GetUnits()
    local unitSet = {}
    for _, unit in ipairs(units) do
        unitSet[unit] = true
    end

    for _, unit in ipairs(units) do
        local unitProfile = BuildUnitProfile(BigAuras, unit)
        Merge(unitProfile, preset[unit] or {})
        profile[unit] = unitProfile
    end

    for key, value in pairs(preset) do
        if not unitSet[key] and key ~= "minimap" then
            profile[key] = Copy(value)
        end
    end
    if profile.anchor == nil then
        profile.anchor = "Blizzard"
    end

    Merge(minimap, preset.minimap or {})

    if BigAuras.RefreshProfile then
        BigAuras:RefreshProfile()
    end
    if BigAuras.icon and BigAuras.icon.Refresh then
        pcall(BigAuras.icon.Refresh, BigAuras.icon, "BigAuras", minimap)
    end
    if BigAuras.UI and BigAuras.UI.Refresh then
        pcall(BigAuras.UI.Refresh, BigAuras.UI)
    end

    return true
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "BigAuras",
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
                name = "Enable BigAuras preset",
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
                name = "Apply BigAuras preset",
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
    if event == "ADDON_LOADED" and addonName ~= "BigAuras" and addonName ~= ADDON_NAME then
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
