local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

-- Port of !KActionBars for ClassicUI on the 50400 client.
-- ClassicUI owns the classic WotLK action bars; this module applies its
-- overrides after ClassicUI's ActionBars:Update(), so ClassicUI keeps working
-- and disabling this module restores its layout.

local TEXTURE = "Interface\\AddOns\\QbUI-KActionBars\\Texture"

local BAR_NAMES = {
	"MainMenuBar",
	"MultiBarBottomLeft",
	"MultiBarBottomRight",
	"MultiBarRight",
	"MultiBarLeft",
	"VehicleMenuBar",
}

local ACTION_BUTTON_PREFIXES = {
	"ActionButton",
	"MultiBarBottomLeftButton",
	"MultiBarBottomRightButton",
	"MultiBarRightButton",
	"MultiBarLeftButton",
}

-- ClassicUI's visible micro menu order (12 buttons).
local MICRO_BUTTONS = {
	"CharacterMicroButton",
	"SpellbookMicroButton",
	"TalentMicroButton",
	"AchievementMicroButton",
	"QuestLogMicroButton",
	"SocialsMicroButton",
	"GuildMicroButton",
	"LFDMicroButton",
	"CollectionsMicroButton",
	"EJMicroButton",
	"StoreMicroButton",
	"MainMenuMicroButton",
}

local DEFAULTS = {
	enabled = true,
	scale = 1,
	hideGryphons = false,
	hotkeyOpacity = 1,
	layout = "default", -- "default", "moved" or "bfa"
}

local Module = core:RegisterModule({
	id = ADDON_NAME,
	name = "KActionBars",
	defaults = DEFAULTS,
})

ns.module = Module

local actionBarArt, xpBarArt, repStatusBar, microMenuArt
local classicHooked = false
local classicModule
local classicHadUpdate = false
local baselineCaptured = false
local baselinePoints = {}
local BAR_FRAME_NAMES = {
	"MainMenuBar",
	"MultiBarBottomLeft",
	"MultiBarBottomRight",
	"MultiBarRight",
	"MultiBarLeft",
	"StanceBar",
	"PossessActionBar",
	"PetActionBarFrame",
	"MultiCastActionBarFrame",
}

