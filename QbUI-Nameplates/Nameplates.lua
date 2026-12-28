local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

-- Nameplates on this client:
--
--   * nameplates are rendered by C++ and inactive until the client is switched
--     to the "new" nameplate mode. That switch is a CVar, nameplateEnableNew,
--     exposed in Blizzard's own options as the InterfaceOptionsNamePlatePanel
--     NewNamePlate checkbox.
--   * while nameplateEnableNew = 0, C_NamePlate.GetNamePlates() stays empty,
--     NAME_PLATE_* events never reach addons and the nameplate scale CVars are
--     inert.
--   * after nameplateEnableNew = 1 the C_NamePlate API and the NAME_PLATE_*
--     events work, and the scale CVars become effective:
--     nameplateGlobalScale (0.5-1.5), nameplateHorizontalScale (1-2),
--     nameplateVerticalScale (1-3), nameplateSelectedScale (1-2).
--
-- The module keeps the CVar on, then drives those CVars. It never touches
-- individual nameplate frames, so nothing here can taint or break in combat.
-- Totem nameplate icons live in the standalone TotemNameplates addon.

local NEW_CVAR = "nameplateEnableNew"
local STYLE_CVAR = "nameplateStyle"
local FORCE_NAME_CVAR = "nameplateForceShowUnitName"

local FALLBACK_STYLES = {
    [0] = "Modern",
    [1] = "Thin",
    [2] = "Block",
    [3] = "Health focus",
    [4] = "Cast focus",
    [5] = "Legacy",
    [6] = "Classic",
}

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local Nameplates = core:RegisterModule({
    id = ADDON_NAME,
    name = "Nameplates",
    defaults = {
        enabled = true,
        enableNew = true,
        alwaysShowName = true,
        style = 6, -- Classic: flat bar, classic border, name above, level shown
        globalScale = 1.0,
        selectedScale = 1.0,
        horizontalScale = 1.0,
        verticalScale = 1.0,
    },
})

Nameplates.plateEvents = 0

local function hasAPI()
    return C_NamePlate and C_NamePlate.GetNamePlates ~= nil
end

local function setCvar(name, value)
    if GetCVar(name) == nil then
        return false
    end
    local current = tonumber(GetCVar(name))
    if current == nil or math.abs(current - value) > 0.0001 then
        SetCVar(name, tostring(value))
    end
    return true
end

local function setStringCvar(name, value)
    if GetCVar(name) == nil then
        return false
    end
    if GetCVar(name) ~= value then
        SetCVar(name, value)
    end
    return true
end

function Nameplates:Apply()
    if not self.settings.enabled then
        return
    end

    local settings = self.settings
    -- Carry over the old single "scale" key if it is still present.
    if not settings.migrated then
        settings.migrated = true
        if type(settings.scale) == "number" and settings.scale ~= 1 and settings.globalScale == 1 then
            settings.globalScale = math.max(0.5, math.min(1.5, settings.scale))
        end
        settings.scale = nil
    end

    if GetCVar(NEW_CVAR) == nil then
        if not self.warnedMissingCvar then
            self.warnedMissingCvar = true
            core:PrintError("CVar nameplateEnableNew does not exist on this client - the module cannot do anything.")
        end
        return
    end

    if settings.enableNew and GetCVar(NEW_CVAR) ~= "1" then
        SetCVar(NEW_CVAR, "1")
        core:Print("New nameplate mode enabled. /reload once so the client rebuilds its nameplates.")
    elseif not settings.enableNew and GetCVar(NEW_CVAR) == "1" then
        SetCVar(NEW_CVAR, "0")
        core:Print("New nameplate mode disabled. /reload once so the client rebuilds its nameplates.")
    end

    setCvar(STYLE_CVAR, settings.style)
    setCvar("nameplateGlobalScale", settings.globalScale)
    setCvar("nameplateSelectedScale", settings.selectedScale)
    setCvar("nameplateHorizontalScale", settings.horizontalScale)
    setCvar("nameplateVerticalScale", settings.verticalScale)
    setStringCvar(FORCE_NAME_CVAR, settings.alwaysShowName and "1" or "0")
end

function Nameplates:Disable()
    setStringCvar(FORCE_NAME_CVAR, "0")
end

local function statusText()
    if not hasAPI() then
        return "C_NamePlate is not available on this client."
    end
    if GetCVar(NEW_CVAR) ~= "1" then
        return "New nameplates: OFF (nameplateEnableNew = 0). Enable them above, then /reload."
    end
    local count = 0
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
        count = #plates
    end
    return string.format("New nameplates: ON. Plates: %d. Events since load: %d.", count, Nameplates.plateEvents)
end

local function styleValues()
    local values = {}
    for i = 0, 6 do
        values[tostring(i)] = _G["NAMEPLATE_STYLE_OPTION_" .. i] or FALLBACK_STYLES[i] or tostring(i)
    end
    return values
