local ADDON_NAME, ns = ...

-- EditMode stores anchors in UIParent coordinates, so the scale must be
-- established before the layout is applied and must not change afterwards.
-- This client does not register "uiScale" in C_CVar, so only UIParent scale
-- can be used here.
local UI_SCALE = 0.595

ns.uiScale = UI_SCALE

local function ApplyUIScale()
    if not UIParent then
        return
    end

    -- Never change UIParent scale while EditMode is active: its anchors are
    -- stored in UIParent coordinates and would move under the layout.
    local manager = _G.EditModeManagerFrame
    if manager and manager.IsEditModeActive and manager:IsEditModeActive() then
        return
    end

    if math.abs(UIParent:GetScale() - UI_SCALE) > 0.0001 then
        UIParent:SetScale(UI_SCALE)
    end
end

ns.ApplyUIScale = ApplyUIScale

-- Apply while the addon is loading, before EditMode applies its layout.
ApplyUIScale()

ns.RegisterPreset("Preset-Scale", ApplyUIScale)