local function CaptureBaseline()
	baselinePoints = {}
	for _, name in ipairs(BAR_FRAME_NAMES) do
		local frame = _G[name]
		if frame and frame.GetNumPoints then
			local points = {}
			for index = 1, frame:GetNumPoints() do
				local point, relativeTo, relativePoint, x, y = frame:GetPoint(index)
				if point then
					points[#points + 1] = { point, relativeTo, relativePoint, x, y }
				end
			end
			baselinePoints[frame] = points
		end
	end
	baselineCaptured = true
end

local function RestoreBaselinePoints()
	if not baselineCaptured then
		return
	end
	for frame, points in pairs(baselinePoints) do
		if frame and frame.ClearAllPoints and frame.SetPoint then
			BaseClearAllPoints(frame)
			for index = 1, #points do
				local point = points[index]
				if point[2] then
					BaseSetPoint(frame, point[1], point[2], point[3], point[4], point[5])
				else
					BaseSetPoint(frame, point[1], point[4], point[5])
				end
			end
		end
	end
end

local function Print(message)
	print("|cff33ff99KActionBars|r : " .. tostring(message))
end

local function InCombat()
	return InCombatLockdown and InCombatLockdown()
end

local function GetClassicModule()
	if not classicModule and _G.ClassicUI and ClassicUI.GetModule then
		classicModule = ClassicUI:GetModule("ActionBars", true)
	end
	return classicModule
end

-- EditMode overrides SetPoint/ClearAllPoints/SetScale/Show/Hide/SetShown on
-- Blizzard action bars. Calling those overrides from addon code can taint the
-- protected bar and later cause ADDON_ACTION_BLOCKED (e.g. PetActionBarFrame:
-- HideBase) when Blizzard updates the bar in combat. Always call the original
-- metatable methods for Blizzard action bars instead.
local function Base(frame, method, ...)
	if not frame then
		return
	end
	local mt = getmetatable(frame)
	local index = mt and mt.__index
	local fn = type(index) == "table" and index[method] or nil
	if type(fn) ~= "function" then
		fn = frame[method]
	end
	if type(fn) == "function" then
		return fn(frame, ...)
	end
end

local function BaseClearAllPoints(frame)
	Base(frame, "ClearAllPoints")
end

local function BaseSetPoint(frame, ...)
	Base(frame, "SetPoint", ...)
end

local function BaseSetScale(frame, scale)
	Base(frame, "SetScale", scale)
end

local function BaseSetSize(frame, width, height)
	Base(frame, "SetSize", width, height)
end

local function BaseShow(frame)
	Base(frame, "Show")
end

local function BaseHide(frame)
	Base(frame, "Hide")
end

local function BaseSetShown(frame, shown)
	Base(frame, "SetShown", shown)
end

local function ForEachActionButton(func)
	for _, prefix in ipairs(ACTION_BUTTON_PREFIXES) do
		for index = 1, 12 do
			local button = _G[prefix .. index]
			if button then
				func(button, prefix .. index)
			end
		end
	end
end

local function ApplyHotkeyButton(button, opacity)
	if not button then
		return
	end
	local name = button.GetName and button:GetName()
	if not name then
		return
	end
	local hotkey = button.HotKey or _G[name .. "HotKey"]
	if hotkey then
		hotkey:SetAlpha(opacity)
	end
	local macroName = button.Name or _G[name .. "Name"]
	if macroName then
		macroName:SetAlpha(math.min(1, opacity / 1.2))
	end
end

local function ApplyHotkeys(opacity)
	opacity = tonumber(opacity) or 1
	if opacity < 0 then
		opacity = 0
	elseif opacity > 1 then
		opacity = 1
	end
	ForEachActionButton(function(button)
		ApplyHotkeyButton(button, opacity)
	end)
end

local function ApplyBarScale(scale)
	scale = tonumber(scale) or 1
	if scale < 0.5 then
		scale = 0.5
	elseif scale > 2 then
		scale = 2
	end
	for _, name in ipairs(BAR_NAMES) do
		local bar = _G[name]
		if bar and bar.SetScale then
			BaseSetScale(bar, scale)
		end
	end
end

local function ApplyEndcaps(show, layout, art)
	local left = _G.MainMenuBarLeftEndCap
	local right = _G.MainMenuBarRightEndCap
	if not left and not right then
		return
	end

	if not show then
		if left then
			left:SetAlpha(0)
			left:Hide()
		end
		if right then
			right:SetAlpha(0)
			right:Hide()
		end
		return
	end

	if layout == "bfa" and art then
		local large = art.large
		local yoffset = (xpBarArt and xpBarArt:IsShown()) and 16 or 0
		if left then
			left:ClearAllPoints()
			left:SetPoint("LEFT", art, "LEFT", large and 12 or 138, -yoffset)
		end
		if right then
			right:ClearAllPoints()
			right:SetPoint("RIGHT", art, "RIGHT", large and -50 or -176, -yoffset)
		end
	else
		local artFrame = _G.MainMenuBarArtFrame
		if artFrame then
			if left then
				left:ClearAllPoints()
				left:SetPoint("BOTTOM", artFrame, "BOTTOM", -544, 0)
			end
			if right then
				right:ClearAllPoints()
				right:SetPoint("BOTTOM", artFrame, "BOTTOM", 544, 0)
			end
		end
	end

	if left then
		left:SetAlpha(1)
		left:Show()
	end
	if right then
		right:SetAlpha(1)
		right:Show()
	end
end

-- Moved layout: the two right-side bars become horizontal rows stacked above
-- MultiBarBottomLeft / MultiBarBottomRight, with stance/pet bars on top.

local function LayoutHorizontalBar(prefix, bar)
	for index = 1, 12 do
		local button = _G[prefix .. index]
		if button then
			button:SetSize(36, 36)
			button:ClearAllPoints()
			if index == 1 then
				button:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
			else
				button:SetPoint("BOTTOMLEFT", _G[prefix .. (index - 1)], "BOTTOMRIGHT", 6, 0)
			end
		end
	end
end

local function PlaceAbove(frame, anchor, x, y)
	if frame and anchor then
		BaseClearAllPoints(frame)
		BaseSetPoint(frame, "BOTTOMLEFT", anchor, "TOPLEFT", x, y)
	end
end

local function ApplyMovedLayout()
	local bottomLeft = _G.MultiBarBottomLeft
	local bottomRight = _G.MultiBarBottomRight
	local left = _G.MultiBarLeft
	local right = _G.MultiBarRight

	if left and bottomLeft then
		BaseClearAllPoints(left)
		BaseSetSize(left, 500, 38)
		BaseSetPoint(left, "BOTTOMLEFT", bottomLeft, "TOPLEFT", 0, 7)
		LayoutHorizontalBar("MultiBarLeftButton", left)
	end
	if right and bottomRight then
		BaseClearAllPoints(right)
		BaseSetSize(right, 500, 38)
		BaseSetPoint(right, "BOTTOMLEFT", bottomRight, "TOPLEFT", 0, 7)
		LayoutHorizontalBar("MultiBarRightButton", right)
	end

	PlaceAbove(_G.StanceBar, left, 0, 5)
	PlaceAbove(_G.MultiCastActionBarFrame, left, 0, 5)
	if _G.PossessActionBar and _G.PossessActionBar:IsShown() then
		PlaceAbove(_G.PossessActionBar, left, 0, 5)
	end
	PlaceAbove(_G.PetActionBarFrame, right, -32, 8)
end

-- BfA bottom bar layout with the original Texture.blp art.

local function CreateTextureArt()
	local main = _G.MainMenuBar
	if not main then
		return nil
	end
	if not actionBarArt then
		actionBarArt = CreateFrame("Frame", "QbUIKActionBarArt", main)
		actionBarArt:SetSize(1024, 128)
		actionBarArt:SetFrameStrata(main:GetFrameStrata() or "MEDIUM")
		actionBarArt:SetFrameLevel(math.max(0, main:GetFrameLevel() - 1))
		actionBarArt.texture = actionBarArt:CreateTexture(nil, "BACKGROUND")
		actionBarArt.texture:SetTexture(TEXTURE)
	end
	return actionBarArt
end

local function CreateXPBarArt()
	if not xpBarArt then
		xpBarArt = CreateFrame("Frame", "QbUIKXPBarArt", _G.UIParent)
		xpBarArt:SetFrameStrata("LOW")
		xpBarArt.texture = xpBarArt:CreateTexture(nil, "BACKGROUND")
		xpBarArt.texture:SetTexture(TEXTURE)
		xpBarArt:Hide()
	end
	return xpBarArt
end

local function CreateRepBar()
	if not repStatusBar then
		repStatusBar = CreateFrame("StatusBar", "QbUIKReputationWatchBar", _G.UIParent)
		repStatusBar:SetSize(1024, 13)
		repStatusBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		local statusTexture = repStatusBar:GetStatusBarTexture()
		if statusTexture then
			statusTexture:SetHorizTile(false)
			statusTexture:SetVertTile(false)
		end
		repStatusBar:SetFrameStrata("BACKGROUND")

		local background = repStatusBar:CreateTexture(nil, "BACKGROUND")
		background:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
		background:SetAllPoints(true)
		background:SetVertexColor(0, 0, 0, 0.5)
		repStatusBar.background = background

		local overlay = CreateFrame("Frame", nil, repStatusBar)
		overlay:SetAllPoints(true)
		local text = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		text:SetPoint("TOPLEFT", overlay, 0, 0)
		text:SetPoint("BOTTOMRIGHT", overlay, 0, 0)
		text:SetJustifyH("CENTER")
		overlay.text = text
		overlay:SetFrameStrata("LOW")
		repStatusBar.overlay = overlay
		repStatusBar:Hide()
	end
	return repStatusBar
end

local function CreateMicroMenuArt()
	local first = _G.CharacterMicroButton
	if not microMenuArt and first then
		microMenuArt = CreateFrame("Frame", "QbUIKMicroMenuArt", first)
		microMenuArt:SetFrameStrata("BACKGROUND")
		microMenuArt:SetSize(350, 80)
		microMenuArt:SetPoint("BOTTOM", 157, 4)
		microMenuArt.texture = microMenuArt:CreateTexture(nil, "BACKGROUND")
		microMenuArt.texture:SetTexture(TEXTURE)
		local left, right, top, bottom = 727, 1024, 169, 256
		microMenuArt.texture:SetSize(right - left + 58, bottom - top)
		microMenuArt.texture:SetTexCoord(left / 1024, right / 1024, top / 256, bottom / 256)
		microMenuArt.texture:SetPoint("BOTTOMRIGHT", 4, -7)
		microMenuArt:Hide()
	end
	return microMenuArt
end

local function ShownWatchBars()
	local xp, rep
	local manager = _G.StatusTrackingBarManager
	if manager and manager.barContainers then
		for index = 1, #manager.barContainers do
			local container = manager.barContainers[index]
			local shownBar = container.shownBar
			if shownBar == _G.MainMenuExpBar then
				xp = true
			elseif shownBar == _G.ReputationWatchBar then
				rep = true
			end
		end
	end
	return xp, rep
end

local function HideClassicWatchArt()
	for index = 0, 3 do
		local xpTexture = _G["MainMenuXPBarTexture" .. index]
		if xpTexture then
			xpTexture:Hide()
		end
		local repTexture = _G["ReputationWatchBarTexture" .. index]
		if repTexture then
			repTexture:Hide()
		end
		local repXpTexture = _G["ReputationXPBarTexture" .. index]
		if repXpTexture then
			repXpTexture:Hide()
		end
	end
end

local function ShowClassicWatchArt()
	for index = 0, 3 do
		local xpTexture = _G["MainMenuXPBarTexture" .. index]
		if xpTexture then
			xpTexture:Show()
		end
	end
end

local function ApplyXPArt(large, double, scale)
	local art = CreateXPBarArt()
	local left = 1
	local right, top, bottom
	if large and double then
		right, top, bottom = 807, 84, 100
	elseif large then
		right, top, bottom = 807, 101, 117
	elseif double then
		right, top, bottom = 553, 172, 188
	else
		right, top, bottom = 553, 189, 205
	end
	art.texture:SetTexture(TEXTURE)
	art.texture:SetTexCoord(left / 1024, right / 1024, top / 256, bottom / 256)
	art:SetSize(right - left, bottom - top)
	art.texture:SetAllPoints(art)
	art:SetScale(scale or 1)
	art:ClearAllPoints()
	art:SetPoint("BOTTOM", _G.UIParent, "BOTTOM", 0, 0)
	art:Show()
	return art
end

local function ApplyActionBarArt(large)
	local art = CreateTextureArt()
	if not art then
		return nil
	end
	local left = 1
	local right, top, bottom = 553, 206, 255
	if large then
		right, top, bottom = 807, 118, 167
	end
	art.texture:SetTexture(TEXTURE)
	art.texture:SetSize(right - left, bottom - top)
	art.texture:SetTexCoord(left / 1024, right / 1024, top / 256, bottom / 256)
	art.texture:ClearAllPoints()
	art.texture:SetPoint("BOTTOM")
	art:ClearAllPoints()
	art:SetPoint("BOTTOM", _G.MainMenuBar, "BOTTOM", large and -111 or -237, 0)
	art.large = large
	art:Show()
	return art
end

local function UpdateBfAWatchBars(large, scale, art)
	local xpBar = _G.MainMenuExpBar
	local repWatch = _G.ReputationWatchBar
	local repBar = CreateRepBar()
	local xp, rep = ShownWatchBars()

	if xpBar then
		BaseSetShown(xpBar, xp and true or false)
		xpBar.pauseUpdates = not xp
		if xpBar.ExhaustionTick then
			BaseSetShown(xpBar.ExhaustionTick, xp and true or false)
		end
	end
	if repWatch then
		BaseHide(repWatch)
	end
	HideClassicWatchArt()
	if _G.MainMenuBarMaxLevelBar then
		BaseHide(_G.MainMenuBarMaxLevelBar)
	end

	local name, reaction, minval, maxval, value = GetWatchedFactionInfo()
	local showRep = rep and name ~= nil
	if showRep then
		local color = (_G.FACTION_BAR_COLORS and _G.FACTION_BAR_COLORS[reaction]) or { r = 1, g = 1, b = 1 }
		repBar:SetStatusBarColor(color.r, color.g, color.b)
		local maxValue = maxval - minval
		local currentValue = value - minval
		repBar:SetMinMaxValues(0, maxValue)
		repBar:SetValue(currentValue)
		repBar.overlay.text:SetText(name .. " " .. currentValue .. " / " .. maxValue)
		repBar.overlay:SetShown(GetCVar("xpBarText") ~= "0")
		repBar:SetScale(scale or 1)
		repBar:Show()
	else
		repBar:Hide()
	end

	local count = (xp and 1 or 0) + (showRep and 1 or 0)
	if count == 0 then
		if xpBarArt then
			xpBarArt:Hide()
		end
		return
	end

	local xpArt = ApplyXPArt(large, count == 2, scale)
	local artLevel = (art and art.GetFrameLevel and art:GetFrameLevel()) or 1

	if xpBar then
		Base(xpBar, "SetFrameStrata", "BACKGROUND")
		Base(xpBar, "SetFrameLevel", math.max(0, artLevel - 1))
		if xpBar.OverlayFrame then
			Base(xpBar.OverlayFrame, "SetFrameStrata", "HIGH")
			Base(xpBar.OverlayFrame, "SetFrameLevel", artLevel + 1)
		end
		if xpBar.ExhaustionTick then
			Base(xpBar.ExhaustionTick, "SetFrameStrata", "HIGH")
		end
	end
	repBar:SetFrameStrata("BACKGROUND")
	repBar:SetFrameLevel(math.max(0, artLevel - 1))
	repBar.overlay:SetFrameStrata("HIGH")
	repBar.overlay:SetFrameLevel(artLevel + 1)

	if count == 1 then
		local bar = xp and xpBar or repBar
		if bar then
			if bar == xpBar then
				BaseClearAllPoints(bar)
				BaseSetSize(bar, large and 794 or 541, 16)
				BaseSetPoint(bar, "LEFT", xpArt, "LEFT", 6, 0)
			else
				bar:ClearAllPoints()
				bar:SetSize(large and 794 or 541, 16)
				bar:SetPoint("LEFT", xpArt, "LEFT", 6, 0)
			end
		end
	else
		if xpBar then
			BaseClearAllPoints(xpBar)
			BaseSetSize(xpBar, large and 385 or 262, 16)
			BaseSetPoint(xpBar, "LEFT", xpArt, "LEFT", 6, 0)
		end
		repBar:ClearAllPoints()
		repBar:SetSize(large and 385 or 253, 16)
		repBar:SetPoint("RIGHT", xpArt, "RIGHT", large and -3 or -6, 0)
	end
end

local function ApplyBfAMicroMenu()
	local art = CreateMicroMenuArt()
	local inVehicle = _G.UnitInVehicle and _G.UnitInVehicle("player")
	if inVehicle then
		if art then
			art:Hide()
		end
		return
	end
	if art then
		art:Show()
	end

	local previous
	for _, name in ipairs(MICRO_BUTTONS) do
		local button = _G[name]
		if button then
			BaseClearAllPoints(button)
			if not previous then
				-- 12 ClassicUI micro buttons fit from the right edge with -318.
				BaseSetPoint(button, "BOTTOMRIGHT", _G.UIParent, "BOTTOMRIGHT", -318, 3)
			else
				BaseSetPoint(button, "BOTTOMRIGHT", previous, "BOTTOMRIGHT", 28.3, 0)
			end
			previous = button
		end
	end
end

local ApplyBfABags

local function HideBagNormal(button)
	local normal = button.GetNormalTexture and button:GetNormalTexture()
	if normal then
		normal:SetAlpha(0)
	end
end

local function RestoreBagNormal(button)
	local normal = button.GetNormalTexture and button:GetNormalTexture()
	if normal then
		normal:SetAlpha(1)
		normal:ClearAllPoints()
		normal:SetPoint("CENTER", button, "CENTER", 0, -1)
		normal:SetSize(50, 50)
	end
end

local function HookBagButton(button)
	if button and not button.__qbuiKabBagHooked then
		button.__qbuiKabBagHooked = true
		if type(hooksecurefunc) == "function" and type(button.UpdateTextures) == "function" then
			hooksecurefunc(button, "UpdateTextures", function()
				if InCombat() then
					return
				end
				if Module.settings and Module.settings.enabled ~= false and Module.settings.layout == "bfa" then
					ApplyBfABags()
				end
			end)
		end
	end
end

function ApplyBfABags()
	if InCombat() then
		return
	end
	local backpack = _G.MainMenuBarBackpackButton
	if not backpack then
		return
	end

	-- These coordinates line up with the bag slots drawn in Texture.blp
	-- (MicroMenuArt: texture 727..1024 x 169..256, right-bottom anchored).
	local BAG_X = { -190, -151, -113, -75 }
	local BAG_Y = 61
	local BACKPACK_X = -23
	local BACKPACK_Y = 66

	HookBagButton(backpack)
	BaseSetScale(backpack, 1)
	BaseSetSize(backpack, 44, 38)
	BaseClearAllPoints(backpack)
	BaseSetPoint(backpack, "CENTER", _G.UIParent, "BOTTOMRIGHT", BACKPACK_X, BACKPACK_Y)
	HideBagNormal(backpack)

	for index = 0, 3 do
		local bag = _G["CharacterBag" .. index .. "Slot"]
		if bag then
			HookBagButton(bag)
			BaseSetScale(bag, 1)
			BaseSetSize(bag, 28, 28)
			BaseClearAllPoints(bag)
			BaseSetPoint(bag, "CENTER", _G.UIParent, "BOTTOMRIGHT", BAG_X[index + 1], BAG_Y)
			HideBagNormal(bag)
		end
	end
end

local function ApplyBfABottomBars(yoffset)
	-- Reference BfA layout: the main bar is centered; MultiBarBottomLeft
	-- is the 12-button row directly above it. MultiBarBottomRight, when
	-- enabled, is stacked above MultiBarBottomLeft.
	local baseY = (yoffset or 0) + 47
	local bottomLeft = _G.MultiBarBottomLeft
	if bottomLeft then
		BaseClearAllPoints(bottomLeft)
		BaseSetSize(bottomLeft, 500, 38)
		BaseSetPoint(bottomLeft, "BOTTOMLEFT", _G.UIParent, "BOTTOM", -250, baseY)
	end

	local bottomRight = _G.MultiBarBottomRight
	if bottomRight and bottomRight:IsShown() then
		BaseClearAllPoints(bottomRight)
		BaseSetSize(bottomRight, 500, 38)
		BaseSetPoint(bottomRight, "BOTTOMLEFT", _G.UIParent, "BOTTOM", -250, baseY + 42)
	end

	local right = _G.MultiBarRight
	local left = _G.MultiBarLeft
	if right then
		BaseClearAllPoints(right)
		BaseSetSize(right, 38, 500)
		BaseSetPoint(right, "TOPRIGHT", _G.UIParent, "RIGHT", -6, 250)
	end
	if left then
		BaseClearAllPoints(left)
		BaseSetSize(left, 38, 500)
		if right then
			BaseSetPoint(left, "TOPRIGHT", right, "TOPLEFT", -6, 0)
		else
			BaseSetPoint(left, "TOPRIGHT", _G.UIParent, "RIGHT", -49, 250)
		end
	end
end

local function ApplyBfALayout(scale, hideGryphons)
	for index = 0, 3 do
		local texture = _G["MainMenuBarTexture" .. index]
		if texture then
			texture:Hide()
		end
	end
	HideClassicWatchArt()

	local large = false
	local art = ApplyActionBarArt(large)
	if not art then
		return
	end

	UpdateBfAWatchBars(large, scale, art)

	local page = _G.MainMenuBar and _G.MainMenuBar.ActionBarPageNumber
	if page then
		BaseHide(page)
	end
	if _G.ActionBarUpButton then
		BaseHide(_G.ActionBarUpButton)
	end
	if _G.ActionBarDownButton then
		BaseHide(_G.ActionBarDownButton)
	end
	if _G.MainMenuBarPageNumber then
		BaseHide(_G.MainMenuBarPageNumber)
	end

	local yoffset = (xpBarArt and xpBarArt:IsShown()) and 16 or 0
	local main = _G.MainMenuBar
	if main then
		BaseClearAllPoints(main)
		BaseSetPoint(main, "BOTTOM", _G.UIParent, "BOTTOM", large and 110 or 254, yoffset)
	end

	ApplyBfABottomBars(yoffset)
	ApplyEndcaps(not hideGryphons, "bfa", art)
	ApplyBfAMicroMenu()
	ApplyBfABags()
end

local function ShowClassicMainArt()
	for index = 0, 3 do
		local texture = _G["MainMenuBarTexture" .. index]
		if texture then
			texture:Show()
		end
	end
	ShowClassicWatchArt()

	local page = _G.MainMenuBar and _G.MainMenuBar.ActionBarPageNumber
	if page then
		BaseShow(page)
	end
	if _G.ActionBarUpButton then
		BaseShow(_G.ActionBarUpButton)
	end
	if _G.ActionBarDownButton then
		BaseShow(_G.ActionBarDownButton)
	end
	if _G.MainMenuBarPageNumber then
		BaseShow(_G.MainMenuBarPageNumber)
	end

	if _G.MainMenuExpBar then
		_G.MainMenuExpBar.pauseUpdates = nil
	end
end

local function ResetBagScales()
	local backpack = _G.MainMenuBarBackpackButton
	if backpack then
		BaseSetScale(backpack, 1)
		RestoreBagNormal(backpack)
	end
	for index = 0, 3 do
		local bag = _G["CharacterBag" .. index .. "Slot"]
		if bag then
			BaseSetScale(bag, 1)
			RestoreBagNormal(bag)
		end
	end
end

local function CleanupBfAVisuals()
	if actionBarArt then
		actionBarArt:Hide()
	end
	if xpBarArt then
		xpBarArt:Hide()
	end
	if repStatusBar then
		repStatusBar:Hide()
	end
	if microMenuArt then
		microMenuArt:Hide()
	end
	RestoreBaselinePoints()
	ResetBagScales()
	ShowClassicMainArt()
end

local function ApplyVisuals()
	local settings = Module.settings
	if not settings or settings.enabled == false then
		return
	end

	local layout = settings.layout or "default"
	if layout ~= "moved" and layout ~= "bfa" then
		layout = "default"
	end
	local scale = tonumber(settings.scale) or 1
	if scale < 0.5 then
		scale = 0.5
	elseif scale > 2 then
		scale = 2
	end
	local hideGryphons = settings.hideGryphons and true or false

	ApplyHotkeys(settings.hotkeyOpacity)

	if layout == "bfa" then
		ApplyBfALayout(scale, hideGryphons)
	else
		if actionBarArt then actionBarArt:Hide() end
		if xpBarArt then xpBarArt:Hide() end
		if repStatusBar then repStatusBar:Hide() end
		if microMenuArt then microMenuArt:Hide() end
		if layout == "moved" then
			ApplyMovedLayout()
		end
		ApplyEndcaps(not hideGryphons, layout, nil)
	end

	ApplyBarScale(scale)
end

function Module:ReapplyFromClassic()
	if self.applying then
		return
	end
	if not self.settings or self.settings.enabled == false then
		return
	end
	if InCombat() then
		self.pending = true
		return
	end

	local layout = self.settings.layout or "default"
	if layout ~= "moved" and layout ~= "bfa" then
		layout = "default"
	end
	self.lastLayout = layout

	self.applying = true
	local ok, err = pcall(ApplyVisuals)
	self.applying = false
	if not ok then
		core:PrintError(ADDON_NAME .. ": " .. tostring(err))
	end
end

local function HookClassicUI()
	if classicHooked then
		return
	end
	local classic = GetClassicModule()
	if not classic then
		return
	end
	classicHooked = true

	local function afterUpdate()
		if not classicHadUpdate then
			if not baselineCaptured then
				CaptureBaseline()
			end
			classicHadUpdate = true
		end
		if Module.settings then
			Module:ReapplyFromClassic()
		end
	end

	local function afterPart()
		if not classicHadUpdate then
			return
		end
		if Module.settings then
			Module:ReapplyFromClassic()
		end
	end

	hooksecurefunc(classic, "Update", afterUpdate)
	for _, method in ipairs({ "UpdateArt", "UpdateBars", "LayoutMicroButtons", "LayoutBags", "LayoutWatchBars" }) do
		if type(classic[method]) == "function" then
			hooksecurefunc(classic, method, afterPart)
		end
	end
end

function Module:Apply()
	if not self.settings or self.settings.enabled == false then
		return
	end
	if InCombat() then
		self.pending = true
		return
	end
	if not classicHadUpdate then
		if GetClassicModule() then
			self.waitingForClassic = true
			return
		end
		if not baselineCaptured then
			CaptureBaseline()
		end
		classicHadUpdate = true
	end

	local layout = self.settings.layout or "default"
	if layout ~= "moved" and layout ~= "bfa" then
		layout = "default"
	end

	if self.lastLayout and self.lastLayout ~= layout then
		self.needClassicRefresh = true
	end
	self.lastLayout = layout

	if self.needClassicRefresh then
		self.needClassicRefresh = false
		CleanupBfAVisuals()
		self.applying = true
		local classic = GetClassicModule()
		if classic and classic.Update then
			pcall(classic.Update, classic)
		end
		self.applying = false
	end

	self.applying = true
	local ok, err = pcall(ApplyVisuals)
	self.applying = false
	if not ok then
		error(err)
	end
end

function Module:Disable()
	if InCombat() then
		self.pendingDisable = true
		self.pending = true
		return
	end
	self.pendingDisable = false
	self.pending = false
	self.applying = true
	CleanupBfAVisuals()
	ApplyBarScale(1)
	ApplyHotkeys(1)
	ApplyEndcaps(true, "default", nil)
	self.applying = false
	local classic = GetClassicModule()
	if classic and classic.Update then
		pcall(classic.Update, classic)
	end
	self.lastLayout = nil
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
eventFrame:RegisterEvent("CVAR_UPDATE")
eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
	if event == "PLAYER_REGEN_ENABLED" then
		if Module.pendingDisable then
			Module.pendingDisable = false
			Module:Disable()
		elseif Module.pending then
			Module.pending = false
			Module:Apply()
		end
		return
	end
	if not Module.settings or Module.settings.enabled == false or InCombat() then
		return
	end
	if event == "CVAR_UPDATE" then
		if Module.settings.layout == "bfa" and arg1 == "XP_BAR_TEXT" then
			Module:ReapplyFromClassic()
		end
		return
	end
	Module:ReapplyFromClassic()
end)