end

local function scaleOption(text, key, order, minValue, maxValue)
    return core:Option(Nameplates, key, {
        type = "range",
        name = text,
        order = order,
        min = minValue,
        max = maxValue,
        step = 0.05,
        width = "full",
    })
end

function Nameplates:GetOptions()
    return {
        type = "group",
        name = self.name,
        desc = "Includes CVar nameplateEnableNew. Without it the client keeps the old nameplates: "
            .. "GetNamePlates() is empty, NAME_PLATE_* events do not fire and the scale sliders below do nothing.",
        args = {
            enabled = core:Option(self, "enabled", {
                type = "toggle",
                name = "Enable module",
                order = 1,
                width = "full",
            }),
            enableNew = core:Option(self, "enableNew", {
                type = "toggle",
                name = "New nameplates",
                order = 2,
                width = "full",
            }),
            alwaysShowName = core:Option(self, "alwaysShowName", {
                type = "toggle",
                name = "Always show name",
                desc = "By default the new nameplates only draw the mob name for your current target. "
                    .. "This sets nameplateForceShowUnitName, so every enemy plate keeps its name.",
                order = 2.25,
                width = "full",
            }),
            style = {
                type = "select",
                name = "Style",
                desc = "CVar nameplateStyle - the client's own nameplate skins. Classic (6) is the flat bar "
                    .. "with the classic border, name above the bar and level shown; Legacy (5) keeps the modern "
                    .. "bar but colors the name. Applied instantly, no reload.",
                order = 2.5,
                width = "full",
                values = styleValues(),
                get = function() return tostring(self.settings.style or 6) end,
                set = function(_, value)
                    self.settings.style = tonumber(value)
                    core:ApplyModule(self)
                end,
            },
            globalScale = scaleOption("Global scale", "globalScale", 3, 0.5, 1.5),
            selectedScale = scaleOption("Selected scale", "selectedScale", 4, 1.0, 2.0),
            horizontalScale = scaleOption("Horizontal scale", "horizontalScale", 5, 1.0, 2.0),
            verticalScale = scaleOption("Vertical scale", "verticalScale", 6, 1.0, 3.0),
            status = {
                type = "description",
                name = statusText,
                order = 7,
                fontSize = "medium",
            },
        },
    }
end

-- Diagnostics: /qbnp
Nameplates.eventFrame = CreateFrame("Frame")
Nameplates.eventFrame:SetScript("OnEvent", function()
    Nameplates.plateEvents = Nameplates.plateEvents + 1
end)
for _, event in ipairs({ "NAME_PLATE_CREATED", "NAME_PLATE_UNIT_ADDED" }) do
    pcall(Nameplates.eventFrame.RegisterEvent, Nameplates.eventFrame, event)
end

SLASH_QBNP1 = "/qbnp"
SlashCmdList.QBNP = function(input)
    input = strtrim((input or ""):lower())
    if input == "on" then
        SetCVar(NEW_CVAR, "1")
    elseif input == "off" then
        SetCVar(NEW_CVAR, "0")
    end

    print("|cff00ffffQbUI nameplates|r")
    print("  " .. NEW_CVAR .. " = " .. tostring(GetCVar(NEW_CVAR)))
    print("  C_NamePlate: " .. (hasAPI() and "yes" or "no"))
    if hasAPI() then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        print("  GetNamePlates(): " .. (ok and tostring(#plates) or "error"))
        if C_NamePlate.GetNamePlateEnemySize then
            local ok2, w, h = pcall(C_NamePlate.GetNamePlateEnemySize)
            print("  enemy size: " .. (ok2 and tostring(w) .. "x" .. tostring(h) or "error"))
        end
        if C_NamePlate.GetNamePlateFriendlySize then
            local ok3, w, h = pcall(C_NamePlate.GetNamePlateFriendlySize)
            print("  friendly size: " .. (ok3 and tostring(w) .. "x" .. tostring(h) or "error"))
        end
    end
    print("  NAME_PLATE_* events since load: " .. tostring(Nameplates.plateEvents))
    local styleValue = tonumber(GetCVar(STYLE_CVAR))
    print("  " .. STYLE_CVAR .. " = " .. tostring(GetCVar(STYLE_CVAR))
        .. " (" .. (styleValue and styleValues()[tostring(math.floor(styleValue))] or "?") .. ")")
    print("  CVars: global=" .. tostring(GetCVar("nameplateGlobalScale"))
        .. " selected=" .. tostring(GetCVar("nameplateSelectedScale"))
        .. " horizontal=" .. tostring(GetCVar("nameplateHorizontalScale"))
        .. " vertical=" .. tostring(GetCVar("nameplateVerticalScale")))
    print("  " .. statusText())
end
