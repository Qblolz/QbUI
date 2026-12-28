local ADDON_NAME, ns = ...

local core = LibStub("AceAddon-3.0"):GetAddon("QbUI")

local L = setmetatable({
    ["Aura Filter"] = "Aura Filter",
    ["Enable module"] = "Enable module",
    ["Target"] = "Target",
    ["Focus"] = "Focus",
    ["Target of Target"] = "Target of Target",
    ["Focus Target"] = "Focus Target",
    ["Enable filtering"] = "Enable filtering",
    ["Filter buffs"] = "Filter buffs",
    ["Filter debuffs"] = "Filter debuffs",
    ["Spells to hide"] = "Spells to hide",
    ["Open spell list"] = "Open spell list",
    ["Apply filter"] = "Apply filter",
    ["Checked spells are hidden on the enabled frames."] = "Checked spells are hidden on the enabled frames.",
}, { __index = function(_, key) return key end })
ns.L = L

local FRAME_KEYS = { "target", "focus", "targettarget", "focustarget" }
local FRAME_LABELS = {
    target = "Target",
    focus = "Focus",
    targettarget = "Target of Target",
    focustarget = "Focus Target",
}

local DEFAULT_SPELL_STATES = {
    -- Hidden by default
    [57820] = true,
    [57819] = true,
    [57821] = true,
    [57822] = true,
    [48864] = true, -- Aura of the Forgotten
    [319464] = true,
    [319465] = true,
    [72968] = true, -- Precious's Ribbon
    [71432] = true, -- Mote of Anger
    [70013] = true, -- Quel'Delar's Compulsion
    [31694] = true, -- Strange Feeling
    [53768] = true, -- Haunted...
    [60311] = true, -- Dark Discernment
    [73422] = true, -- Chaos Bane
    [71905] = true, -- Soul Fragment
    [46736] = true, -- Personalized Weather
    [46738] = true, -- Personalized Weather
    [42976] = true, -- Executioner

    -- Listed but not hidden
    [67016] = false,
    [15286] = false,
    [19506] = false,
    [57623] = false,
    [53138] = false,
    [55610] = false,
    [57567] = false,
    [30809] = false,
}

local defaults = {
    enabled = true,
    frames = {
        target = { enabled = true, buffs = true, debuffs = true },
        focus = { enabled = true, buffs = true, debuffs = true },
        targettarget = { enabled = true, buffs = true, debuffs = true },
        focustarget = { enabled = true, buffs = true, debuffs = true },
    },
    spellStates = DEFAULT_SPELL_STATES,
}

local Module = core:RegisterModule({
    id = ADDON_NAME,
    name = "Aura Filter",
    defaults = defaults,
})

ns.module = Module

local PLAYER_UNITS = {
    player = true,
    vehicle = true,
    pet = true,
}

local FALLBACK_AURA_ROW_WIDTH = 122
local FALLBACK_TOT_AURA_ROW_WIDTH = 101
local FALLBACK_NUM_TOT_AURA_ROWS = 2

local ROW_HEIGHT = 24
local VISIBLE_ROWS = 16

local spellListFrame
local spellInfoCache = {}

local function GetSpellInfoCached(id)
    local info = spellInfoCache[id]
    if not info then
        local name, _, icon = GetSpellInfo(id)
        info = {
            name = name or ("Spell " .. tostring(id)),
            icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        }
        spellInfoCache[id] = info
    end
    return info
end

local function EnsureSettings(self)
    local settings = self and self.settings
    if not settings then
        return nil
    end

    if type(settings.frames) ~= "table" then
        settings.frames = {}
    end
    for index = 1, #FRAME_KEYS do
        local key = FRAME_KEYS[index]
        local frameSettings = settings.frames[key]
        if type(frameSettings) ~= "table" then
            frameSettings = {}
            settings.frames[key] = frameSettings
        end
        if frameSettings.enabled == nil then frameSettings.enabled = true end
        if frameSettings.buffs == nil then frameSettings.buffs = true end
        if frameSettings.debuffs == nil then frameSettings.debuffs = true end
    end

    if type(settings.spellStates) ~= "table" then
        settings.spellStates = {}
    end

    -- Merge the old comma/newline-separated list from the first version.
    if type(settings.spells) == "string" then
        for id in settings.spells:gmatch("%d+") do
            local value = tonumber(id)
            if value then
                settings.spellStates[value] = true
            end
        end
        settings.spells = nil
    end

    return settings