if type(hooksecurefunc) == "function" and type(_G.ActionButton_UpdateHotkeys) == "function" then
	hooksecurefunc("ActionButton_UpdateHotkeys", function(button)
		if Module.settings and Module.settings.enabled ~= false and not Module.applying then
			ApplyHotkeyButton(button, tonumber(Module.settings.hotkeyOpacity) or 1)
		end
	end)
end

local function ResetModuleSettings()
	if not Module.settings then
		return
	end
	for key in pairs(Module.settings) do
		Module.settings[key] = nil
	end
	core.CopyDefaults(Module.settings, DEFAULTS)
end

local OpenOptions
local settingsPanel, settingsCategory, settingsStandaloneFrame
local RefreshSettingsPanel

local function PrintHelp()
	Print("commands: /kab (options) | /kab help | /kab move | on | off | bfa | scale <0.5-2> | art | hotkeys <0-1> | reset | info")
end

local function SlashHandler(message)
	if not Module.settings then
		Print("module is not active yet")
		return
	end
	local command, rest = string.match(message or "", "^(%S*)%s*(.-)$")
	command = string.lower(command or "")
	rest = rest or ""

	if command == "scale" then
		local value = tonumber(rest)
		if value and value >= 0.5 then
			if value > 2 then value = 2 end
			Module.settings.scale = value
			core:ApplyModule(Module)
			Print("action bars scale set to: " .. tostring(value))
		else
			Print("usage: /kab scale <0.5-2>")
		end
	elseif command == "perfect" or command == "pixel" then
		Print("pixel perfect mode is not ported: QbUI keeps UIParent scale fixed at 0.595")
	elseif command == "range" or command == "hover" or command == "mouseover" then
		Print(command .. " was only a stored toggle in the original !KActionBars and had no implementation")
	elseif command == "art" then
		Module.settings.hideGryphons = not Module.settings.hideGryphons
		core:ApplyModule(Module)
		Print("gryphons: " .. (Module.settings.hideGryphons and "|cffff0000OFF|r" or "|cff00ff00ON|r"))
	elseif command == "hotkeys" or command == "opacity" then
		local value = tonumber(rest)
		if value then
			if value < 0 then value = 0 elseif value > 1 then value = 1 end
			Module.settings.hotkeyOpacity = value
			core:ApplyModule(Module)
		end
		Print("hotkeys opacity: " .. tostring(Module.settings.hotkeyOpacity))
	elseif command == "on" then
		Module.settings.layout = "moved"
		core:ApplyModule(Module)
		Print("moved layout: |cff00ff00ON|r")
	elseif command == "off" then
		Module.settings.layout = "default"
		core:ApplyModule(Module)
		Print("default layout")
	elseif command == "move" then
		if Module.settings.layout == "moved" then
			Module.settings.layout = "default"
		else
			Module.settings.layout = "moved"
		end
		core:ApplyModule(Module)
		Print("layout: " .. tostring(Module.settings.layout))
	elseif command == "bfa" then
		if Module.settings.layout == "bfa" then
			Module.settings.layout = "default"
		else
			Module.settings.layout = "bfa"
		end
		core:ApplyModule(Module)
		Print("layout: " .. tostring(Module.settings.layout))
	elseif command == "reset" or command == "defaults" then
		ResetModuleSettings()
		core:ApplyModule(Module)
		Print("settings reset to default")
	elseif command == "info" or command == "about" then
		Print("ClassicUI-compatible port of !KActionBars (original by Kader). Open Interface -> AddOns -> QbUI: KActionBars.")
	elseif command == "" then
		if OpenOptions then
			OpenOptions()
		else
			PrintHelp()
		end
	elseif command == "help" then
		PrintHelp()
	else
		PrintHelp()
	end

	if settingsPanel and settingsPanel.Refresh then
		settingsPanel:Refresh()
	end
