local ADDON_NAME, ns = ...

local AceAddon = LibStub("AceAddon-3.0")
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")

local QbUI = AceAddon:NewAddon(ADDON_NAME, "AceEvent-3.0", "AceConsole-3.0", "AceTimer-3.0")

local L = setmetatable({}, { __index = function(_, key) return key end })

QbUI.modules = {}
QbUI.moduleByID = {}
QbUI.pendingModules = {}
QbUI.deferred = {}

ns.core = QbUI
ns.L = L
QbUI.L = L

local function CopyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            CopyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

ns.CopyDefaults = CopyDefaults

local function EnsureDB()
    if type(QbUIDB) ~= "table" then
        QbUIDB = {}
    end
    if type(QbUIDB.modules) ~= "table" then
        QbUIDB.modules = {}
    end
    if type(QbUIDB.presets) ~= "table" then
        QbUIDB.presets = {}
    end
    return QbUIDB
end

function QbUI:RegisterModule(def)
    assert(type(def) == "table", "QbUI: module definition must be a table")
    assert(type(def.id) == "string", "QbUI: module.id must be a string")

    if self.moduleByID[def.id] then
        return self.moduleByID[def.id]
    end

    if self.modulesInitialized then
        self:InitializeModule(def)
    else
        self.pendingModules[#self.pendingModules + 1] = def
    end

    return def
end

function QbUI:InitializeModule(def)
    local db = self.db or EnsureDB()
    local settings = db.modules[def.id]
    if type(settings) ~= "table" then
        settings = {}
        db.modules[def.id] = settings
    end

    CopyDefaults(settings, def.defaults or {})

    def.settings = settings
    def.core = self
    self.modules[#self.modules + 1] = def
    self.moduleByID[def.id] = def
end

function QbUI:InitializeModules()
    if self.modulesInitialized then
        return
    end
    self.modulesInitialized = true

    self.db = EnsureDB()

    for index = 1, #self.pendingModules do
        local def = self.pendingModules[index]
        self.pendingModules[index] = nil
        if not self.moduleByID[def.id] then
            self:InitializeModule(def)
        end
    end

    self:BuildOptions()
end

function QbUI:OnInitialize()
    self.db = EnsureDB()

    self:RegisterChatCommand("qbui", "OnChatCommand")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
end

function QbUI:OnEnable()
    self:InitializeModules()
    self:ApplyEverything()
end

function QbUI:PLAYER_ENTERING_WORLD()
    self:ApplyEverything()
end

function QbUI:DISPLAY_SIZE_CHANGED()
    self:ApplyEverything()
end

function QbUI:PLAYER_REGEN_ENABLED()
    self:FlushDeferred()
end

function QbUI:ApplyEverything()
    self:RunOutOfCombat(function()
        if ns.ApplyPreset then
            ns.ApplyPreset()
        end
        self:ApplyAll()
    end)
end

function QbUI:ApplyAll()
    for index = 1, #self.modules do
        self:ApplyModule(self.modules[index])
    end
end

function QbUI:ApplyModule(def)
    if def.settings.enabled == false then
        if def.Disable then
            local ok, err = pcall(def.Disable, def)
            if not ok then
                self:PrintError(def.id .. ": " .. tostring(err))
            end
        end
        return
    end

    if not def.Apply then
        return
    end

    local ok, err = pcall(def.Apply, def)
    if not ok then
        self:PrintError(def.id .. ": " .. tostring(err))
    end
end

function QbUI:RunOutOfCombat(func)
    if InCombatLockdown() then
        self.deferred[#self.deferred + 1] = func
    else
        func()
    end
end

function QbUI:FlushDeferred()
    local queue = self.deferred
    self.deferred = {}

    for index = 1, #queue do
        local ok, err = pcall(queue[index])
        if not ok then
            self:PrintError(tostring(err))
        end
    end
end

function QbUI:BuildOptions()
    local scaleText = string.format(
        L["Interface scale is fixed at %.3f so EditMode anchors stay in place."],
        ns.uiScale or 0.595
    )

    local root = {
        type = "group",
        name = "QbUI",
        childGroups = "tree",
        args = {
            general = {
                type = "group",
                name = L["General"],
                order = 0,
                args = {
                    info = {
                        type = "description",
                        name = L["Modular interface configuration. Presets and modules are applied automatically."],
                        order = 1,
                        width = "full",
                    },
                    scale = {
                        type = "description",
                        name = scaleText,
                        order = 2,
                        width = "full",
                    },
                    reapplyScale = {
                        type = "execute",
                        name = L["Reapply interface scale"],
                        order = 3,
                        width = "full",
                        func = function()
                            if ns.ApplyUIScale then
                                ns.ApplyUIScale()
                            end
                        end,
                    },
                    importLayout = {
                        type = "execute",
                        name = L["Import EditMode layout"],
                        desc = L["Opens Blizzard's Import Layout dialog with the embedded QbUI layout string."],
                        order = 4,
                        width = "full",
                        func = function()
                            if ns.ShowLayoutImportDialog then
                                ns.ShowLayoutImportDialog()
                            end
                        end,
                    },
                    reset = {
                        type = "execute",
                        name = L["Reset module settings"],
                        order = 5,
                        width = "full",
                        func = function()
                            self:ResetAll()
                        end,
                    },
                },
            },
            presets = {
                type = "group",
                name = L["Presets"],
                order = 1,
                args = ns.BuildPresetOptions and ns.BuildPresetOptions() or {},
            },
        },
    }

    for index = 1, #self.modules do
        local def = self.modules[index]
        if def.GetOptions then
            local ok, options = pcall(def.GetOptions, def)
            if ok and type(options) == "table" then
                options.order = options.order or (index + 1)
                root.args[def.id] = options
            elseif not ok then
                self:PrintError(def.id .. ": " .. tostring(options))
            end
        end
    end

    self.options = root
    AceConfig:RegisterOptionsTable(ADDON_NAME, root)

    -- The DF Settings backend is broken on this client (SettingsInbound nil).
    -- Keep the standalone AceConfig window working even if Blizzard registration fails.
    pcall(AceConfigDialog.AddToBlizOptions, AceConfigDialog, ADDON_NAME, "QbUI")
end

function QbUI:ResetAll()
    for index = 1, #self.modules do
        local def = self.modules[index]
        if def.settings then
            for key in pairs(def.settings) do
                def.settings[key] = nil
            end
            CopyDefaults(def.settings, def.defaults or {})
        end
    end

    self:ApplyEverything()
    self:Print(L["Settings reset"])
end

function QbUI:OnChatCommand(input)
    input = strtrim((input or ""):lower())

    if input == "reset" then
        self:ResetAll()
    elseif input == "scale" then
        if ns.ApplyUIScale then
            ns.ApplyUIScale()
        end
        local scale = UIParent and UIParent:GetScale() or 0
        self:Print(string.format("Interface scale: %.3f", scale))
    elseif input == "layout" then
        if ns.ShowLayoutImportDialog then
            ns.ShowLayoutImportDialog()
        end
    else
        local ok, err = pcall(AceConfigDialog.Open, AceConfigDialog, ADDON_NAME)
        if not ok then
            self:PrintError(tostring(err))
        end
    end
end

function QbUI:PrintError(message)
    self:Print("|cffff5555" .. tostring(message) .. "|r")
end

function QbUI:BindOption(def, key)
    local function get()
        return def.settings[key]
    end

    local function set(_, value)
        def.settings[key] = value
        self:ApplyModule(def)
    end

    return get, set
end

function QbUI:Option(def, key, option)
    option.get, option.set = self:BindOption(def, key)
    return option
end

function ns.Bind(def, key)
    return def.core:BindOption(def, key)
end

function ns.Option(def, key, option)
    return def.core:Option(def, key, option)
end
