local ADDON_NAME, ns = ...

local core = ns.core

ns.presets = {}
ns.presetsByID = {}

-- Scale must always be applied before the EditMode layout and has no toggle.
local ALWAYS_ENABLED = {
    ["Preset-Scale"] = true,
}

local PRESET_NAMES = {
    ["Preset-Scale"] = "Interface Scale",
    ["Preset-Misc"] = "Misc",
    ["Preset-Chat"] = "Chat",
    ["Preset-CVars"] = "CVars",
}

local function GetPresetSettings(id)
    local db = _G.QbUIDB
    if type(db) ~= "table" then
        return nil
    end

    if type(db.presets) ~= "table" then
        db.presets = {}
    end

    local settings = db.presets[id]
    if type(settings) ~= "table" then
        settings = {}
        db.presets[id] = settings
    end

    return settings
end

function ns.IsPresetEnabled(id)
    if ALWAYS_ENABLED[id] then
        return true
    end

    local settings = GetPresetSettings(id)
    return not (settings and settings.enabled == false)
end

function ns.SetPresetEnabled(id, enabled)
    if ALWAYS_ENABLED[id] then
        return
    end

    local settings = GetPresetSettings(id)
    if not settings then
        return
    end

    settings.enabled = enabled and true or false

    if settings.enabled then
        local preset = ns.presetsByID[id]
        if preset then
            local function ApplyAgain()
                local ok, err = pcall(preset.apply)
                if not ok then
                    core:PrintError(preset.id .. ": " .. tostring(err))
                end
            end

            if core and core.RunOutOfCombat then
                core:RunOutOfCombat(ApplyAgain)
            else
                ApplyAgain()
            end
        end
    end
end

function ns.RegisterPreset(id, apply)
    local preset = { id = id, apply = apply }
    ns.presets[#ns.presets + 1] = preset
    ns.presetsByID[id] = preset
    return preset
end

function ns.ApplyPreset()
    core:RunOutOfCombat(function()
        for index = 1, #ns.presets do
            local preset = ns.presets[index]
            if ns.IsPresetEnabled(preset.id) then
                local ok, err = pcall(preset.apply)
                if not ok then
                    core:PrintError(preset.id .. ": " .. tostring(err))
                end
            end
        end
    end)
end

function ns.BuildPresetOptions()
    local args = {}
    local order = 0

    for index = 1, #ns.presets do
        local preset = ns.presets[index]
        if not ALWAYS_ENABLED[preset.id] then
            local id = preset.id
            order = order + 1
            args[id] = {
                type = "toggle",
                name = PRESET_NAMES[id] or id,
                order = order,
                width = "full",
                get = function()
                    return ns.IsPresetEnabled(id)
                end,
                set = function(_, value)
                    ns.SetPresetEnabled(id, value)
                end,
            }
        end
    end

    args._info = {
        type = "description",
        name = "Disabled presets are not re-applied on login.",
        order = 0,
        fontSize = "medium",
    }

    return args
end