end

_G.SLASH_KACTIONBARS1 = "/kab"
_G.SLASH_KACTIONBARS2 = "/kad"
SlashCmdList["KACTIONBARS"] = SlashHandler

function Module:GetOptions()
	return {
		type = "group",
		name = self.name,
		desc = "ClassicUI-compatible port of !KActionBars: scale, gryphons, hotkey opacity, moved right bars and BfA bottom bar.",
		args = {
			enabled = core:Option(self, "enabled", {
				type = "toggle",
				name = "Enable module",
				order = 1,
				width = "full",
			}),
			layout = core:Option(self, "layout", {
				type = "select",
				name = "Layout",
				desc = "Default keeps ClassicUI positions; Moved puts the right bars above the bottom bars; "
					.. "BfA uses the BfA bottom bar art and MicroMenu/Bag layout.",
				order = 2,
				width = "full",
				values = {
					default = "Default (ClassicUI)",
					moved = "Moved (right bars above bottom bars)",
					bfa = "BfA bottom bar",
				},
			}),
			scale = core:Option(self, "scale", {
				type = "range",
				name = "Action bar scale",
				order = 3,
				min = 0.5,
				max = 2,
				step = 0.01,
				bigStep = 0.05,
				width = "full",
			}),
			hideGryphons = core:Option(self, "hideGryphons", {
				type = "toggle",
				name = "Hide gryphons",
				desc = "Hides the classic end caps next to the main action bar.",
				order = 4,
				width = "full",
			}),
			hotkeyOpacity = core:Option(self, "hotkeyOpacity", {
				type = "range",
				name = "Hotkey / macro opacity",
				order = 5,
				min = 0,
				max = 1,
				step = 0.05,
				width = "full",
			}),
		},
	}