end

local function BuildSpellSet(states)
    local set = {}
    for id, enabled in pairs(states or {}) do
        if enabled then
            set[id] = true
        end
    end
    return set
end

local function GetFrameSettings(self)
    local settings = Module.settings
    if not settings or settings.enabled == false then
        return nil
    end

    local frames = settings.frames
    local unit = self and self.unit
    local frameSettings = unit and frames and frames[unit]
    if not frameSettings or frameSettings.enabled == false then
        return nil
    end

    return frameSettings
end

local function EnsureAuraFrame(self, frameName, template)
    local frame = _G[frameName]
    if frame then
        return frame
    end

    local ok, created = pcall(CreateFrame, "Button", frameName, self, template)
    if not ok or not created then
        return nil
    end
    created.unit = self.unit
    return created
end

-- MoP (5.4.8) returns spellId at the 11th position, while older clients return
-- it at the 10th. Accept either so the filter works on both layouts.
local function GetAuraSpellID(extraA, extraB)
    if type(extraB) == "number" then
        return extraB
    end
    if type(extraA) == "number" then
        return extraA
    end
    return nil
end

-- Re-renders the aura frames with the configured blacklist. This runs after
-- Blizzard's TargetFrame_UpdateAuras so the final layout/positions use only
-- the auras that are not hidden.
local function FilterAuras(self)
    local frameSettings = GetFrameSettings(self)
    if not frameSettings then
        return
    end

    local filterBuffs = frameSettings.buffs ~= false
    local filterDebuffs = frameSettings.debuffs ~= false
    if not filterBuffs and not filterDebuffs then
        return
    end
    if not Module.spellSet then
        return
    end
    if type(TargetFrame_UpdateAuraPositions) ~= "function" then
        return
    end

    local selfName = self:GetName()
    if not selfName then
        return
    end

    local spellSet = Module.spellSet
    local maxBuffs = _G.MAX_TARGET_BUFFS or 32
    local maxDebuffs = _G.MAX_TARGET_DEBUFFS or 16
    local playerIsTarget = UnitIsUnit("player", self.unit)
    local canAssist = UnitCanAssist("player", self.unit)

    local buffFilter
    if _G.SHOW_CASTABLE_BUFFS == "1" and canAssist then
        buffFilter = "RAID"
    end

    local debuffFilter
    if _G.SHOW_DISPELLABLE_DEBUFFS == "1" and canAssist then
        debuffFilter = "RAID"
    end

    local buffs = {}
    for i = 1, maxBuffs do
        local name, _, icon, count, _, duration, expirationTime, caster, canStealOrPurge, _, spellID =
            UnitBuff(self.unit, i, buffFilter)
        if not name or not icon then
            break
        end
        if not self.maxBuffs or i <= self.maxBuffs then
            if not (filterBuffs and spellID and spellSet[spellID]) then
                buffs[#buffs + 1] = {
                    index = i,
                    icon = icon,
                    count = count,
                    duration = duration,
                    expirationTime = expirationTime,
                    caster = caster,
                    canStealOrPurge = canStealOrPurge,
                }
            end
        end
    end

    -- Current target frames sort debuffs the same way: player-cast first,
    -- then in the order returned by UnitDebuff.
    local unitDebuffList = {}
    local index = 1
    local name, rank, icon, count, debuffType, duration, expirationTime, caster,
        _, _, spellID, _, _, isCastByPlayer = UnitDebuff(self.unit, index, debuffFilter)
    while name do
        unitDebuffList[index] = {
            index, name, rank, icon, count, debuffType, duration, expirationTime,
            caster, spellID, isCastByPlayer,
        }
        index = index + 1
        name, rank, icon, count, debuffType, duration, expirationTime, caster,
            _, _, spellID, _, _, isCastByPlayer = UnitDebuff(self.unit, index, debuffFilter)
    end

    table.sort(unitDebuffList, function(a, b)
        if a[9] == "player" and b[9] ~= "player" then
            return true
        elseif a[9] ~= "player" and b[9] == "player" then
            return false
        end
        return a[1] < b[1]
    end)

    local isEnemy = UnitCanAttack("player", self.unit)
    local debuffs = {}
    for i = 1, maxDebuffs do
        local entry = unitDebuffList[i]
        if not entry then
            break
        end
        local auraIndex, auraName, _, auraIcon, auraCount, auraDebuffType, auraDuration,
            auraExpiration, auraCaster, auraSpellID, castByPlayer = unpack(entry)
        if not auraIcon then
            break
        end
        local shouldShow = true
        if type(TargetFrame_ShouldShowDebuffs) == "function" then
            shouldShow = TargetFrame_ShouldShowDebuffs(self.unit, auraCaster, isEnemy, auraSpellID, castByPlayer)
        end
        if (not self.maxDebuffs or i <= self.maxDebuffs)
            and shouldShow
            and not (filterDebuffs and auraSpellID and spellSet[auraSpellID]) then
            debuffs[#debuffs + 1] = {
                index = auraIndex,
                icon = auraIcon,
                count = auraCount,
                debuffType = auraDebuffType,
                duration = auraDuration,
                expirationTime = auraExpiration,
                caster = auraCaster,
            }
        end
    end

    local largeBuffList = {}
    for n = 1, #buffs do
        local data = buffs[n]
        local frameName = selfName .. "Buff" .. n
        local frame = EnsureAuraFrame(self, frameName, "TargetBuffFrameTemplate")
        if not frame then
            break
        end
        frame:SetID(data.index)

        local iconRegion = frame.Icon or _G[frameName .. "Icon"]
        if iconRegion then
            iconRegion:SetTexture(data.icon)
        end

        local countFrame = frame.Count or _G[frameName .. "Count"]
        if countFrame then
            if (data.count or 0) > 1 and self.showAuraCount then
                countFrame:SetText(data.count)
                countFrame:Show()
            else
                countFrame:Hide()
            end
        end

        local cooldown = frame.Cooldown or _G[frameName .. "Cooldown"]
        if cooldown then
            if data.duration > 0 then
                cooldown:Show()
                if CooldownFrame_SetTimer then
                    CooldownFrame_SetTimer(cooldown, data.expirationTime - data.duration, data.duration, 1)
                elseif cooldown.SetCooldown then
                    cooldown:SetCooldown(data.expirationTime - data.duration, data.duration)
                end
            else
                cooldown:Hide()
            end
        end

        local stealable = frame.Stealable or _G[frameName .. "Stealable"]
        if stealable then
            if not playerIsTarget and data.canStealOrPurge then
                stealable:Show()
            else
                stealable:Hide()
            end
        end

        largeBuffList[n] = (not playerIsTarget and PLAYER_UNITS[data.caster]) or nil
        frame:ClearAllPoints()
        frame:Show()
    end

    for n = #buffs + 1, maxBuffs do
        local frame = _G[selfName .. "Buff" .. n]
        if frame then
            frame:Hide()
            frame:ClearAllPoints()
        else
            break
        end
    end

    local largeDebuffList = {}
    for n = 1, #debuffs do
        local data = debuffs[n]
        local frameName = selfName .. "Debuff" .. n
        local frame = EnsureAuraFrame(self, frameName, "TargetDebuffFrameTemplate")
        if not frame then
            break
        end
        frame:SetID(data.index)

        local iconRegion = frame.Icon or _G[frameName .. "Icon"]
        if iconRegion then
            iconRegion:SetTexture(data.icon)
        end

        local countFrame = frame.Count or _G[frameName .. "Count"]
        if countFrame then
            if (data.count or 0) > 1 and self.showAuraCount then
                countFrame:SetText(data.count)
                countFrame:Show()
            else
                countFrame:Hide()
            end
        end

        local cooldown = frame.Cooldown or _G[frameName .. "Cooldown"]
        if cooldown then
            if data.duration > 0 then
                cooldown:Show()
                if CooldownFrame_SetTimer then
                    CooldownFrame_SetTimer(cooldown, data.expirationTime - data.duration, data.duration, 1)
                elseif cooldown.SetCooldown then
                    cooldown:SetCooldown(data.expirationTime - data.duration, data.duration)
                end
            else
                cooldown:Hide()
            end
        end

        local border = frame.Border or _G[frameName .. "Border"]
        if border then
            local color = (DebuffTypeColor and (DebuffTypeColor[data.debuffType or "none"] or DebuffTypeColor.none))
            if color then
                border:SetVertexColor(color.r, color.g, color.b)
            end
        end

        largeDebuffList[n] = PLAYER_UNITS[data.caster]
        frame:ClearAllPoints()
        frame:Show()
    end

    for n = #debuffs + 1, maxDebuffs do
        local frame = _G[selfName .. "Debuff" .. n]
        if frame then
            frame:Hide()
            frame:ClearAllPoints()
        else
            break
        end
    end

    self.auraRows = 0

    local haveTargetOfTarget = self.totFrame and self.totFrame:IsShown()
        and self.totFrame:GetParent() == self
    self.spellbarAnchor = nil

    local auraRowWidth = _G.AURA_ROW_WIDTH or FALLBACK_AURA_ROW_WIDTH
    local totRowWidth = self.TOT_AURA_ROW_WIDTH or _G.TOT_AURA_ROW_WIDTH or FALLBACK_TOT_AURA_ROW_WIDTH
    local numTotRows = _G.NUM_TOT_AURA_ROWS or FALLBACK_NUM_TOT_AURA_ROWS

    local maxRowWidth = (haveTargetOfTarget and totRowWidth) or auraRowWidth
    local mirrorAurasVertically = self.buffsOnTop and true or false
    if TargetFrame_UpdateBuffAnchor then
        TargetFrame_UpdateAuraPositions(self, selfName .. "Buff", #buffs, #debuffs,
            largeBuffList, TargetFrame_UpdateBuffAnchor, maxRowWidth, 3, mirrorAurasVertically)
    end

    maxRowWidth = (haveTargetOfTarget and self.auraRows < numTotRows and totRowWidth)
        or auraRowWidth
    if TargetFrame_UpdateDebuffAnchor then
        TargetFrame_UpdateAuraPositions(self, selfName .. "Debuff", #debuffs, #buffs,
            largeDebuffList, TargetFrame_UpdateDebuffAnchor, maxRowWidth, 4, mirrorAurasVertically)
    end

    if self.spellbar and Target_Spellbar_AdjustPosition then
        Target_Spellbar_AdjustPosition(self.spellbar)
    end
