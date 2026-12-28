local ADDON_NAME, ns = ...

-- Embedded EditMode layout.
-- The string is data only. Importing is still done by Blizzard's secure
-- Import dialog: this module only opens that dialog and prefills the string
-- and layout name. The player must confirm with the Import button.

local LAYOUT_NAME = "QbUI"

local LAYOUT_STRING = [==[2 43 0 12 1 6 7 UIParent -482.0 53.0 0 ##&('%$$ 0 6 1 1 4 UIParent 0.0 -50.0 -1 ##0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 0 1 7 7 UIParent 254.0 16.0 0 ##0%2&$$%/'%+#3',$1<-#4#&()#/#.-($ 0 1 1 6 7 UIParent -250.0 63.0 0 ##0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 3 1 2 5 UIParent -6.0 250.0 0 #$0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 7 1 1 4 UIParent 0.0 -100.0 -1 ##0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 4 1 2 0 MultiBarRight -6.0 0.0 0 #$0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 13 1 6 7 UIParent -482.0 53.0 0 &(-#/#.-($ 0 2 1 6 7 UIParent 6.0 57.0 0 ##0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 5 1 1 4 UIParent 0.0 0.0 -1 ##0%$$%/'%2&3',$(#-#1<&(4#/#.-($ 0 11 1 6 7 UIParent -476.0 54.0 0 ##/#.-($&($$'%,#-# 0 10 1 6 7 UIParent -482.0 53.0 0 ##/#&($$'%.-($-# 2 -1 1 2 2 UIParent 0.0 0.0 -1 ##%( 4 -1 1 7 7 UIParent 0.0 45.0 -1 # 8 -1 1 8 8 UIParent -9.0 85.0 -1 #-$$ 16 -1 1 0 0 UIParent -7.0 -140.0 -1 # 17 -1 1 7 7 UIParent 0.0 45.0 -1 #- 9 -1 1 2 2 UIParent -110.0 -275.0 -1 #K%#&-($$#'$ 18 -1 1 4 4 UIParent 0.0 -150.0 -1 # 5 0 1 2 2 UIParent -255.0 -10.0 -1 ##%#&.$#(()( 5 1 1 2 2 UIParent -270.0 -155.0 -1 ##%#$#'+(()(-$ 10 -1 1 8 8 MicroButtonAndBagsBar 0.0 0.0 -1 ##%)&-$# 21 -1 1 7 7 UIParent -410.0 380.0 -1 ~0=0,13=0,7=100,14=0,2=0,4=5,8=0,9=3,5=5,10=0,3=0,6=0,12=5,11=0 11 -1 1 2 2 MicroButtonAndBagsBar 0.0 10.0 -1 ##%(&#$# 3 6 1 5 5 UIParent 0.0 0.0 -1 .#-#4$/# 3 0 1 3 3 UIParent 445.9 251.1 0 ;#<#=#$#@$A$3&B$:$># 3 1 1 4 4 UIParent -305.3 250.6 0 >#%#<#=#3&;# 3 3 1 0 0 UIParent 369.3 -427.4 0 1%'$3#C#(#-k.G)#/# 3 7 1 4 4 UIParent 0.0 0.0 -1 3# 3 8 1 2 8 TargetFrame 12.0 24.0 -1 3#?# 3 4 1 0 0 UIParent 512.8 -802.4 0 .G0%2(-k/#1$,# 3 9 1 2 8 FocusFrame 12.0 24.0 -1 3#?# 3 2 1 7 7 UIParent -287.3 407.0 0 >#;#<#&$=#3&%# 3 5 1 5 5 UIParent 0.0 0.0 -1 &#3#*$ 6 -1 1 6 6 UIParent 35.0 50.0 -1 #'%$&7$A 12 0 1 7 7 StatusTrackingBarManager 0.0 0.0 -1 &- 12 1 1 7 7 StatusTrackingBarManager 0.0 17.0 -1 &- 13 -1 1 5 5 UIParent 0.0 0.0 -1 #( 7 -1 1 7 7 UIParent 0.0 45.0 -1 # 14 -1 1 1 1 UIParent 0.0 -100.0 -1 ## 19 -1 1 6 0 ChatFrame1 0.0 44.0 -1 # 15 -1 1 5 5 UIParent 0.0 0.0 -1 #- 1 -1 1 4 4 UIParent 0.0 0.0 -1 #&%#&#$#'#]==]

local promptedThisSession = false

local function LayoutExists()
    local manager = _G.EditModeManagerFrame
    local layoutInfo = manager and manager.layoutInfo
    if not layoutInfo or not layoutInfo.layouts then
        return false
    end
    for _, layout in ipairs(layoutInfo.layouts) do
        if layout.layoutName == LAYOUT_NAME and layout.layoutType ~= 0 then
            return true
        end
    end
    return false
end

local function EnsureLayoutIndexCache(manager)
    if manager.highestLayoutIndexByType then
        return
    end

    -- UpdateDropdownOptions normally initializes this. If the import dialog is
    -- opened before the EditMode layout dropdown has been built, MakeNewLayout
    -- would otherwise do: self.highestLayoutIndexByType[layoutType] -> nil.
    if manager.UpdateDropdownOptions then
        pcall(manager.UpdateDropdownOptions, manager)
    end

    if not manager.highestLayoutIndexByType then
        manager.highestLayoutIndexByType = {}
        local layouts = manager.layoutInfo and manager.layoutInfo.layouts
        if layouts then
            for index, layout in ipairs(layouts) do
                local layoutType = layout.layoutType
                if layoutType ~= nil then
                    local highest = manager.highestLayoutIndexByType[layoutType]
                    if not highest or highest < index then
                        manager.highestLayoutIndexByType[layoutType] = index
                    end
                end
            end
        end
    end
end

local function ShowImportDialog(force)
    if not force and (promptedThisSession or LayoutExists()) then
        return true
    end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end

    local manager = _G.EditModeManagerFrame
    if not manager then
        return false
    end
    EnsureLayoutIndexCache(manager)

    local dialog = _G.EditModeImportLayoutDialog
    if not dialog or not dialog.ShowDialog
        or not dialog.ImportBox or not dialog.ImportBox.EditBox
        or not dialog.LayoutNameEditBox then
        return false
    end

    promptedThisSession = true
    local ok, err = pcall(function()
        dialog:ShowDialog()
        dialog.ImportBox.EditBox:SetText(LAYOUT_STRING)
        dialog.LayoutNameEditBox:SetText(LAYOUT_NAME)
    end)
    if not ok then
        promptedThisSession = false
        print("|cffff8080QbUI:|r import dialog error: " .. tostring(err))
        return false
    end

    if dialog.UpdateAcceptButtonEnabledState then
        dialog:UpdateAcceptButtonEnabledState()
    end

    if not dialog.importLayoutInfo then
        print("|cffffcc00QbUI:|r could not prefill the import string. Paste the QbUI layout string into the Import window and press Import.")
        if dialog.ImportBox.EditBox.HighlightText then
            dialog.ImportBox.EditBox:HighlightText()
        end
    elseif LayoutExists() then
        print("|cffffcc00QbUI:|r a layout named QbUI already exists. Rename or delete the old layout first, or change the layout name in the Import dialog.")
    else
        print("|cff00ff00QbUI:|r import string prefilled. Press Import to create the QbUI layout.")
    end

    return true
end

local function TryShowImportDialog(attempt, force)
    attempt = attempt or 1
    if ShowImportDialog(force) then
        return
    end
    if attempt < 10 and C_Timer and C_Timer.After then
        C_Timer.After(1, function()
            TryShowImportDialog(attempt + 1, force)
        end)
    end
end

ns.ShowLayoutImportDialog = function()
    TryShowImportDialog(1, true)
end

local hooked = false

local function InstallHook(attempt)
    attempt = attempt or 1

    local manager = _G.EditModeManagerFrame
    if manager and manager.EnterEditMode and hooksecurefunc then
        if not hooked then
            hooked = true
            hooksecurefunc(manager, "EnterEditMode", function()
                if promptedThisSession then
                    return
                end
                -- EnterEditMode has already called UpdateDropdownOptions, so
                -- highestLayoutIndexByType exists by this point.
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        TryShowImportDialog(1, false)
                    end)
                else
                    TryShowImportDialog(1, false)
                end
            end)
        end
        return
    end

    if attempt < 15 and C_Timer and C_Timer.After then
        C_Timer.After(1, function()
            InstallHook(attempt + 1)
        end)
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function()
    InstallHook()
end)