end

-- Blizzard Settings panel ---------------------------------------------------

local PANEL_WIDTH = 560
local PANEL_HEIGHT = 460

local function AddPanelBackground(frame)
	local background = frame:CreateTexture(nil, "BACKGROUND")
	background:SetTexture("Interface\\Buttons\\WHITE8X8")
	background:SetVertexColor(0, 0, 0, 0.22)
	background:SetAllPoints(frame)
	return background
end

local function CreatePanelCheck(parent, name, text, onClick)
	local check = CreateFrame("CheckButton", name, parent, "InterfaceOptionsCheckButtonTemplate")
	local label = check.Text or _G[name .. "Text"]
	if label then
		label:SetText(text)
		label:SetFontObject("GameFontHighlightSmall")
		label:SetWordWrap(false)
	end
	check:SetScript("OnClick", function(self)
		onClick(self:GetChecked() and true or false)
	end)
	return check
end

local function CreatePanelSlider(parent, name, minValue, maxValue, step, onChanged, formatValue)
	local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
	slider:SetHeight(16)
	slider:SetMinMaxValues(minValue, maxValue)
	slider:SetValueStep(step)
	if slider.SetObeyStepOnDrag then
		slider:SetObeyStepOnDrag(true)
	end

	local textRegion = slider.Text or _G[name .. "Text"]
	local low = slider.Low or _G[name .. "Low"]
	local high = slider.High or _G[name .. "High"]
	if textRegion then textRegion:SetText("") end
	if low then low:Hide() end
	if high then high:Hide() end

	local valueText = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	slider.valueText = valueText
	slider.format = formatValue or function(value) return string.format("%.2f", value) end
	slider.onValueChanged = onChanged
	slider:SetScript("OnValueChanged", function(self, value)
		if self.updating then
			return
		end
		if self.valueText then
			self.valueText:SetText(self.format(value))
		end
		if self.onValueChanged then
			self.onValueChanged(value)
		end
	end)
	return slider