end

local function GetSortedSpellIDs(searchText)
    local ids = {}
    local states = (Module.settings and Module.settings.spellStates) or {}
    local search = (searchText or ""):lower()
    local numeric = search:match("^%d+$")

    for id in pairs(states) do
        local matches = search == ""
        if not matches then
            if numeric then
                matches = tostring(id):find(numeric, 1, true) ~= nil
            else
                local info = GetSpellInfoCached(id)
                matches = info.name:lower():find(search, 1, true) ~= nil
            end
        end
        if matches then
            ids[#ids + 1] = id
        end
    end

    table.sort(ids)
    return ids
end

local function CreateSpellListFrame()
    local frame = CreateFrame("Frame", "QbUI_AuraFilter_SpellList", UIParent)
    frame:SetSize(500, 560)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:SetScale(1.1)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", frame, "TOP", 0, -16)
    title:SetText("Aura Filter - Spells")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
        frame:Hide()
    end)

    local countText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -38, -18)

    local searchLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -42)
    searchLabel:SetText("Search:")

    local search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    search:SetSize(200, 20)
    search:SetPoint("LEFT", searchLabel, "RIGHT", 8, 0)
    search:SetAutoFocus(false)
    search:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    search:SetScript("OnTextChanged", function()
        frame:Refresh()
    end)

    local scroll = CreateFrame("ScrollFrame", "QbUI_AuraFilter_SpellScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -68)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -40, 66)
    scroll:EnableMouseWheel(true)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local rows = {}
    for index = 1, VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        row:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")

        row.box = row:CreateTexture(nil, "ARTWORK")
        row.box:SetSize(16, 16)
        row.box:SetPoint("LEFT", row, "LEFT", 2, 0)
        row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")

        row.check = row:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(16, 16)
        row.check:SetPoint("CENTER", row.box, "CENTER", 0, 0)
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.check:Hide()

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row, "LEFT", 26, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.text:SetPoint("LEFT", row, "LEFT", 48, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -70, 0)
        row.text:SetJustifyH("LEFT")

        row.idText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.idText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.idText:SetJustifyH("RIGHT")

        row:SetScript("OnClick", function(self)
            local id = self.spellID
            if not id then
                return
            end
            self.checked = not self.checked
            if self.checked then
                self.check:Show()
            else
                self.check:Hide()
            end
            Module.settings.spellStates[id] = self.checked and true or false
            Module:Apply()
            frame:UpdateCount()
        end)

        row:SetScript("OnEnter", function(self)
            local id = self.spellID
            if not id then
                return
            end
            local info = GetSpellInfoCached(id)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(info.name)
            GameTooltip:AddLine("Spell ID: " .. id, 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Checked = hidden", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        rows[index] = row
    end

    local addLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    addLabel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 20, 38)
    addLabel:SetText("Add ID:")

    local addBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    addBox:SetSize(90, 20)
    addBox:SetPoint("LEFT", addLabel, "RIGHT", 8, 0)
    addBox:SetAutoFocus(false)
    addBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    local addButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    addButton:SetSize(60, 22)
    addButton:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
    addButton:SetText("Add")

    local removeButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    removeButton:SetSize(60, 22)
    removeButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 28)
    removeButton:SetText("Remove")

    local removeBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    removeBox:SetSize(70, 20)
    removeBox:SetPoint("RIGHT", removeButton, "LEFT", -6, 0)
    removeBox:SetAutoFocus(false)
    removeBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    local removeLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    removeLabel:SetPoint("RIGHT", removeBox, "LEFT", -6, 0)
    removeLabel:SetText("Remove ID:")

    local function AddFromBox()
        local text = addBox:GetText() or ""
        local added = false
        for id in text:gmatch("%d+") do
            local value = tonumber(id)
            if value then
                Module.settings.spellStates[value] = true
                added = true
            end
        end
        addBox:SetText("")
        addBox:ClearFocus()
        if added then
            Module:Apply()
            frame:Refresh()
        end
    end

    local function RemoveFromBox()
        local text = removeBox:GetText() or ""
        local removed = false
        for id in text:gmatch("%d+") do
            local value = tonumber(id)
            if value then
                Module.settings.spellStates[value] = nil
                removed = true
            end
        end
        removeBox:SetText("")
        removeBox:ClearFocus()
        if removed then
            Module:Apply()
            frame:Refresh()
        end
    end

    addButton:SetScript("OnClick", AddFromBox)
    addBox:SetScript("OnEnterPressed", AddFromBox)
    removeButton:SetScript("OnClick", RemoveFromBox)
    removeBox:SetScript("OnEnterPressed", RemoveFromBox)

    function frame:UpdateCount()
        local total, hidden = 0, 0
        for _, enabled in pairs(Module.settings.spellStates) do
            total = total + 1
            if enabled then
                hidden = hidden + 1
            end
        end
        countText:SetText(string.format("Hidden: %d / %d", hidden, total))
    end

    function frame:UpdateRows(offset)
        local ids = self.filteredIDs or {}
        local total = #ids

        content:SetWidth(math.max((scroll:GetWidth() or 1) - 22, 1))
        content:SetHeight(math.max(total * ROW_HEIGHT, 1))
        if scroll.UpdateScrollChildRect then
            scroll:UpdateScrollChildRect()
        end

        offset = offset or scroll:GetVerticalScroll() or 0
        local first = math.floor(offset / ROW_HEIGHT) + 1
        local maxFirst = math.max(1, total - VISIBLE_ROWS + 1)
        if first > maxFirst then
            first = maxFirst
        end
        if first < 1 then
            first = 1
        end

        for index = 1, VISIBLE_ROWS do
            local row = rows[index]
            local id = ids[first + index - 1]
            if id then
                local info = GetSpellInfoCached(id)
                row.spellID = id
                row:Show()
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(first + index - 2) * ROW_HEIGHT)
                row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
                local checked = Module.settings.spellStates[id] == true
                row.checked = checked
                if checked then
                    row.check:Show()
                else
                    row.check:Hide()
                end
                row.icon:SetTexture(info.icon)
                row.text:SetText(info.name)
                row.idText:SetText(tostring(id))
            else
                row.spellID = nil
                row:Hide()
            end
        end
    end

    function frame:Refresh()
        self.filteredIDs = GetSortedSpellIDs(search:GetText())
        scroll:SetVerticalScroll(0)
        self:UpdateRows(0)
        self:UpdateCount()
    end

    scroll:SetScript("OnVerticalScroll", function(_, offset)
        frame:UpdateRows(offset)
    end)

    scroll:SetScript("OnMouseWheel", function(self, delta)
        local scrollBar = _G[self:GetName() .. "ScrollBar"]
        if scrollBar then
            scrollBar:SetValue(scrollBar:GetValue() - delta * ROW_HEIGHT * 3)
        end
    end)

    frame:SetScript("OnSizeChanged", function()
        content:SetWidth(math.max((scroll:GetWidth() or 1) - 22, 1))
        frame:UpdateRows()
    end)

    frame:SetScript("OnShow", function(self)
        self:Refresh()
        if self.Raise then
            self:Raise()
        end
    end)

    frame:SetScript("OnHide", function()
        if search then search:ClearFocus() end
        if addBox then addBox:ClearFocus() end
        if removeBox then removeBox:ClearFocus() end
    end)

    table.insert(UISpecialFrames, frame:GetName())
    return frame
