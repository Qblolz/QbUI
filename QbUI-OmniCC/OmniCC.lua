local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local OUTLINES = {
    ["None"] = "NONE",
    ["Outline"] = "OUTLINE",
    ["Thick outline"] = "THICKOUTLINE",
    ["Outline monochrome"] = "OUTLINEMONOCHROME",
}

local STYLE_ORDER = { "soon", "seconds", "minutes", "hours", "charging" }
local BLACKLIST_GROUP_ID = "QbUIBlacklist"
local STYLE_LABELS = {
    soon = "Soon",
    seconds = "Seconds",
    minutes = "Minutes",
    hours = "Hours",
    charging = "Charging",
}

-- Snapshot source: WTF\Account\QBIFRE\SavedVariables\QbUI.lua
-- (QbUIDB.modules["QbUI-OmniCC"]), 2026-10-22.
local defaults = {
    enabled = true,
    showText = true,
    scaleText = true,
    fontFace = "Fonts\\FRIZQT___CYR.TTF",
    fontSize = 14,
    fontOutline = "OUTLINE",
    effect = "none",
    minDuration = 2,
    minSize = 0.6,
    minEffectDuration = 28,
    tenthsDuration = 5,
    mmSSDuration = 150,
    useBlacklist = true,
    blacklist = "FocusFrameBuff\nTargetFrameBuff\nWeakAurasCooldowndr_fear\nWeakAurasCooldowndr_poly\nWeakAurasCooldowndr_stun",
    styles = {
        soon = { r = 0.9607843137254902, g = 1, b = 0.9882352941176471, a = 1, scale = 1 },
        seconds = { r = 0.9411764705882353, g = 1, b = 0.9882352941176471, a = 1, scale = 1 },
        minutes = { r = 1, g = 1, b = 1, a = 1, scale = 1 },
        hours = { r = 1, g = 1, b = 1, a = 1, scale = 1 },
        charging = { r = 1, g = 0.98, b = 0.4, a = 0.8, scale = 0.65 },
    },
}

local OmniCCModule = core:RegisterModule({
    id = ADDON_NAME,
    name = L["OmniCC"],
    defaults = defaults,
})

-- Use the saved QbUIDB module settings (snapshotted from WTF) instead of
-- replacing them with this table. Core:InitializeModules() fills any missing
-- keys from defaults and keeps the table persistable.
ns.module = OmniCCModule


local function GetBaseTheme()
    local OmniCC = _G.OmniCC
    if not OmniCC or not OmniCC.db or not OmniCC.db.profile then
        return
    end

    if OmniCC.GetDefaultTheme then
        return OmniCC:GetDefaultTheme()
    end

    return OmniCC.db.profile.themes and OmniCC.db.profile.themes[DEFAULT]
end