end

local function SetPanelSlider(slider, value, display)
	slider.updating = true
	slider:SetValue(value or 0)
	slider.updating = nil
	if slider.valueText then
		slider.valueText:SetText(display or slider.format(value or 0))
	end
end

local function SetSettingsValue(key, value)
	if not Module.settings then
		return
	end
	Module.settings[key] = value
	core:ApplyModule(Module)
end

local function LayoutSettingsPanel(panel)
	local width = panel:GetWidth()
	if not width or width < 300 then
		width = PANEL_WIDTH
	end
	local card = panel.card
	local cardWidth = card:GetWidth()
	if not cardWidth or cardWidth < 300 then
		cardWidth = width
	end
	local innerWidth = math.max(220, cardWidth - 28)

	panel.note:ClearAllPoints()
	panel.note:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -12)
	panel.note:SetWidth(innerWidth)

	panel.cbEnabled:ClearAllPoints()
	panel.cbEnabled:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -56)

	panel.layoutLabel:ClearAllPoints()
	panel.layoutLabel:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -90)

	panel.cbLayoutDefault:ClearAllPoints()
	panel.cbLayoutDefault:SetPoint("TOPLEFT", card, "TOPLEFT", 28, -108)
	panel.cbLayoutMoved:ClearAllPoints()
	panel.cbLayoutMoved:SetPoint("TOPLEFT", card, "TOPLEFT", 28, -134)
	panel.cbLayoutBfa:ClearAllPoints()
	panel.cbLayoutBfa:SetPoint("TOPLEFT", card, "TOPLEFT", 28, -160)

	panel.cbHideGryphons:ClearAllPoints()
	panel.cbHideGryphons:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -194)

	local sliderWidth = math.max(140, cardWidth - 110)

	panel.labelScale:ClearAllPoints()
	panel.labelScale:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -228)
	panel.sliderScale:ClearAllPoints()
	panel.sliderScale:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -248)
	panel.sliderScale:SetWidth(sliderWidth)
	panel.sliderScale.valueText:ClearAllPoints()
	panel.sliderScale.valueText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -228)
	panel.sliderScale.valueText:SetJustifyH("RIGHT")

	panel.labelHotkeys:ClearAllPoints()
	panel.labelHotkeys:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -282)
	panel.sliderHotkeys:ClearAllPoints()
	panel.sliderHotkeys:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -302)
	panel.sliderHotkeys:SetWidth(sliderWidth)
	panel.sliderHotkeys.valueText:ClearAllPoints()
	panel.sliderHotkeys.valueText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -282)
	panel.sliderHotkeys.valueText:SetJustifyH("RIGHT")

	panel.btnReset:ClearAllPoints()
	panel.btnReset:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -340)

	panel.statusText:ClearAllPoints()
	panel.statusText:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -380)
	panel.statusText:SetWidth(innerWidth)
