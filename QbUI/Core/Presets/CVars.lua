local ADDON_NAME, ns = ...

-- Verified against the Sirus Reborn 50400 runtime CVar list.
-- The old 3.3.5 CVar "cameraDistanceMax" does not exist on this client;
-- the existing camera distance CVar is "cameraDistanceMaxFactor".
local CVARS = {
    deselectOnClick = "1",
    showTargetOfTarget = "1",
    stopAutoAttackOnTargetChange = "1",
    autoSelfCast = "0",
    consolidateBuffs = "0",
    displaySpellActivationOverlays = "0",
    lossOfControl = "0",
    combatTextFloatMode = "2",
    playerStatusText = "1",
    petStatusText = "1",
    partyStatusText = "1",
    targetStatusText = "1",
    nameplateShowEnemies = "1",
    showAllEnemyDebuffs = "1",
    -- Sirus buff frame status auras (Interface -> Buffs checkboxes)
    showBuffFrameAuraCategory = "0",
    showBuffFrameAuraVIP = "0",
    showBuffFrameAuraFaction = "0",
    showBuffFrameAuraZodiac = "0",
    showBuffFrameAuraPremium = "0",
    -- Raid frame class colors and resource (power) indicator
    raidFramesDisplayClassColor = "1",
    raidFramesDisplayPowerBars = "1",
}

ns.RegisterPreset("Preset-CVars", function()
    for name, value in pairs(CVARS) do
        if GetCVar(name) ~= nil then
            SetCVar(name, value)
        end
    end
end)