local function ParsePatterns(text)
    local patterns = {}
    for line in tostring(text or ""):gmatch("[^\r\n,;]+") do
        line = strtrim(line)
        if line ~= "" then
            patterns[#patterns + 1] = line
        end
    end
    return patterns
end


local function ApplyBlacklist(module)
    local OmniCC = _G.OmniCC
    if not OmniCC or not OmniCC.db or not OmniCC.db.profile then
        return
    end

    local rules = OmniCC.db.profile.rules
    if not rules then
        return
    end

    local rule
    for _, value in ipairs(rules) do
        if value.id == BLACKLIST_GROUP_ID then
            rule = value
            break
        end
    end

    if not rule and OmniCC.AddRule then
        rule = OmniCC:AddRule(BLACKLIST_GROUP_ID)
    end
    if not rule then
        return
    end

    rule.patterns = ParsePatterns(module.settings.blacklist)
    rule.enabled = module.settings.useBlacklist and true or false

    -- OmniCC 10 uses themes for rules. A blacklist rule must point at a theme
    -- with text disabled; disabling the rule itself would make it not match.
    local blacklistTheme = OmniCC.GetTheme and OmniCC:GetTheme(BLACKLIST_GROUP_ID)
    if not blacklistTheme and OmniCC.AddTheme then
        blacklistTheme = OmniCC:AddTheme(BLACKLIST_GROUP_ID, "QbUI Blacklist")
    end
    if blacklistTheme then
        blacklistTheme.enableText = false
        rule.theme = BLACKLIST_GROUP_ID
    end

    if OmniCC.ReorderRules then
        OmniCC:ReorderRules()
    end
end


function OmniCCModule:Apply()
    -- QbUI initializes module settings during its own OnEnable. This module
    -- can receive ADDON_LOADED/PLAYER_ENTERING_WORLD earlier, so wait until
    -- the core has attached the saved QbUIDB table.
    if not self.settings then
        return
    end

    local base = GetBaseTheme()
    if not base then
        return
    end

    local OmniCC = _G.OmniCC
    local settings = self.settings

    base.enableText = settings.showText ~= false
    base.scaleText = settings.scaleText
    base.fontFace = settings.fontFace
    base.fontSize = settings.fontSize
    base.fontOutline = settings.fontOutline
    base.effect = settings.effect
    base.minDuration = settings.minDuration
    base.minSize = settings.minSize
    base.minEffectDuration = settings.minEffectDuration
    base.tenthsDuration = settings.tenthsDuration
    base.mmSSDuration = settings.mmSSDuration

    base.fontShadow = base.fontShadow or { r = 1, g = 1, b = 1, a = 0, x = 0, y = 0 }
    base.anchor = base.anchor or "CENTER"
    base.xOff = base.xOff or 0
    base.yOff = base.yOff or 0
    base.cooldownOpacity = base.cooldownOpacity or 1

    if not base.textStyles then
        local wildcard = OmniCC.db.profile.themes and OmniCC.db.profile.themes['**']
        base.textStyles = wildcard and wildcard.textStyles and CopyTable(wildcard.textStyles) or {}
    end
    for index = 1, #STYLE_ORDER do
        local key = STYLE_ORDER[index]
        local source = settings.styles[key]
        if source then
            local target = base.textStyles[key]
            if not target then
                target = {}
                base.textStyles[key] = target
            end
            target.r, target.g, target.b, target.a, target.scale =
                source.r, source.g, source.b, source.a, source.scale
        end
    end
    for _, key in ipairs({ "**", "days", "controlled" }) do
        if not base.textStyles[key] then
            base.textStyles[key] = { r = 1, g = 1, b = 1, a = 1, scale = 1 }
        end
    end

    ApplyBlacklist(self)

    if OmniCC.Cooldown then
        OmniCC.Cooldown:ForAll("UpdateSettings", true)
    end
    if OmniCC.Display then
        OmniCC.Display:ForAll("UpdateCooldownTextFont")
        OmniCC.Display:ForAll("UpdateCooldownTextPositionSizeAndColor")
        OmniCC.Display:ForAll("UpdateCooldownText")
    end
end


local function EffectValues()
    local values = {}
    local OmniCC = _G.OmniCC
    if OmniCC and OmniCC.FX and OmniCC.FX.All then
        for id, effect in OmniCC.FX:All() do
            values[effect.name or id] = id
        end
    elseif OmniCC and OmniCC.effects then
        for id, effect in pairs(OmniCC.effects) do
            values[effect.name or id] = id
        end
    end
    if next(values) == nil then
        values[L["None"]] = "none"
    end
    return values
end


function OmniCCModule:GetOptions()
    local module = self

    local function opt(key, option)
        return core:Option(module, key, option)
    end

    local function styleColor(key, order)
        return {
            type = "color",
            name = L[STYLE_LABELS[key]],
            order = order,
            hasAlpha = true,
            get = function()
                local style = module.settings.styles[key]
                return style.r, style.g, style.b, style.a
            end,
            set = function(_, r, g, b, a)
                local style = module.settings.styles[key]
                style.r, style.g, style.b, style.a = r, g, b, a
                module:Apply()
            end,
        }
    end

    local function styleScale(key, order)
        return {
            type = "range",
            name = L["Scale"] .. " (" .. L[STYLE_LABELS[key]] .. ")",
            order = order,
            min = 0.5,
            max = 2,
            step = 0.05,
            get = function()
                return module.settings.styles[key].scale
            end,
            set = function(_, value)
                module.settings.styles[key].scale = value
                module:Apply()
            end,
        }
    end

    local colorArgs = {}
    for index = 1, #STYLE_ORDER do
        local key = STYLE_ORDER[index]
        colorArgs[key .. "Color"] = styleColor(key, index * 2 - 1)
        colorArgs[key .. "Scale"] = styleScale(key, index * 2)
    end

    return {
        type = "group",
        name = self.name,
        args = {
            enabled = opt("enabled", {
                type = "toggle",
                name = L["Enable module"],
                order = 1,
                width = "full",
            }),

            text = {
                type = "group",
                name = L["Text"],
                inline = true,
                order = 2,
                args = {
                    showText = opt("showText", {
                        type = "toggle",
                        name = L["Show cooldown text"],
                        order = 1,
                        width = "full",
                    }),
                    scaleText = opt("scaleText", {
                        type = "toggle",
                        name = L["Scale text"],
                        order = 2,
                        width = "full",
                    }),
                    effect = opt("effect", {
                        type = "select",
                        name = L["Finish effect"],
                        order = 3,
                        values = EffectValues,
                    }),
                },
            },

            font = {
                type = "group",
                name = L["Font"],
                inline = true,
                order = 3,
                args = {
                    fontFace = opt("fontFace", {
                        type = "input",
                        name = L["Font face"],
                        order = 1,
                        width = "full",
                    }),
                    fontSize = opt("fontSize", {
                        type = "range",
                        name = L["Font size"],
                        order = 2,
                        min = 2,
                        max = 48,
                        step = 1,
                    }),
                    fontOutline = opt("fontOutline", {
                        type = "select",
                        name = L["Font outline"],
                        order = 3,
                        values = OUTLINES,
                    }),
                },
            },

            timing = {
                type = "group",
                name = L["Timing"],
                inline = true,
                order = 4,
                args = {
                    minDuration = opt("minDuration", {
                        type = "range",
                        name = L["Min duration"],
                        order = 1,
                        min = 0,
                        max = 30,
                        step = 0.5,
                    }),
                    minSize = {
                        type = "range",
                        name = L["Min size"],
                        order = 2,
                        min = 0,
                        max = 100,
                        step = 1,
                        get = function()
                            return floor(module.settings.minSize * 100 + 0.5)
                        end,
                        set = function(_, value)
                            module.settings.minSize = value / 100
                            module:Apply()
                        end,
                    },
                    minEffectDuration = opt("minEffectDuration", {
                        type = "range",
                        name = L["Min effect duration"],
                        order = 3,
                        min = 0,
                        max = 60,
                        step = 1,
                    }),
                    tenthsDuration = opt("tenthsDuration", {
                        type = "range",
                        name = L["Tenths duration"],
                        order = 4,
                        min = 0,
                        max = 10,
                        step = 1,
                    }),
                    mmSSDuration = {
                        type = "range",
                        name = L["MM:SS duration"],
                        order = 5,
                        min = 0,
                        max = 15,
                        step = 0.5,
                        get = function()
                            return module.settings.mmSSDuration / 60
                        end,
                        set = function(_, value)
                            module.settings.mmSSDuration = value * 60
                            module:Apply()
                        end,
                    },
                },
            },

            colors = {
                type = "group",
                name = L["Colors"],
                inline = true,
                order = 5,
                args = colorArgs,
            },

            blacklist = {
                type = "group",
                name = L["Blacklist"],
                inline = true,
                order = 6,
                args = {
                    useBlacklist = opt("useBlacklist", {
                        type = "toggle",
                        name = L["Enable blacklist"],
                        order = 1,
                        width = "full",
                    }),
                    blacklist = opt("blacklist", {
                        type = "input",
                        name = L["Patterns"],
                        order = 2,
                        width = "full",
                        multiline = 10,
                    }),
                },
            },
        },
    }
end

-- OmniCC 10 initializes its AceDB during ADDON_LOADED. Re-apply once it is
-- ready so the QbUI preset also works when this module loads early.
local applyFrame = CreateFrame("Frame")
applyFrame:RegisterEvent("ADDON_LOADED")
applyFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
applyFrame:SetScript("OnEvent", function(_, event, addonName)
    if event == "PLAYER_ENTERING_WORLD" or addonName == "OmniCC" or addonName == ADDON_NAME then
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function() OmniCCModule:Apply() end)
        else
            OmniCCModule:Apply()
        end
    end
end)