end

function Module:OpenSpellList()
    if not spellListFrame then
        spellListFrame = CreateSpellListFrame()
    end
    spellListFrame:Show()
    spellListFrame:Refresh()
end

local hooked = false

local function InstallHook()
    if hooked then
        return true
    end
    if type(TargetFrame_UpdateAuras) ~= "function" then
        return false
    end
    hooked = true
    hooksecurefunc("TargetFrame_UpdateAuras", FilterAuras)
    return true
end

function Module:RefreshFrames()
    if type(TargetFrame_UpdateAuras) ~= "function" then
        return
    end
    core:RunOutOfCombat(function()
        if _G.TargetFrame then
            TargetFrame_UpdateAuras(_G.TargetFrame)
        end
        if _G.FocusFrame then
            TargetFrame_UpdateAuras(_G.FocusFrame)
        end
    end)
end

function Module:Apply()
    local settings = EnsureSettings(self)
    if not settings then
        return
    end

    if settings.enabled == false then
        self.spellSet = nil
        self:RefreshFrames()
        return
    end

    self.spellSet = BuildSpellSet(settings.spellStates)
    self:RefreshFrames()
end

function Module:Disable()
    self.spellSet = nil
    self:RefreshFrames()
end

function Module:GetOptions()
    local module = self
    if not EnsureSettings(module) or not module.settings then
        return {
            type = "group",
            name = L["Aura Filter"],
            args = {},
        }
    end

    local function opt(key, option)
        return core:Option(module, key, option)
    end

    local function frameToggle(frameKey, key, name, order)
        return {
            type = "toggle",
            name = name,
            order = order,
            width = "full",
            get = function()
                local frameSettings = module.settings.frames[frameKey]
                return frameSettings and frameSettings[key] ~= false
            end,
            set = function(_, value)
                local frameSettings = module.settings.frames[frameKey]
                if frameSettings then
                    frameSettings[key] = value and true or false
                    module:Apply()
                end
            end,
        }
    end

    local frameArgs = {}
    for index = 1, #FRAME_KEYS do
        local key = FRAME_KEYS[index]
        frameArgs[key] = {
            type = "group",
            name = FRAME_LABELS[key],
            inline = true,
            order = index + 1,
            args = {
                enabled = frameToggle(key, "enabled", L["Enable filtering"], 1),
                buffs = frameToggle(key, "buffs", L["Filter buffs"], 2),
                debuffs = frameToggle(key, "debuffs", L["Filter debuffs"], 3),
            },
        }
    end

    local spellsGroup = {
        type = "group",
        name = L["Spells to hide"],
        inline = true,
        order = 10,
        args = {
            summary = {
                type = "description",
                name = function()
                    local total, hidden = 0, 0
                    for _, enabled in pairs(module.settings.spellStates) do
                        total = total + 1
                        if enabled then
                            hidden = hidden + 1
                        end
                    end
                    return string.format("Hidden: %d / %d spells", hidden, total)
                end,
                order = 1,
                fontSize = "medium",
            },
            open = {
                type = "execute",
                name = L["Open spell list"],
                order = 2,
                width = "full",
                func = function()
                    module:OpenSpellList()
                end,
            },
        },
    }

    local args = {
        enabled = opt("enabled", {
            type = "toggle",
            name = L["Enable module"],
            order = 1,
            width = "full",
        }),
        spells = spellsGroup,
        apply = {
            type = "execute",
            name = L["Apply filter"],
            order = 2000,
            width = "full",
            func = function()
                module:Apply()
            end,
        },
    }

    for key, group in pairs(frameArgs) do
        args[key] = group
    end

    return {
        type = "group",
        name = L["Aura Filter"],
        args = args,
    }
end

if not InstallHook() then
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:SetScript("OnEvent", function(self)
        if InstallHook() then
            self:UnregisterAllEvents()
        else
            print("|cffff8080QbUI-AuraFilter:|r TargetFrame_UpdateAuras not found; aura filter is inactive.")
            self:UnregisterAllEvents()
        end
    end)
end