end

local function EnsureSettingsPanel()
	if settingsPanel then
		return settingsPanel
	end

	local panel = CreateFrame("Frame", "QbUIKActionBarsSettingsPanel", _G.UIParent)
	panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
	panel.name = "QbUI: KActionBars"
	panel:Hide()

	local card = CreateFrame("Frame", nil, panel)
	card:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
	card:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
	card:SetHeight(438)
	AddPanelBackground(card)
	panel.card = card

	local note = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	note:SetJustifyH("LEFT")
	note:SetWordWrap(true)
	note:SetText("ClassicUI-compatible port of !KActionBars. Changes apply immediately and are saved in QbUIDB. "
		.. "Use the BfA bottom bar layout to recreate the classic BfA action bar.")
	panel.note = note

	panel.cbEnabled = CreatePanelCheck(card, "QbUIKActionBarsEnabled", "Enable module", function(value)
		SetSettingsValue("enabled", value)
		RefreshSettingsPanel()
	end)

	local layoutLabel = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	layoutLabel:SetText("Action bar layout")
	panel.layoutLabel = layoutLabel

	local function layoutClick(layout)
		return function()
			SetSettingsValue("layout", layout)
			RefreshSettingsPanel()
		end
	end
	panel.cbLayoutDefault = CreatePanelCheck(card, "QbUIKActionBarsLayoutDefault", "Default (ClassicUI)", layoutClick("default"))
	panel.cbLayoutMoved = CreatePanelCheck(card, "QbUIKActionBarsLayoutMoved", "Moved (right bars above bottom bars)", layoutClick("moved"))
	panel.cbLayoutBfa = CreatePanelCheck(card, "QbUIKActionBarsLayoutBfa", "BfA bottom bar", layoutClick("bfa"))

	panel.cbHideGryphons = CreatePanelCheck(card, "QbUIKActionBarsHideGryphons", "Hide gryphons", function(value)
		SetSettingsValue("hideGryphons", value)
		RefreshSettingsPanel()
	end)

	local labelScale = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	labelScale:SetText("Action bar scale")
	panel.labelScale = labelScale
	panel.sliderScale = CreatePanelSlider(card, "QbUIKActionBarsScale", 0.5, 2, 0.01, function(value)
		SetSettingsValue("scale", value)
	end, function(value) return string.format("%.2f", value) end)

	local labelHotkeys = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	labelHotkeys:SetText("Hotkey and macro opacity")
	panel.labelHotkeys = labelHotkeys
	panel.sliderHotkeys = CreatePanelSlider(card, "QbUIKActionBarsHotkeys", 0, 1, 0.05, function(value)
		SetSettingsValue("hotkeyOpacity", value)
	end, function(value) return string.format("%.2f", value) end)

	panel.btnReset = CreateFrame("Button", "QbUIKActionBarsReset", card, "UIPanelButtonTemplate")
	panel.btnReset:SetSize(160, 24)
	panel.btnReset:SetText("Reset to defaults")
	panel.btnReset:SetScript("OnClick", function()
		ResetModuleSettings()
		core:ApplyModule(Module)
		RefreshSettingsPanel()
		Print("settings reset to default")
	end)

	local statusText = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	statusText:SetJustifyH("LEFT")
	statusText:SetWordWrap(true)
	statusText:SetTextColor(0.8, 0.8, 0.8)
	panel.statusText = statusText

	function panel:Refresh()
		if self.refreshing then
			return
		end
		self.refreshing = true

		local settings = Module.settings or DEFAULTS
		local enabled = settings.enabled ~= false
		local layout = settings.layout or "default"
		if layout ~= "moved" and layout ~= "bfa" then
			layout = "default"
		end
		local scale = tonumber(settings.scale) or 1
		local hotkeyOpacity = tonumber(settings.hotkeyOpacity) or 1

		self.cbEnabled:SetChecked(enabled)
		self.cbLayoutDefault:SetChecked(layout == "default")
		self.cbLayoutMoved:SetChecked(layout == "moved")
		self.cbLayoutBfa:SetChecked(layout == "bfa")
		self.cbHideGryphons:SetChecked(settings.hideGryphons and true or false)
		SetPanelSlider(self.sliderScale, scale, string.format("%.2f", scale))
		SetPanelSlider(self.sliderHotkeys, hotkeyOpacity, string.format("%.2f", hotkeyOpacity))

		self.statusText:SetText(string.format("Current: layout %s, scale %s, gryphons %s, hotkey opacity %s.",
			layout, string.format("%.2f", scale), settings.hideGryphons and "hidden" or "shown",
			string.format("%.2f", hotkeyOpacity)))

		self.refreshing = false
	end

	panel.OnCommit = function() end
	panel.OnDefault = function(self)
		ResetModuleSettings()
		core:ApplyModule(Module)
		self:Refresh()
	end
	panel.OnRefresh = function(self)
		self:Refresh()
	end

	panel:SetScript("OnSizeChanged", function(self)
		LayoutSettingsPanel(self)
	end)
	panel:SetScript("OnShow", function(self)
		LayoutSettingsPanel(self)
		self:Refresh()
	end)

	LayoutSettingsPanel(panel)
	settingsPanel = panel
	return panel
