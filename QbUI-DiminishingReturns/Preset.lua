-- Fixed DiminishingReturns preset taken from the active Qb WTF profile
-- ("Qb - Reborn").
-- Snapshot source: WTF\Account\QBIFRE\SavedVariables\DiminishingReturns.lua
-- Snapshot date: 2026-10-24

QbUIDiminishingReturnsPresetDB = {
    profile = {
        categories = {
            ctrlstun = true,
            fear = true,
            disorient = true,
            ctrlroot = true,
            rndroot = true,
            silence = true,
            dragonbreath = true,
        },
        icons = {
            taunt = "Interface\\Icons\\Spell_Nature_Reincarnation",
            horror = "Interface\\Icons\\Spell_Shadow_DeathCoil",
            rndstun = "Interface\\Icons\\Spell_Fire_MeteorStorm",
            ctrlroot = "Interface\\Icons\\Spell_Frost_FrostNova",
            disarm = "Interface\\Icons\\Ability_Warrior_Disarm",
            rndroot = "Interface\\Icons\\Spell_Frost_FrostArmor",
            disorient = "Interface\\Icons\\Spell_Nature_Polymorph",
            cheapshot = "Interface\\Icons\\Ability_CheapShot",
            silence = "Interface\\Icons\\Spell_Frost_IceShock",
            ctrlstun = "Interface\\Icons\\Ability_Mage_DeepFreeze",
            fear = "Interface\\Icons\\Spell_Shadow_PsychicScream",
        },
        bigTimer = true,
        friendly = false,
        learnCategories = false,
        resetDelay = 18,
        pveMode = false,
        soundAtReset = false,
        immunityOnly = false,
    },
    namespaces = {
        Blizzard = {
            player = { enabled = false },
            target = { enabled = false },
            focus = { enabled = false },
            party = { enabled = false },
        },
        Blizzard_ArenaUI = {
            enabled = false,
        },
        sArena = {
            enabled = true,
            iconSize = 28,
            spacing = 2,
            direction = "RIGHT",
            anchorPoint = "LEFT",
            relPoint = "RIGHT",
            xOffset = 32,
            yOffset = 0,
        },
    },
}
