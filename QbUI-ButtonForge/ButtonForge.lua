local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local MAX_RETRIES = 20
local retryCount = 0

local function EmptyButtons(count)
    local list = {}
    for index = 1, count do
        list[index] = {}
    end
    return list
end

-- Snapshot source: WTF\Account\QBIFRE\Reborn\Qb\SavedVariables\ButtonForge.lua
-- Two 2-column bars that extend the ClassicUI right action bars:
-- 6 empty slots above and 14 empty slots below, same 36px size and 6 unit gaps.
local PRESET = {
    AdvancedMode = true,
    RightClickSelfCast = false,
    Bars = {
        {
            ButtonsLocked = false,
            VDriver = "",
            Label = "",
            Order = 0,
            Rows = 3,
            Cols = 2,
            Left = 2188.677490234375,
            Top = 1041.68,
            Scale = 1,
            ButtonGap = 6,
            Alpha = 1,
            Enabled = true,
            GridAlwaysOn = true,
            GUI = true,
            TooltipsOn = true,
            MacroText = true,
            KeyBindText = true,
            BonusBar = false,
            HVehicle = true,
            HBonusBar = true,
            HSpec1 = false,
            HSpec2 = false,
            HPetBattle = true,
            Buttons = EmptyButtons(6),
        },
        {
            ButtonsLocked = false,
            VDriver = "",
            Label = "",
            Order = 1,
            Rows = 7,
            Cols = 2,
            Left = 2188.677490234375,
            Top = 411.68,
            Scale = 1,
            ButtonGap = 6,
            Alpha = 1,
            Enabled = true,
            GridAlwaysOn = true,
            GUI = true,
            TooltipsOn = true,
            MacroText = true,
            KeyBindText = true,
            BonusBar = false,
            HVehicle = true,
            HBonusBar = true,
            HSpec1 = false,
            HSpec2 = false,
            HPetBattle = true,
            Buttons = EmptyButtons(14),
        },
    },
}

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

local function GetUtil()
    return _G.BFUtil
end

local function BarsMatchPreset(util)
    if not util or not util.Loaded then
        return false
    end
    local active = util.ActiveBars
    if type(active) ~= "table" or #active ~= #PRESET.Bars then
        return false
    end
    for index, wanted in ipairs(PRESET.Bars) do
        local bar = active[index]
        local save = bar and bar.BarSave
        if not save then
            return false
        end
        if save.Rows ~= wanted.Rows or save.Cols ~= wanted.Cols then
            return false
        end
        if save.ButtonGap ~= wanted.ButtonGap then
            return false
        end
        if math.abs((tonumber(save.Scale) or 0) - wanted.Scale) > 0.001 then
            return false
        end
        if math.abs((tonumber(save.Left) or 0) - wanted.Left) > 0.01 then
            return false
        end
        if math.abs((tonumber(save.Top) or 0) - wanted.Top) > 0.01 then
            return false
        end
    end
    return true
end

local function WriteSave()
    if type(_G.ButtonForgeSave) ~= "table" then
        return false
    end
    local save = _G.ButtonForgeSave
    save["AdvancedMode"] = PRESET.AdvancedMode
    save["RightClickSelfCast"] = PRESET.RightClickSelfCast
    save["Bars"] = Copy(PRESET.Bars)
    return true
end

local function RefreshLiveBars(util)
    local save = _G.ButtonForgeSave
    if type(save) ~= "table" then
        return false
    end

    if util and util.Loaded and util.ActiveBars and util.DeallocateBar and util.NewBar then
        if BarsMatchPreset(util) then
            return true
        end
        for index = #util.ActiveBars, 1, -1 do
            util.DeallocateBar(util.ActiveBars[index])
        end
        save["Bars"] = Copy(PRESET.Bars)
        for index = 1, #save.Bars do
            util.NewBar(0, 0, save.Bars[index])
        end
        if util.RefreshCompanions then
            pcall(util.RefreshCompanions)
        end
        if util.RefreshMacros then
            pcall(util.RefreshMacros)
        end
        if util.RefreshEquipmentSets then
            pcall(util.RefreshEquipmentSets)
        end
        if util.RefreshSpells then
            pcall(util.RefreshSpells)
        end
        if util.RefreshGridStatus then
            pcall(util.RefreshGridStatus, true)
        end
        if util.RefreshBarStrata then
            pcall(util.RefreshBarStrata, true)
        end
        if util.RefreshBarGUIStatus then
            pcall(util.RefreshBarGUIStatus)
        end
        return true
    end

    -- ButtonForge has not built its bars yet; writing the saved table is
    -- enough, Util.Load() will create them from the preset.
    return WriteSave()
end

local function ApplyPreset()
    if InCombatLockdown() then
        return false, "combat"
    end
    if type(_G.ButtonForgeSave) ~= "table" then
        return false, "ButtonForge is not initialized"
    end
    local util = GetUtil()
    local ok = RefreshLiveBars(util)
    if ok and not (util and util.Loaded) then
        -- ensure root flags are set even before Util.Load() runs
        WriteSave()
    end
    return ok, ok and nil or "ButtonForge is not ready"
end

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "ButtonForge",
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
        name = self.name,
        args = {
            enabled = {
                type = "toggle",
                name = "Enable ButtonForge preset",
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
                name = "Apply ButtonForge preset",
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
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, addonName)
    if event == "ADDON_LOADED" and addonName ~= "ButtonForge" and addonName ~= ADDON_NAME then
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