end

RefreshSettingsPanel = function()
	if settingsPanel and settingsPanel.Refresh then
		settingsPanel:Refresh()
	end
end

local function RegisterBlizzardSettings()
	if settingsCategory then
		return true
	end
	local panel = EnsureSettingsPanel()

	if type(Settings) == "table" and type(SettingsInbound) == "table"
		and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
		local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, panel.name)
		if ok and category then
			local ok2 = pcall(Settings.RegisterAddOnCategory, category)
			if ok2 then
				settingsCategory = category
				return true
			end
		end
	end

	if type(InterfaceOptions_AddCategory) == "function" then
		local ok, category = pcall(InterfaceOptions_AddCategory, panel)
		if ok then
			settingsCategory = category or panel
			return true
		end
	end
	return false
end

OpenOptions = function()
	if RegisterBlizzardSettings() and settingsCategory and type(Settings) == "table" and Settings.OpenToCategory then
		local categoryID = settingsCategory.GetID and settingsCategory:GetID() or settingsCategory.ID
		if categoryID ~= nil then
			local ok = pcall(Settings.OpenToCategory, categoryID)
			if ok then
				return
			end
		end
	end
	if type(InterfaceOptionsFrame_OpenToCategory) == "function" then
		local ok = pcall(InterfaceOptionsFrame_OpenToCategory, settingsPanel or "QbUI: KActionBars")
		if ok then
			return
		end
	end
	if core and core.OnChatCommand then
		local ok = pcall(core.OnChatCommand, core, "")
		if ok then
			return
		end
	end
	PrintHelp()
end

local registerFrame = CreateFrame("Frame")
registerFrame:RegisterEvent("ADDON_LOADED")
registerFrame:RegisterEvent("PLAYER_LOGIN")
registerFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
registerFrame:SetScript("OnEvent", function(self)
	if RegisterBlizzardSettings() then
		self:UnregisterAllEvents()
	end
end)
RegisterBlizzardSettings()
if C_Timer and C_Timer.After then
	C_Timer.After(1, function()
		if RegisterBlizzardSettings() and registerFrame then
			registerFrame:UnregisterAllEvents()
		end
	end)
	C_Timer.After(3, function()
		if RegisterBlizzardSettings() and registerFrame then
			registerFrame:UnregisterAllEvents()
		end
	end)
end

HookClassicUI()
if C_Timer and C_Timer.After then
	C_Timer.After(0.5, function()
		if not classicHadUpdate then
			if not baselineCaptured then
				CaptureBaseline()
			end
			classicHadUpdate = true
			if Module.settings and Module.settings.enabled ~= false then
				Module:Apply()
			end
		end
	end)
end
