local ADDON_NAME, ns = ...

-- Classic targeting-frame art: mirrored gold elite frame for the player,
-- silver rare-elite frame for target and focus.
local ELITE_GOLD = "Interface\\TargetingFrame\\UI-TargetingFrame-Elite"
local ELITE_SILVER = "Interface\\TargetingFrame\\UI-TargetingFrame-Rare-Elite"

-- ClassicUI uses this exact crop for the classic targeting-frame textures.
local LEFT = 0.09375
local RIGHT = 1
local TOP = 0
local BOTTOM = 0.78125

local FRAMES = {
	{ name = "PlayerFrame", texture = ELITE_GOLD, player = true },
	{ name = "TargetFrame", texture = ELITE_SILVER },
	{ name = "FocusFrame", texture = ELITE_SILVER },
}

local function GetOverlay(frame)
	local texture = frame.QbUIEliteBorder
	if not texture then
		texture = frame:CreateTexture(nil, "BORDER", nil, 7)
		texture:SetDrawLayer("BORDER", 7)
		frame.QbUIEliteBorder = texture
	end
	return texture
end

local function HideRegion(region)
	if region and region.SetAlpha and region.Hide then
		region:SetAlpha(0)
		region:Hide()
	end
end

local function ApplyFrame(entry)
	local frame = _G[entry.name]
	if not frame then
		return
	end

	-- Hide the Dragonflight-era portrait dragon; the classic frame texture
	-- replaces it completely.
	HideRegion(frame.bossTexture)
	if entry.player then
		HideRegion(_G.PlayerFrameBossPortraitFrameTexture)
	end

	local texture = GetOverlay(frame)
	texture:SetTexture(entry.texture)
	if entry.player then
		texture:SetTexCoord(RIGHT, LEFT, TOP, BOTTOM)
		texture:ClearAllPoints()
		texture:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	else
		texture:SetTexCoord(LEFT, RIGHT, TOP, BOTTOM)
		texture:ClearAllPoints()
		texture:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		texture:SetSize(232, 100)
	end
	texture:SetVertexColor(1, 1, 1, 1)
	texture:SetAlpha(1)
	texture:SetDrawLayer("BORDER", 7)
	texture:Show()
	if entry.player and frame.state == "vehicle" then
		texture:Hide()
	end
end

local function HideRestingStatus()
	HideRegion(_G.PlayerStatusTexture)
	HideRegion(_G.PlayerRestGlow)
	HideRegion(_G.PlayerAttackGlow)
	HideRegion(_G.PlayerRestIcon)
	HideRegion(_G.PlayerAttackIcon)
	HideRegion(_G.PlayerStatusGlow)
	if _G.PlayerFrame then
		HideRegion(_G.PlayerFrame.StatusTexture)
	end
end

local function ApplyAll()
	for _, entry in ipairs(FRAMES) do
		ApplyFrame(entry)
	end
	HideRestingStatus()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
eventFrame:RegisterEvent("PLAYER_FOCUS_CHANGED")
eventFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
eventFrame:RegisterEvent("UNIT_CLASSIFICATION_CHANGED")
eventFrame:SetScript("OnEvent", ApplyAll)

if type(hooksecurefunc) == "function" then
	hooksecurefunc("PlayerFrame_ToPlayerArt", ApplyAll)
	hooksecurefunc("PlayerFrame_ToVehicleArt", ApplyAll)
end

ApplyAll()
