local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local MAX_RETRIES = 20
local retryCount = 0

local function Copy(source)
    local target = {}
    if type(source) ~= "table" then
        return target
    end
    for key, value in pairs(source) do
        if type(value) == "table" then
            target[key] = Copy(value)
        else
            target[key] = value
        end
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
    local preset = _G.QbUIDiminishingReturnsPresetDB
    if type(preset) ~= "table" or type(preset.profile) ~= "table" then
        return false, "preset data is missing"
    end

    local addon = _G.DiminishingReturns
    local db = addon and addon.db
    if not db or not db.profile then
        return false, "DiminishingReturns is not initialized"
    end

    -- The preset is a complete snapshot: replace the category and icon
    -- tables so no stale keys from a previous configuration remain.
    db.profile.categories = Copy(preset.profile.categories)
    db.profile.icons = Copy(preset.profile.icons)

    for key, value in pairs(preset.profile) do
        if key ~= "categories" and key ~= "icons" then
            db.profile[key] = value
        end
    end

    for name, values in pairs(preset.namespaces or {}) do
        -- Namespaces live on the AceDB object (db.children) and are
        -- registered by DiminishingReturns' frame support modules.
        local namespace = db.GetNamespace and db:GetNamespace(name, true)
        if namespace and namespace.profile then
            Merge(namespace.profile, values)
        end
    end

    -- Drop the cached category icons so the custom icon table takes effect
    -- without a /reload.
    if addon.ICONS then
        wipe(addon.ICONS)
    end

    if addon.SendMessage then
        addon:SendMessage("OnProfileChanged")
        addon:SendMessage("OnConfigChanged", "pveMode", db.profile.pveMode)
    end

    return true
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "Diminishing Returns",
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
        local applied = ApplyPreset()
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
        name = "Diminishing Returns",
        args = {
            enabled = {
                type = "toggle",
                name = "Enable Diminishing Returns preset",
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
                name = "Apply Diminishing Returns preset",
                order = 2,
                width = "full",
                func = function()
                    module:Apply()
                end,
            },
        },
    }
end
