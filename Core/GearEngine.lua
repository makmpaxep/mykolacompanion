-- Core\GearEngine.lua: Dual-Spec Best-Owned Gear Evaluator (Active Spec vs Off-Spec + Future + Bank Upgrades)
local _, ns = ...

local CLASS_TREE_TO_SPEC = {
    PRIEST  = { [1] = "PRIEST_HOLY",    [2] = "PRIEST_HOLY",     [3] = "PRIEST_SHADOW" },
    WARRIOR = { [1] = "WARRIOR_ARMS",   [2] = "WARRIOR_FURY",    [3] = "WARRIOR_TANK" },
    PALADIN = { [1] = "PALADIN_HOLY",   [2] = "PALADIN_TANK",    [3] = "PALADIN_RET" },
    HUNTER  = { [1] = "HUNTER_PVE",     [2] = "HUNTER_PVE",      [3] = "HUNTER_PVE" },
    ROGUE   = { [1] = "ROGUE_ASSASSIN", [2] = "ROGUE_COMBAT",    [3] = "ROGUE_COMBAT" },
    SHAMAN  = { [1] = "SHAMAN_ELE",     [2] = "SHAMAN_ENH",      [3] = "SHAMAN_RESTO" },
    MAGE    = { [1] = "MAGE_ARCANE",    [2] = "MAGE_FIRE",       [3] = "MAGE_FROST" },
    WARLOCK = { [1] = "WARLOCK_PVE",    [2] = "WARLOCK_PVE",     [3] = "WARLOCK_PVE" },
    DRUID   = { [1] = "DRUID_BALANCE",  [2] = "DRUID_FERAL",     [3] = "DRUID_RESTO" },
}

local CLASS_DEFAULT_LEVEL_SPEC = {
    PRIEST  = "PRIEST_SHADOW",
    WARRIOR = "WARRIOR_ARMS",
    PALADIN = "PALADIN_RET",
    HUNTER  = "HUNTER_PVE",
    ROGUE   = "ROGUE_COMBAT",
    SHAMAN  = "SHAMAN_ENH",
    MAGE    = "MAGE_FROST",
    WARLOCK = "WARLOCK_PVE",
    DRUID   = "DRUID_FERAL",
}

local DRUID_BEAR_NODES = { 104940, 104942, 104944, 104954, 104956 }
local DRUID_CAT_NODES  = { 104945, 104951, 113563 }

local DUAL_WIELD_SPECS = {
    WARRIOR_FURY   = true,
    ROGUE_COMBAT   = true,
    ROGUE_ASSASSIN = true,
    HUNTER_PVE     = true,
}

local TANK_SPECS = {
    WARRIOR_TANK = true,
    PALADIN_TANK = true,
    DRUID_TANK   = true,
}

local EQUIP_SLOTS_ALL = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local EQUIPLOC_TO_SLOT = {
    INVTYPE_HEAD           = "HEAD",
    INVTYPE_NECK           = "NECK",
    INVTYPE_SHOULDER       = "SHOULDER",
    INVTYPE_CLOAK          = "BACK",
    INVTYPE_CHEST          = "CHEST",
    INVTYPE_ROBE           = "CHEST",
    INVTYPE_WRIST          = "WRIST",
    INVTYPE_HAND           = "HANDS",
    INVTYPE_WAIST          = "WAIST",
    INVTYPE_LEGS           = "LEGS",
    INVTYPE_FEET           = "FEET",
    INVTYPE_FINGER         = "FINGER",
    INVTYPE_TRINKET        = "TRINKET",
    INVTYPE_RANGED         = "RANGED",
    INVTYPE_RANGEDRIGHT    = "RANGED",
    INVTYPE_THROWN         = "RANGED",
    INVTYPE_RELIC          = "RANGED",
    INVTYPE_2HWEAPON       = "TWOHAND",
    INVTYPE_WEAPONMAINHAND = "MAINHAND",
    INVTYPE_WEAPONOFFHAND  = "OFFHAND",
    INVTYPE_HOLDABLE       = "OFFHAND",
    INVTYPE_SHIELD         = "OFFHAND",
    INVTYPE_WEAPON         = "ONEHAND",
}

-- Weapon subClassID proficiency by classFile (0=1HAxe,1=2HAxe,2=Bow,3=Gun,4=1HMace,5=2HMace,6=Polearm,7=1HSword,8=2HSword,10=Staff,13=Fist,14=Misc,15=Dagger,16=Thrown,18=Crossbow,19=Wand)
local CLASS_WEAPONS = {
    PRIEST  = { [4]=true, [10]=true, [14]=true, [15]=true, [19]=true },
    MAGE    = { [7]=true, [10]=true, [14]=true, [15]=true, [19]=true },
    WARLOCK = { [7]=true, [10]=true, [14]=true, [15]=true, [19]=true },
    ROGUE   = { [2]=true, [3]=true, [4]=true, [7]=true, [13]=true, [14]=true, [15]=true, [16]=true, [18]=true },
    DRUID   = { [4]=true, [5]=true, [6]=true, [10]=true, [13]=true, [14]=true, [15]=true },
    SHAMAN  = { [0]=true, [1]=true, [4]=true, [5]=true, [10]=true, [13]=true, [14]=true, [15]=true },
    HUNTER  = { [0]=true, [1]=true, [2]=true, [3]=true, [6]=true, [7]=true, [8]=true, [10]=true, [13]=true, [14]=true, [15]=true, [18]=true },
    PALADIN = { [0]=true, [1]=true, [4]=true, [5]=true, [6]=true, [7]=true, [8]=true, [14]=true },
    WARRIOR = { [0]=true, [1]=true, [2]=true, [3]=true, [4]=true, [5]=true, [6]=true, [7]=true, [8]=true, [10]=true, [13]=true, [14]=true, [15]=true, [16]=true, [18]=true },
}

local CLASS_RELIC_SUB = {
    PALADIN = 7, -- Libram
    DRUID   = 8, -- Idol
    SHAMAN  = 9, -- Totem
}

-- Stat weights per specKey (matching Classic/Forever 16001 scaling; % ratings on percentage basis)
local GEAR_WEIGHTS = {
    PRIEST_SHADOW  = { sp=1.00, shadow=1.00, spell_hit=12.0, spell_crit=9.0, spell_haste=7.5, int=0.35, spi=0.22, sta=0.14, mp5=0.55, mana=0.025, armor=0.002, spell_pen=0.18 },
    PRIEST_HOLY    = { heal=1.00, holy=0.25, mp5=2.00, spi=0.75, int=0.65, spell_crit=7.5, spell_haste=7.0, sta=0.12, mana=0.035, armor=0.002 },
    WARRIOR_ARMS   = { mdps=1.40, str=2.20, agi=1.40, ap=1.00, hit=22.0, crit=20.0, haste=14.0, exp=18.0, arp=0.90, sta=0.20, armor=0.004 },
    WARRIOR_FURY   = { mdps=1.55, str=2.20, agi=1.50, ap=1.00, hit=25.0, crit=22.0, haste=15.0, exp=19.0, arp=0.95, sta=0.18, armor=0.003 },
    WARRIOR_TANK   = { sta=1.80, armor=0.12, def=2.20, dodge=14.0, parry=14.0, block=10.0, blockv=0.45, str=0.95, agi=1.10, ap=0.45, hit=11.0, crit=8.0, exp=12.0, mdps=0.55, hp=0.14 },
    PALADIN_RET    = { mdps=1.35, str=2.15, agi=1.35, ap=1.00, hit=20.0, crit=19.0, haste=13.0, exp=16.0, sp=0.45, holy=0.55, int=0.35, mp5=0.45, sta=0.18, armor=0.004 },
    PALADIN_HOLY   = { heal=1.00, holy=0.20, int=0.82, mp5=1.90, spi=0.32, spell_crit=9.0, spell_haste=7.0, sta=0.12, mana=0.038, armor=0.002 },
    PALADIN_TANK   = { sta=1.65, armor=0.11, def=2.00, dodge=13.0, parry=13.0, block=10.5, blockv=0.45, sp=0.65, holy=0.70, int=0.45, mp5=0.80, str=0.75, agi=0.85, hit=9.0, spell_hit=7.0, mdps=0.45, hp=0.13 },
    HUNTER_PVE     = { rdps=2.60, agi=2.30, rap=1.00, hit=24.0, crit=21.0, haste=14.0, arp=0.90, int=0.35, mp5=0.65, sta=0.15, armor=0.002, mdps=0.02 },
    ROGUE_COMBAT   = { mdps=1.50, agi=2.10, str=1.10, ap=1.00, hit=24.0, crit=20.0, haste=15.0, exp=20.0, arp=0.95, sta=0.15, armor=0.002 },
    ROGUE_ASSASSIN = { mdps=1.45, agi=2.10, str=1.05, ap=1.00, hit=24.0, crit=21.0, haste=14.0, exp=19.0, arp=0.90, sta=0.15, armor=0.002 },
    SHAMAN_ELE     = { sp=1.00, nature=0.90, fire=0.55, spell_hit=13.0, spell_crit=10.5, spell_haste=8.0, int=0.55, mp5=1.10, spi=0.25, sta=0.14, armor=0.003 },
    SHAMAN_ENH     = { mdps=1.35, str=2.05, agi=1.45, ap=1.00, hit=21.0, crit=19.0, haste=13.0, exp=16.0, sp=0.40, int=0.35, mp5=0.55, sta=0.25, armor=0.015 },
    SHAMAN_RESTO   = { heal=1.00, mp5=2.10, int=0.70, spi=0.45, spell_crit=8.0, spell_haste=7.5, sta=0.12, mana=0.035, armor=0.003 },
    MAGE_FROST     = { sp=1.00, frost=0.98, spell_hit=13.5, spell_crit=10.0, spell_haste=8.0, int=0.45, spi=0.20, sta=0.14, mp5=0.55, mana=0.025, armor=0.002 },
    MAGE_ARCANE    = { sp=1.00, arcane=0.95, spell_hit=13.0, spell_crit=9.5, spell_haste=8.5, int=0.65, spi=0.35, sta=0.14, mp5=0.80, mana=0.035, armor=0.002 },
    MAGE_FIRE      = { sp=1.00, fire=0.98, spell_hit=13.0, spell_crit=11.5, spell_haste=8.0, int=0.45, spi=0.20, sta=0.14, mp5=0.55, mana=0.025, armor=0.002 },
    WARLOCK_PVE    = { sp=1.00, shadow=0.96, fire=0.75, spell_hit=13.5, spell_crit=10.0, spell_haste=8.0, int=0.38, spi=0.18, sta=0.22, mp5=0.45, mana=0.022, armor=0.002 },
    DRUID_FERAL    = { fap=1.00, str=2.05, agi=1.95, ap=0.95, hit=22.0, crit=20.0, haste=13.0, exp=17.0, arp=0.85, sta=0.25, armor=0.012, mdps=0.02 },
    DRUID_TANK     = { sta=1.80, armor=0.15, def=2.00, dodge=14.5, agi=1.55, str=1.10, fap=0.55, ap=0.50, hit=10.0, crit=7.5, exp=11.0, hp=0.14, mdps=0.01 },
    DRUID_BALANCE  = { sp=1.00, arcane=0.92, nature=0.85, spell_hit=13.0, spell_crit=10.0, spell_haste=8.0, int=0.55, spi=0.35, mp5=1.00, sta=0.14, armor=0.003 },
    DRUID_RESTO    = { heal=1.00, mp5=1.90, spi=0.75, int=0.65, spell_crit=7.0, spell_haste=7.5, sta=0.12, mana=0.035, armor=0.003 },
}

local API_STAT_MAP = {
    ITEM_MOD_STRENGTH_SHORT            = "str",
    ITEM_MOD_AGILITY_SHORT             = "agi",
    ITEM_MOD_STAMINA_SHORT             = "sta",
    ITEM_MOD_INTELLECT_SHORT           = "int",
    ITEM_MOD_SPIRIT_SHORT              = "spi",
    ITEM_MOD_HEALTH_SHORT              = "hp",
    ITEM_MOD_MANA_SHORT                = "mana",
    RESISTANCE0_NAME                   = "armor",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT   = "dps",
    ITEM_MOD_SPELL_POWER_SHORT         = "sp",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT   = "sp",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT  = "heal",
    ITEM_MOD_ATTACK_POWER_SHORT        = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT  = "fap",
    ITEM_MOD_MANA_REGENERATION_SHORT   = "mp5",
    ITEM_MOD_HIT_RATING_SHORT          = "hit",
    ITEM_MOD_CRIT_RATING_SHORT         = "crit",
    ITEM_MOD_HASTE_RATING_SHORT        = "haste",
    ITEM_MOD_HIT_SPELL_RATING_SHORT    = "spell_hit",
    ITEM_MOD_CRIT_SPELL_RATING_SHORT   = "spell_crit",
    ITEM_MOD_HASTE_SPELL_RATING_SHORT  = "spell_haste",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def",
    ITEM_MOD_DODGE_RATING_SHORT        = "dodge",
    ITEM_MOD_PARRY_RATING_SHORT        = "parry",
    ITEM_MOD_BLOCK_RATING_SHORT        = "block",
    ITEM_MOD_BLOCK_VALUE_SHORT         = "blockv",
    ITEM_MOD_EXPERTISE_RATING_SHORT    = "exp",
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "arp",
    ITEM_MOD_SPELL_PENETRATION_SHORT   = "spell_pen",
}

local statCache    = {}
local evalSnap     = nil
local scanTip      = nil
local pendingRetry = false
local retryCount   = 0
local retryTimer   = nil

function ns.InvalidateGearEvalCache(clearStats)
    evalSnap = nil
    retryCount = 0
    if clearStats then
        statCache = {}
    end
end

local function CountConfigTreePoints(configID, classFile)
    local treeDef = ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[classFile]
    local CT = rawget(_G, "C_Traits")
    if not (treeDef and type(treeDef.trees) == "table" and type(CT) == "table" and type(configID) == "number" and configID > 0 and type(CT.GetNodeInfo) == "function") then
        return nil, nil
    end
    local pts = { 0, 0, 0 }
    local byNode = {}
    local total = 0
    for idx = 1, 3 do
        for _, nodeID in ipairs(treeDef.trees[idx] or {}) do
            local okN, info = pcall(CT.GetNodeInfo, configID, nodeID)
            if okN and type(info) == "table" and info.isVisible ~= false then
                local rk = tonumber(info.currentRank) or tonumber(info.activeRank) or tonumber(info.ranksPurchased) or 0
                if rk > 0 then
                    pts[idx] = pts[idx] + rk
                    byNode[nodeID] = rk
                    total = total + rk
                end
            end
        end
    end
    if total > 0 then
        return pts, byNode, total
    end
    return nil, nil, 0
end

local function ResolveSpecFromTreePoints(classFile, pts, byNode)
    local map = CLASS_TREE_TO_SPEC[classFile]
    if not (map and pts) then return nil end
    local bestIdx, bestPts = 1, -1
    for i = 1, 3 do
        local p = pts[i] or 0
        if p > bestPts then
            bestPts = p
            bestIdx = i
        end
    end
    if bestPts <= 0 then return nil end
    if classFile == "DRUID" and bestIdx == 2 and type(byNode) == "table" then
        local bear, cat = 0, 0
        for _, nid in ipairs(DRUID_BEAR_NODES) do bear = bear + (byNode[nid] or 0) end
        for _, nid in ipairs(DRUID_CAT_NODES) do cat = cat + (byNode[nid] or 0) end
        if bear > cat then
            return "DRUID_TANK"
        end
        return "DRUID_FERAL"
    end
    return map[bestIdx]
end

local function CountSpecGroups()
    if type(GetNumTalentGroups) == "function" then
        local ok, n = pcall(GetNumTalentGroups)
        if ok and type(n) == "number" and n >= 1 then return n end
    end
    local CS = rawget(_G, "C_SpecializationInfo")
    if type(CS) == "table" and type(CS.GetNumSpecGroups) == "function" then
        local ok, n = pcall(CS.GetNumSpecGroups)
        if ok and type(n) == "number" and n >= 1 then return n end
    end
    return nil
end

function ns.GetGearActiveAndOffSpecs()
    local classFile = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
    local activeGrp = ns.GetActiveSpecIndex and ns.GetActiveSpecIndex() or 1
    local activeCfg = ns.GetActiveConfigIDForSpec and ns.GetActiveConfigIDForSpec()

    local activeSpec = nil
    local aPts, aNodes = CountConfigTreePoints(activeCfg, classFile)
    if aPts then
        activeSpec = ResolveSpecFromTreePoints(classFile, aPts, aNodes)
    end
    if not activeSpec then
        local saved = MykolaCharacterData and MykolaCharacterData.talents and MykolaCharacterData.talents.tabs
        if type(saved) == "table" and #saved >= 3 then
            local pts = {
                tonumber(saved[1] and saved[1].points) or 0,
                tonumber(saved[2] and saved[2].points) or 0,
                tonumber(saved[3] and saved[3].points) or 0,
            }
            activeSpec = ResolveSpecFromTreePoints(classFile, pts, nil)
        end
    end
    if not activeSpec then
        activeSpec = CLASS_DEFAULT_LEVEL_SPEC[classFile] or "PRIEST_SHADOW"
    end

    local settings = ns.EnsureSettings and ns.EnsureSettings() or {}
    local pref = settings.gearOffSpec or "AUTO"
    local offSpec = nil

    if pref == "OFF" then
        offSpec = nil
    elseif pref ~= "AUTO" then
        local info = ns.GetBisSpecInfo and ns.GetBisSpecInfo(pref)
        if info and info.classFile == classFile and pref ~= activeSpec then
            offSpec = pref
        end
    end

    if pref == "AUTO" then
        local numGroups = CountSpecGroups()
        if numGroups == nil or numGroups >= 2 then
            local otherGrp = (activeGrp == 1) and 2 or 1
            local CS = rawget(_G, "C_SpecializationInfo")
            local otherCfg = nil
            if type(CS) == "table" and type(CS.GetCombatConfigIDForSpecGroup) == "function" then
                local okC, cid = pcall(CS.GetCombatConfigIDForSpecGroup, otherGrp)
                if okC and type(cid) == "number" and cid > 0 then
                    otherCfg = cid
                end
            end
            if otherCfg and otherCfg ~= activeCfg then
                local oPts, oNodes, oTotal = CountConfigTreePoints(otherCfg, classFile)
                if oPts and (oTotal or 0) > 0 then
                    local cand = ResolveSpecFromTreePoints(classFile, oPts, oNodes)
                    if cand and cand ~= activeSpec then
                        offSpec = cand
                    end
                end
            end
        end
    end

    return activeSpec, offSpec, classFile
end

function ns.GetGearSpecOptionsForPlayer()
    local classFile = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
    local out = { "AUTO", "OFF" }
    local list = ns.GetBisSpecsForClass and ns.GetBisSpecsForClass(classFile) or {}
    for _, sp in ipairs(list) do
        table.insert(out, sp.key)
    end
    return out
end

local function IsClassAllowedForArmor(classFile, specKey, slotKey, subClassID, playerLevel)
    if slotKey == "NECK" or slotKey == "FINGER" or slotKey == "TRINKET" or slotKey == "BACK" then
        return true, false
    end
    if subClassID == 6 then -- Shield
        local ok = (classFile == "WARRIOR" or classFile == "PALADIN" or classFile == "SHAMAN")
        return ok, false
    end
    if slotKey == "OFFHAND" then
        return (subClassID == 0 or subClassID == 1 or subClassID == 6), false
    end
    if slotKey == "RANGED" then
        local reqRelic = CLASS_RELIC_SUB[classFile]
        if reqRelic and (subClassID == 7 or subClassID == 8 or subClassID == 9) then
            return subClassID == reqRelic, false
        end
        return true, false
    end
    if subClassID == 0 then
        return true, false
    end

    if classFile == "PRIEST" or classFile == "MAGE" or classFile == "WARLOCK" then
        return subClassID == 1, false
    elseif classFile == "ROGUE" then
        return subClassID == 2, false
    elseif classFile == "DRUID" then
        if specKey == "DRUID_BALANCE" or specKey == "DRUID_RESTO" then
            return (subClassID == 1 or subClassID == 2), false
        end
        return subClassID == 2, false
    elseif classFile == "HUNTER" then
        if subClassID == 3 then
            return true, (playerLevel < 40)
        end
        return subClassID == 2, false
    elseif classFile == "SHAMAN" then
        if subClassID == 3 then
            return true, (playerLevel < 40)
        end
        if specKey == "SHAMAN_ELE" or specKey == "SHAMAN_RESTO" then
            return (subClassID == 1 or subClassID == 2 or subClassID == 3), false
        end
        return subClassID == 2, false
    elseif classFile == "PALADIN" then
        if subClassID == 4 then
            return true, (playerLevel < 40)
        end
        if specKey == "PALADIN_HOLY" then
            return (subClassID >= 1 and subClassID <= 4), false
        end
        if specKey == "PALADIN_RET" then
            return (subClassID == 2 or subClassID == 3 or subClassID == 4), false
        end
        return (subClassID == 3 or subClassID == 4), false
    elseif classFile == "WARRIOR" then
        if subClassID == 4 then
            return true, (playerLevel < 40)
        end
        if specKey == "WARRIOR_ARMS" or specKey == "WARRIOR_FURY" then
            return (subClassID == 2 or subClassID == 3 or subClassID == 4), false
        end
        return (subClassID == 3 or subClassID == 4), false
    end
    return false, false
end

local function IsEligibleForSpec(item, classFile, specKey, playerLevel)
    if not (item and specKey) then return false, false end
    if item.classReq and not item.classReq[classFile] then
        return false, false
    end
    local armorFuture = false
    if item.classID == 2 then
        local wmap = CLASS_WEAPONS[classFile]
        if not (wmap and wmap[item.subClassID]) then
            return false, false
        end
        if item.slotKey == "RANGED" and item.subClassID == 19 then
            if not (classFile == "PRIEST" or classFile == "MAGE" or classFile == "WARLOCK") then
                return false, false
            end
        end
    elseif item.classID == 4 then
        local ok, aFut = IsClassAllowedForArmor(classFile, specKey, item.slotKey, item.subClassID, playerLevel)
        if not ok then return false, false end
        armorFuture = aFut
    else
        return false, false
    end
    if item.equipLoc == "INVTYPE_SHIELD" and (specKey == "PRIEST_SHADOW" or specKey == "PRIEST_HOLY") then
        return false, false
    end
    local isFut = armorFuture or ((item.reqLevel or 0) > playerLevel)
    return true, isFut
end

local function FetchTooltipLines(itemLink)
    local lines = {}
    local CTI = rawget(_G, "C_TooltipInfo")
    local TU = rawget(_G, "TooltipUtil")
    if CTI and type(CTI.GetHyperlink) == "function" then
        local ok, data = pcall(CTI.GetHyperlink, itemLink)
        if ok and type(data) == "table" then
            if TU and type(TU.SurfaceArgs) == "function" then
                pcall(TU.SurfaceArgs, data)
            end
            if type(data.lines) == "table" then
                for _, ln in ipairs(data.lines) do
                    if TU and type(TU.SurfaceArgs) == "function" then
                        pcall(TU.SurfaceArgs, ln)
                    end
                    local l = type(ln.leftText) == "string" and ln.leftText or ""
                    local r = type(ln.rightText) == "string" and ln.rightText or ""
                    if l ~= "" or r ~= "" then
                        table.insert(lines, { l, r })
                    end
                end
                if #lines > 0 then
                    return lines
                end
            end
        end
    end
    if not scanTip and CreateFrame then
        scanTip = CreateFrame("GameTooltip", "MykolaGearScanTip", nil, "GameTooltipTemplate")
        if scanTip and scanTip.SetOwner then
            scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
        end
    end
    if scanTip and scanTip.SetHyperlink then
        scanTip:ClearLines()
        local ok = pcall(scanTip.SetHyperlink, scanTip, itemLink)
        if ok then
            local num = scanTip.NumLines and scanTip:NumLines() or 0
            for i = 1, num do
                local lf = rawget(_G, "MykolaGearScanTipTextLeft" .. i)
                local rf = rawget(_G, "MykolaGearScanTipTextRight" .. i)
                local l = (lf and lf.GetText and lf:GetText()) or ""
                local r = (rf and rf.GetText and rf:GetText()) or ""
                if l ~= "" or r ~= "" then
                    table.insert(lines, { l, r })
                end
            end
        end
    end
    return lines
end

local function AddNumStat(st, key, val)
    val = tonumber(val) or 0
    if val > (st[key] or 0) then
        st[key] = val
    end
end

local function MatchAnyClassToken(l, classFile)
    if not classFile then return true end
    local seen = {}
    local function Check(nm)
        if type(nm) == "string" and nm ~= "" then
            local low = ns.Utf8Lower(nm)
            if not seen[low] and l:find(low, 1, true) then
                return true
            end
            seen[low] = true
        end
        return false
    end
    if UnitClass then
        local c1 = select(1, UnitClass("player"))
        if Check(c1) then return true end
    end
    local mTbl = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    local fTbl = rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE")
    if Check(mTbl and mTbl[classFile]) or Check(fTbl and fTbl[classFile]) then
        return true
    end
    if Check(classFile) then return true end
    return false
end

local function ParseTooltipSupplementalStats(lines, st, classFile)
    local classReq = nil
    local inSetBlock = false
    for idx, pair in ipairs(lines or {}) do
        local raw = pair[1] or ""
        local rraw = pair[2] or ""
        if idx > 1 and raw ~= "" then
            local l = ns.Utf8Lower(raw)
            local r = ns.Utf8Lower(rraw)

            if l:find("%(%d+/%d+%)") or l:find("^комплект:") or l:find("^set:") then
                inSetBlock = true
            end

            if l:find("класс:", 1, true) or l:find("классы:", 1, true) or l:find("classes:", 1, true) or l:find("class:", 1, true) then
                if MatchAnyClassToken(l, classFile) then
                    classReq = { [classFile] = true }
                else
                    classReq = {}
                end
            elseif not inSetBlock then
                local isUseLine = l:find("^использование:") or l:find("^используется:") or l:find("^use:")
                local isEquipOrBase = not isUseLine
                if isEquipOrBase then
                    local dps = (r .. " " .. l):match("([%d%.]+)%s*ед%.%s*урона в секунду")
                        or (r .. " " .. l):match("%(([%d%.]+)%s*damage per second%)")
                    if dps then AddNumStat(st, "dps", dps) end

                    local arm = l:match("броня:%s*(%d+)") or l:match("(%d+)%s*armor$") or l:match("%+(%d+)%s*к броне")
                    if arm then AddNumStat(st, "armor", arm) end

                    local isResist = l:find("устойчивост", 1, true) or l:find("сопротивлен", 1, true) or l:find("resist", 1, true)

                    -- Dual Healing + 1/3 Spell Damage (must run BEFORE equal/single patterns)
                    local dualH, dualS = l:match("исцеление[^%d]*(%d+)%s*ед%.,.-урон[^%d]*(%d+)%s*ед")
                    if not dualH then
                        dualH, dualS = l:match("healing done by up to%s*(%d+)%s*and damage done by up to%s*(%d+)")
                    end
                    if dualH and dualS then
                        AddNumStat(st, "heal", dualH)
                        AddNumStat(st, "sp", dualS)
                    elseif not isResist then
                        -- School-specific Spell Damage (no UTF-8 character classes!)
                        local matchedSchool = false
                        local sv
                        if l:find("темной магии", 1, true) or l:find("тёмной магии", 1, true) or l:find("shadow spell", 1, true) or l:find("shadow damage", 1, true) then
                            sv = l:match("(%d+)")
                            if sv then AddNumStat(st, "shadow", sv); matchedSchool = true end
                        elseif l:find("заклинаний огня", 1, true) or l:find("эффектами огня", 1, true) or l:find("урона от огня", 1, true) or l:find("урону от огня", 1, true) or l:find("магии огня", 1, true) or l:find("fire spell", 1, true) or l:find("fire damage", 1, true) then
                            sv = l:match("(%d+)")
                            if sv then AddNumStat(st, "fire", sv); matchedSchool = true end
                        elseif l:find("магии льда", 1, true) or l:find("урона от льда", 1, true) or l:find("урону от льда", 1, true) or l:find("эффектами льда", 1, true) or l:find("frost spell", 1, true) or l:find("frost damage", 1, true) then
                            sv = l:match("(%d+)")
                            if sv then AddNumStat(st, "frost", sv); matchedSchool = true end
                        elseif l:find("тайной магии", 1, true) or l:find("arcane spell", 1, true) or l:find("arcane damage", 1, true) then
                            sv = l:match("(%d+)")
                            if sv then AddNumStat(st, "arcane", sv); matchedSchool = true end
                        elseif l:find("сил природы", 1, true) or l:find("силами природы", 1, true) or l:find("nature spell", 1, true) or l:find("nature damage", 1, true) then
                            sv = l:match("(%d+)")
                            if sv then AddNumStat(st, "nature", sv); matchedSchool = true end
                        elseif l:find("светлой магии", 1, true) or l:find("магии света", 1, true) or l:find("holy spell", 1, true) or l:find("holy damage", 1, true) then
                            sv = l:match("(%d+)")
                            if sv then AddNumStat(st, "holy", sv); matchedSchool = true end
                        end

                        if not matchedSchool then
                            -- Equal Spell Damage & Healing vs Pure Spell Damage vs Pure Healing
                            local hasDmgPhrase = l:find("урон", 1, true) or l:find("силе заклинаний", 1, true) or l:find("damage", 1, true) or l:find("spell power", 1, true)
                            local hasHealPhrase = l:find("исцел", 1, true) or l:find("целительн", 1, true) or l:find("лечен", 1, true) or l:find("healing", 1, true)
                            local val = l:match("максимум на%s*(%d+)") or l:match("более чем на%s*(%d+)") or l:match("by up to%s*(%d+)") or l:match("на%s*(%d+)") or l:match("%+(%d+)")
                            if val then
                                if hasDmgPhrase and hasHealPhrase then
                                    AddNumStat(st, "sp", val)
                                    AddNumStat(st, "heal", val)
                                elseif hasDmgPhrase and (l:find("заклинан", 1, true) or l:find("магическ", 1, true) or l:find("magical spell", 1, true) or l:find("spell power", 1, true)) then
                                    AddNumStat(st, "sp", val)
                                elseif hasHealPhrase then
                                    AddNumStat(st, "heal", val)
                                end
                            end
                        end
                    end

                    local mp5v = l:match("восстанавливает%s*(%d+)%s*ед%.%s*ман")
                        or l:match("восполнени[ея]%s*(%d+)%s*ед%.%s*ман")
                        or l:match("восполняет%s*(%d+)%s*ед%.%s*ман")
                        or l:match("(%d+)%s*ед%.%s*ман[^%d]*5")
                        or l:match("(%d+)%s*mana per 5")
                        or l:match("(%d+)%s*mp5")
                    if mp5v then AddNumStat(st, "mp5", mp5v) end

                    -- Crit / Hit / Haste (supports Forever combined "атак и заклинаний" + spell-only + melee-only)
                    if l:find("критическ", 1, true) or l:find("critical", 1, true) then
                        local pct = l:match("(%d+)%%")
                        if pct then
                            if l:find("атак и заклинан", 1, true) or l:find("критического удара на", 1, true) then
                                AddNumStat(st, "crit", pct)
                                AddNumStat(st, "spell_crit", pct)
                            elseif l:find("заклинан", 1, true) or l:find("spell", 1, true) then
                                AddNumStat(st, "spell_crit", pct)
                            else
                                AddNumStat(st, "crit", pct)
                            end
                        end
                    end

                    if l:find("попадан", 1, true) or l:find("меткост", 1, true) or l:find("to hit", 1, true) or l:find("hit rating", 1, true) then
                        local pct = l:match("(%d+)%%")
                        if pct then
                            if l:find("атак и заклинан", 1, true) or l:find("попадания на", 1, true) then
                                AddNumStat(st, "hit", pct)
                                AddNumStat(st, "spell_hit", pct)
                            elseif l:find("заклинан", 1, true) or l:find("spell", 1, true) then
                                AddNumStat(st, "spell_hit", pct)
                            else
                                AddNumStat(st, "hit", pct)
                            end
                        end
                    end

                    if l:find("скорост", 1, true) or l:find("haste", 1, true) then
                        local pct = l:match("(%d+)%%")
                        if pct then
                            if l:find("атаки и применен", 1, true) then
                                AddNumStat(st, "haste", pct)
                                AddNumStat(st, "spell_haste", pct)
                            elseif l:find("применения заклинаний", 1, true) or l:find("заклинан", 1, true) or l:find("spell haste", 1, true) then
                                AddNumStat(st, "spell_haste", pct)
                            elseif l:find("атаки", 1, true) or l:find("haste", 1, true) then
                                AddNumStat(st, "haste", pct)
                            end
                        end
                    end

                    -- AP / RAP / Feral AP / Def / Dodge / Parry / Block
                    if l:find("облике кошки", 1, true) or l:find("attack power in cat", 1, true) then
                        local apv = l:match("на%s*(%d+)") or l:match("by%s*(%d+)")
                        if apv then AddNumStat(st, "fap", apv) end
                    elseif (l:find("дальнего боя", 1, true) and l:find("атаки", 1, true)) or l:find("дальнем бою", 1, true) or l:find("ranged attack power", 1, true) then
                        local apv = l:match("(%d+)")
                        if apv then AddNumStat(st, "rap", apv) end
                    elseif l:find("силе атаки", 1, true) or l:find("силу атаки", 1, true) or l:find("attack power", 1, true) then
                        local apv = l:match("(%d+)")
                        if apv then AddNumStat(st, "ap", apv) end
                    end

                    if l:find("защиту на", 1, true) or l:find("рейтинг защиты", 1, true) or l:find("рейтинга защиты", 1, true) or l:find("defense", 1, true) then
                        local dv = l:match("(%d+)")
                        if dv and tonumber(dv) and tonumber(dv) <= 200 then AddNumStat(st, "def", dv) end
                    end
                    if l:find("уклонен", 1, true) or l:find("dodge", 1, true) then
                        local pct = l:match("(%d+)%%")
                        if pct then AddNumStat(st, "dodge", pct) end
                    end
                    if l:find("парирован", 1, true) or l:find("parry", 1, true) then
                        local pct = l:match("(%d+)%%")
                        if pct then AddNumStat(st, "parry", pct) end
                    end
                    if l:find("блокирован", 1, true) or l:find("блока", 1, true) or l:find("block", 1, true) then
                        local pct = l:match("(%d+)%%")
                        if pct then AddNumStat(st, "block", pct) end
                    end

                    -- Base stats fallback if GetItemStats didn't populate them (ignore enchants)
                    if not l:find("^чары:") and not l:find("^enchanted:") and not l:find("если на персонаже:", 1, true) and not l:find("^equip:") then
                        local bv = l:match("^%+(%d+)%s+к интеллекту$") or l:match("^%+(%d+)%s+intellect$")
                        if bv and (st.int or 0) == 0 then st.int = tonumber(bv) or 0 end
                        bv = l:match("^%+(%d+)%s+к духу$") or l:match("^%+(%d+)%s+spirit$")
                        if bv and (st.spi or 0) == 0 then st.spi = tonumber(bv) or 0 end
                        bv = l:match("^%+(%d+)%s+к выносливости$") or l:match("^%+(%d+)%s+stamina$")
                        if bv and (st.sta or 0) == 0 then st.sta = tonumber(bv) or 0 end
                        bv = l:match("^%+(%d+)%s+к силе$") or l:match("^%+(%d+)%s+strength$")
                        if bv and (st.str or 0) == 0 then st.str = tonumber(bv) or 0 end
                        bv = l:match("^%+(%d+)%s+к ловкости$") or l:match("^%+(%d+)%s+agility$")
                        if bv and (st.agi or 0) == 0 then st.agi = tonumber(bv) or 0 end
                    end
                end
            end
        end
    end
    return classReq
end

local function IsPendingTooltip(lines)
    if type(lines) ~= "table" or #lines < 2 then return true end
    for i = 1, math.min(2, #lines) do
        local l = ns.Utf8Lower(lines[i][1] or "")
        if l:find("получение сведен", 1, true) or l:find("retrieving item", 1, true) then
            return true
        end
    end
    return false
end

local function InspectItemLink(itemID, itemLink)
    local cacheKey = itemLink or ("id:" .. tostring(itemID))
    local cached = statCache[cacheKey]
    if cached ~= nil then
        return (cached ~= false) and cached or nil
    end

    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (getInfo and getInst) then return nil end

    local itemName, fullLink, quality, ilvl, minLevel, _, _, _, equipLoc, _, _, classID, subClassID = getInfo(itemLink or itemID)
    local gotFullInfo = (fullLink ~= nil)
    if not fullLink then
        local qid, _, _, instLoc, _, cid, scid = getInst(itemLink or itemID)
        if not qid then return nil end
        fullLink = itemLink
        classID, subClassID, equipLoc = cid, scid, instLoc
    end

    local slotKey = equipLoc and EQUIPLOC_TO_SLOT[equipLoc] or nil
    if not slotKey or (classID ~= 2 and classID ~= 4) then
        if gotFullInfo then
            statCache[cacheKey] = false
        end
        return nil
    end
    if quality and quality == 0 then
        statCache[cacheKey] = false
        return nil
    end

    local stats = {}
    local rawFn = (C_Item and C_Item.GetItemStats) or GetItemStats
    if rawFn and fullLink then
        local okS, tbl = pcall(rawFn, fullLink)
        if okS and type(tbl) == "table" then
            for k, v in pairs(tbl) do
                local sk = API_STAT_MAP[k]
                if sk and type(v) == "number" and v > 0 then
                    stats[sk] = math.max(stats[sk] or 0, v)
                    if k == "ITEM_MOD_SPELL_POWER_SHORT" then
                        stats.heal = math.max(stats.heal or 0, v)
                    end
                end
            end
        end
    end

    local lines = fullLink and FetchTooltipLines(fullLink) or nil
    local ready = gotFullInfo and (lines ~= nil) and (not IsPendingTooltip(lines))
    local classReq = nil
    if lines and #lines > 0 then
        local cf = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
        classReq = ParseTooltipSupplementalStats(lines, stats, cf)
    end
    if not ready then
        pendingRetry = true
    end

    local item = {
        id         = itemID or (tonumber(tostring(fullLink or ""):match("item:(%d+)")) or 0),
        name       = itemName or (tostring(fullLink or itemLink or ""):match("%[(.-)%]")),
        link       = fullLink or itemLink,
        quality    = quality or 1,
        ilvl       = ilvl or 1,
        reqLevel   = minLevel or 0,
        classID    = classID,
        subClassID = subClassID or 0,
        equipLoc   = equipLoc,
        slotKey    = slotKey,
        stats      = stats,
        classReq   = classReq,
    }
    if ready then
        statCache[cacheKey] = item
    end
    return item
end

local function ScoreItemForSpec(item, specKey)
    if not (item and specKey) then return 0 end
    local w = GEAR_WEIGHTS[specKey]
    if not w then return 0 end
    local st = item.stats or {}
    local rawScore = 0
    for k, weight in pairs(w) do
        local v = st[k]
        if k == "mdps" then
            v = (item.slotKey ~= "RANGED" and item.classID == 2) and st.dps or 0
        elseif k == "rdps" then
            v = (item.slotKey == "RANGED" and item.classID == 2) and st.dps or 0
        elseif k == "rap" then
            v = math.max(st.rap or 0, st.ap or 0)
        end
        if v and v > 0 then
            rawScore = rawScore + v * weight
        end
    end

    local bisBonus = 0
    local matches = ns.GetItemBisMatches and item.id and ns.GetItemBisMatches(item.id, nil, item.name or item.link)
    if matches then
        local bestRank, bestPhase, bestUid = 99, "P0", nil
        for _, m in ipairs(matches) do
            if m.specKey == specKey then
                local r = tonumber(m.rank) or 99
                if (m.phase == "P1" and bestPhase ~= "P1") or (m.phase == bestPhase and r < bestRank) then
                    bestRank = r
                    bestPhase = m.phase
                    bestUid = m.uid
                end
            end
        end
        if bestRank < 99 then
            local hasSuffix = bestUid and bestUid:find(":", 1, true)
            if (not hasSuffix) or rawScore > 0 then
                if item.slotKey == "TRINKET" then
                    bisBonus = (bestPhase == "P1")
                        and math.max(30, 140 - bestRank * 6)
                        or math.max(25, 95 - bestRank * 5)
                else
                    bisBonus = (bestPhase == "P1")
                        and math.max(0.5, 3.5 - bestRank * 0.5)
                        or math.max(0.5, 2.5 - bestRank * 0.4)
                end
            end
        end
    end

    local total = rawScore + bisBonus
    if total == 0 and (item.ilvl or 0) > 0 then
        total = (item.ilvl or 1) * 0.01
    end
    return total
end

local function BetterCandidate(a, b)
    if not b then return true end
    if math.abs(a.score - b.score) > 0.001 then
        return a.score > b.score
    end
    if a.prio ~= b.prio then
        return a.prio > b.prio
    end
    return (a.ilvl or 0) > (b.ilvl or 0)
end

local function PickTopN(cands, n)
    table.sort(cands, BetterCandidate)
    local out = {}
    for i = 1, math.min(n, #cands) do
        table.insert(out, cands[i])
    end
    return out
end

local function SolveBestForSpec(specKey, pool, classFile, playerLevel, allowFuture, wantBank)
    local bySlot = {}
    local cands = {}
    for _, inst in ipairs(pool) do
        local isFut = inst.futBySpec and inst.futBySpec[specKey]
        if (inst.isBank == wantBank) and (isFut == allowFuture) then
            local sc = inst.scores and inst.scores[specKey]
            if sc and sc > 0 then
                local e = {
                    inst       = inst,
                    score      = sc,
                    prio       = inst.prio,
                    ilvl       = inst.item.ilvl or 0,
                    slotKey    = inst.item.slotKey,
                    subClassID = inst.item.subClassID,
                }
                bySlot[e.slotKey] = bySlot[e.slotKey] or {}
                table.insert(bySlot[e.slotKey], e)
                cands[inst.locKey] = e
            end
        end
    end

    local winners = {}
    local cutoffs = {}
    local eqBase  = {}

    local function RecordBaseline(slotKey, list)
        local bestEq = 0
        for _, e in ipairs(list or {}) do
            if e.inst.isEquipped and e.score > bestEq then
                bestEq = e.score
            end
        end
        eqBase[slotKey] = bestEq
    end

    local SINGLE_SLOTS = { "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "RANGED" }
    for _, sk in ipairs(SINGLE_SLOTS) do
        local top = PickTopN(bySlot[sk] or {}, 1)
        RecordBaseline(sk, bySlot[sk])
        if top[1] then
            winners[top[1].inst.locKey] = true
            cutoffs[sk] = top[1].score
        end
    end

    for _, sk in ipairs({ "FINGER", "TRINKET" }) do
        local list = bySlot[sk] or {}
        local eqScores = {}
        for _, e in ipairs(list) do
            if e.inst.isEquipped then table.insert(eqScores, e.score) end
        end
        table.sort(eqScores, function(x, y) return x > y end)
        eqBase[sk] = eqScores[2] or eqScores[1] or 0

        local top2 = PickTopN(list, 2)
        for _, w in ipairs(top2) do
            winners[w.inst.locKey] = true
        end
        cutoffs[sk] = (#top2 >= 2) and top2[2].score or 0
    end

    -- Weapon slots: TWOHAND vs MAINHAND/ONEHAND + OFFHAND/SHIELD/ONEHAND
    local mhList, ohList = {}, {}
    local thList = bySlot.TWOHAND or {}
    for _, e in ipairs(bySlot.MAINHAND or {}) do table.insert(mhList, e) end
    for _, e in ipairs(bySlot.ONEHAND or {}) do
        table.insert(mhList, e)
        if DUAL_WIELD_SPECS[specKey] then table.insert(ohList, e) end
    end
    for _, e in ipairs(bySlot.OFFHAND or {}) do table.insert(ohList, e) end

    local best2H = PickTopN(thList, 1)[1]
    table.sort(mhList, BetterCandidate)
    table.sort(ohList, BetterCandidate)

    local bestMH, bestOH = nil, nil
    if TANK_SPECS[specKey] then
        local shList = {}
        for _, e in ipairs(ohList) do
            if e.subClassID == 6 then table.insert(shList, e) end
        end
        if #shList > 0 then
            ohList = shList
        end
    end

    local bestPairSum = -1
    for i = 1, math.min(4, #mhList) do
        for j = 1, math.min(4, #ohList) do
            local m, o = mhList[i], ohList[j]
            if m.inst.locKey ~= o.inst.locKey then
                local sum = m.score + o.score
                if sum > bestPairSum then
                    bestPairSum = sum
                    bestMH, bestOH = m, o
                end
            end
        end
    end
    if not bestMH and mhList[1] and (mhList[1].score > bestPairSum) then
        bestMH = mhList[1]
        bestPairSum = mhList[1].score
    end
    if not bestOH and ohList[1] and (ohList[1].score > bestPairSum) then
        bestOH = ohList[1]
        bestPairSum = ohList[1].score
    end

    local s2H = best2H and best2H.score or -1
    local preferPair = bestPairSum > s2H
    if TANK_SPECS[specKey] and bestMH and bestOH and bestOH.subClassID == 6 then
        preferPair = true
    end

    if best2H and (not preferPair) then
        winners[best2H.inst.locKey] = true
        cutoffs.WEAPON_TOTAL = s2H
    else
        if bestMH then winners[bestMH.inst.locKey] = true end
        if bestOH then winners[bestOH.inst.locKey] = true end
        cutoffs.WEAPON_TOTAL = math.max(0, bestPairSum)
    end
    cutoffs.MH = bestMH and bestMH.score or 0
    cutoffs.OH = bestOH and bestOH.score or 0

    local eqMH, eqOH, eq2H = 0, 0, 0
    for _, e in ipairs(thList) do if e.inst.isEquipped and e.score > eq2H then eq2H = e.score end end
    for _, e in ipairs(mhList) do if e.inst.isEquipped and e.inst.locKey == "EQ:16" then eqMH = e.score end end
    for _, e in ipairs(ohList) do if e.inst.isEquipped and e.inst.locKey == "EQ:17" then eqOH = e.score end end
    eqBase.TWOHAND  = math.max(eq2H, eqMH + eqOH)
    eqBase.MAINHAND = (eq2H > 0 and eqMH == 0) and (eq2H - (cutoffs.OH or 0)) or eqMH
    eqBase.OFFHAND  = (eq2H > 0 and eqOH == 0) and (eq2H - (cutoffs.MH or 0)) or eqOH
    eqBase.ONEHAND  = math.min(eqMH > 0 and eqMH or eqBase.MAINHAND, eqOH > 0 and eqOH or eqBase.MAINHAND)

    return winners, cutoffs, eqBase
end

local function CollectPool(activeSpec, offSpec, classFile, playerLevel)
    local pool = {}
    local byLoc = {}

    local function Push(locKey, bag, slot, eqSlot, prio, isEquipped, isBank, link)
        if not link then return end
        local id = tonumber(tostring(link):match("item:(%d+)"))
        if not id then return end
        local item = InspectItemLink(id, link)
        if not item then return end

        local scores, futBySpec = {}, {}
        local okA, futA = IsEligibleForSpec(item, classFile, activeSpec, playerLevel)
        if okA then
            scores[activeSpec] = ScoreItemForSpec(item, activeSpec)
            futBySpec[activeSpec] = futA
        end
        if offSpec then
            local okO, futO = IsEligibleForSpec(item, classFile, offSpec, playerLevel)
            if okO then
                scores[offSpec] = ScoreItemForSpec(item, offSpec)
                futBySpec[offSpec] = futO
            end
        end
        if not scores[activeSpec] and not (offSpec and scores[offSpec]) then
            return
        end

        local inst = {
            locKey     = locKey,
            bag        = bag,
            slot       = slot,
            equipSlot  = eqSlot,
            prio       = prio,
            isEquipped = isEquipped,
            isBank     = isBank,
            item       = item,
            scores     = scores,
            futBySpec  = futBySpec,
        }
        table.insert(pool, inst)
        byLoc[locKey] = inst
    end

    if GetInventoryItemLink then
        for _, slot in ipairs(EQUIP_SLOTS_ALL) do
            local okL, link = pcall(GetInventoryItemLink, "player", slot)
            if okL and link then
                Push("EQ:" .. slot, nil, nil, slot, 3, true, false, link)
            end
        end
    end

    local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getItemInfo = C_Container and C_Container.GetContainerItemInfo
    local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    local function ReadBagSlotLink(bag, slot)
        if getItemInfo then
            local okI, info = pcall(getItemInfo, bag, slot)
            if okI and type(info) == "table" and info.hyperlink then
                return info.hyperlink
            end
        end
        if getLink then
            local okL, link = pcall(getLink, bag, slot)
            if okL and link then return link end
        end
        return nil
    end

    if getNumSlots and (getItemInfo or getLink) then
        local bags = ns.GetBagIDs and ns.GetBagIDs() or { 0, 1, 2, 3, 4, 5 }
        for _, bag in ipairs(bags) do
            local okN, n = pcall(getNumSlots, bag)
            if okN and type(n) == "number" and n > 0 then
                for slot = 1, n do
                    local link = ReadBagSlotLink(bag, slot)
                    if link then
                        Push("BAG:" .. bag .. ":" .. slot, bag, slot, nil, 2, false, false, link)
                    end
                end
            end
        end

        local bf = rawget(_G, "BankFrame")
        if bf and bf.IsShown and bf:IsShown() then
            local bankBags = ns.GetBankBagIDs and ns.GetBankBagIDs() or {}
            for _, bag in ipairs(bankBags) do
                local okN, n = pcall(getNumSlots, bag)
                if okN and type(n) == "number" and n > 0 then
                    for slot = 1, n do
                        local link = ReadBagSlotLink(bag, slot)
                        if link then
                            Push("BANK:" .. bag .. ":" .. slot, bag, slot, nil, 1, false, true, link)
                        end
                    end
                end
            end
        end
    end

    return pool, byLoc
end

local function ApplyFutureAndBankPass(specKey, pool, marks, cutoffs, allowBank, bagFutCut)
    local outFutCut = {}
    if not specKey then return outFutCut end

    local bestBySlot = {}
    local dualBySlot = { FINGER = {}, TRINKET = {} }

    for _, inst in ipairs(pool) do
        local isFut = inst.futBySpec and inst.futBySpec[specKey]
        local sc = inst.scores and inst.scores[specKey]
        local matchKind = (not allowBank and (not inst.isBank) and isFut)
            or (allowBank and inst.isBank)
        if matchKind and sc and sc > 0 then
            local sk = inst.item.slotKey
            local curCut = 0
            if sk == "TWOHAND" then
                curCut = cutoffs.WEAPON_TOTAL or 0
            elseif sk == "MAINHAND" then
                curCut = math.max(cutoffs.MH or 0, (cutoffs.WEAPON_TOTAL or 0) - (cutoffs.OH or 0))
            elseif sk == "OFFHAND" then
                curCut = math.max(cutoffs.OH or 0, (cutoffs.WEAPON_TOTAL or 0) - (cutoffs.MH or 0))
            elseif sk == "ONEHAND" then
                curCut = math.min(
                    math.max(cutoffs.MH or 0, (cutoffs.WEAPON_TOTAL or 0) - (cutoffs.OH or 0)),
                    math.max(cutoffs.OH or 0, (cutoffs.WEAPON_TOTAL or 0) - (cutoffs.MH or 0))
                )
            else
                curCut = cutoffs[sk] or 0
            end

            local futFloor = bagFutCut and ((isFut and bagFutCut[sk]) or 0) or 0
            if sc > math.max(curCut, futFloor) + 0.001 then
                local e = { inst = inst, score = sc, prio = inst.prio, ilvl = inst.item.ilvl or 0, isFut = isFut }
                if sk == "FINGER" or sk == "TRINKET" then
                    table.insert(dualBySlot[sk], e)
                elseif not bestBySlot[sk] or BetterCandidate(e, bestBySlot[sk]) then
                    bestBySlot[sk] = e
                end
            end
        end
    end

    local function MarkWin(e, isActiveRole)
        local m = marks[e.inst.locKey] or {}
        if isActiveRole then
            m.active = true
            if e.isFut then m.activeFuture = true end
        else
            m.off = true
            if e.isFut then m.offFuture = true end
        end
        if allowBank then m.bankUpgrade = true end
        marks[e.inst.locKey] = m
    end

    return bestBySlot, dualBySlot, MarkWin
end

function ns.RefreshGearEval()
    pendingRetry = false
    local activeSpec, offSpec, classFile = ns.GetGearActiveAndOffSpecs()
    local playerLevel = (UnitLevel and UnitLevel("player")) or 60
    local pool, byLoc = CollectPool(activeSpec, offSpec, classFile, playerLevel)
    local marks = {}

    if pendingRetry and retryCount < 4 and C_Timer and C_Timer.NewTimer then
        if retryTimer and retryTimer.Cancel then retryTimer:Cancel() end
        retryCount = retryCount + 1
        retryTimer = C_Timer.NewTimer(0.45, function()
            retryTimer = nil
            evalSnap = nil
            if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        end)
    end

    local wA, cutA, eqA = SolveBestForSpec(activeSpec, pool, classFile, playerLevel, false, false)
    for locKey in pairs(wA) do
        marks[locKey] = marks[locKey] or {}
        marks[locKey].active = true
    end

    local wO, cutO, eqO = nil, nil, nil
    if offSpec then
        wO, cutO, eqO = SolveBestForSpec(offSpec, pool, classFile, playerLevel, false, false)
        for locKey in pairs(wO) do
            marks[locKey] = marks[locKey] or {}
            marks[locKey].off = true
        end
    end

    local function ProcessSpecFutureAndBank(specKey, cutoffs, isActiveRole)
        if not specKey then return end
        local bagBest, bagDual, MarkWin = ApplyFutureAndBankPass(specKey, pool, marks, cutoffs, false, nil)
        local bagFutCut = {}
        for sk, e in pairs(bagBest) do
            MarkWin(e, isActiveRole)
            bagFutCut[sk] = e.score
        end
        for sk, list in pairs(bagDual) do
            local top2 = PickTopN(list, 2)
            for _, e in ipairs(top2) do MarkWin(e, isActiveRole) end
            bagFutCut[sk] = (#top2 >= 2) and top2[2].score or 0
        end

        local bankBest, bankDual, MarkBank = ApplyFutureAndBankPass(specKey, pool, marks, cutoffs, true, bagFutCut)
        for _, e in pairs(bankBest) do MarkBank(e, isActiveRole) end
        for _, list in pairs(bankDual) do
            for _, e in ipairs(PickTopN(list, 2)) do MarkBank(e, isActiveRole) end
        end
    end

    ProcessSpecFutureAndBank(activeSpec, cutA, true)
    if offSpec then
        ProcessSpecFutureAndBank(offSpec, cutO, false)
    end

    evalSnap = {
        activeSpec = activeSpec,
        offSpec    = offSpec,
        classFile  = classFile,
        marks      = marks,
        byLoc      = byLoc,
        cutA       = cutA,
        cutO       = cutO,
        eqA        = eqA,
        eqO        = eqO,
    }
    return evalSnap
end

local function EnsureEvalSnap()
    if not evalSnap then
        return ns.RefreshGearEval()
    end
    return evalSnap
end

function ns.MakeGearLocKey(bag, slot, equipSlot)
    if type(equipSlot) == "number" and equipSlot > 0 then
        return "EQ:" .. equipSlot
    end
    if type(bag) == "number" and type(slot) == "number" and slot > 0 then
        local bagSet = nil
        if ns.GetBagIDs then
            local _, set = ns.GetBagIDs()
            bagSet = set
        end
        if bagSet and bagSet[bag] then
            return "BAG:" .. bag .. ":" .. slot
        end
        return "BANK:" .. bag .. ":" .. slot
    end
    return nil
end

function ns.GetGearMarkForSlot(bag, slot, equipSlot)
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showGearSpecMarkers == false then return nil end
    local snap = EnsureEvalSnap()
    local locKey = ns.MakeGearLocKey(bag, slot, equipSlot)
    if not locKey then return nil end
    return snap.marks[locKey]
end

local function BuildSpecEvalDetail(snap, item, inst, specKey, eqMap, markFlag, futFlag)
    if not (specKey and item) then return nil end
    local playerLevel = (UnitLevel and UnitLevel("player")) or 60
    local ok, isFut = IsEligibleForSpec(item, snap.classFile, specKey, playerLevel)
    if not ok then return nil end
    local sc = (inst and inst.scores and inst.scores[specKey]) or ScoreItemForSpec(item, specKey)
    local base = (eqMap and (eqMap[item.slotKey] or ((item.slotKey == "MAINHAND" or item.slotKey == "OFFHAND" or item.slotKey == "ONEHAND") and eqMap.TWOHAND))) or 0
    local pct = nil
    if base > 0 then
        pct = math.floor(((sc - base) / base) * 100 + 0.5)
    elseif sc > 0 then
        pct = 100
    end
    local locMark = inst and snap.marks[inst.locKey]
    return {
        specKey    = specKey,
        specTitle  = ns.GetBisSpecTitle and ns.GetBisSpecTitle(specKey) or specKey,
        isBest     = (locMark and locMark[markFlag]) and true or false,
        isFuture   = isFut or ((locMark and locMark[futFlag]) and true or false),
        isBank     = (locMark and locMark.bankUpgrade) and true or false,
        isEquipped = inst and inst.isEquipped or false,
        score      = sc,
        deltaPct   = pct,
        reqLevel   = item.reqLevel or 0,
    }
end

function ns.GetGearTooltipInfo(itemID, itemLink, locKey)
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showGearSpecMarkers == false then return nil end
    local snap = EnsureEvalSnap()
    local inst = locKey and snap.byLoc[locKey] or nil
    local item = (inst and inst.item) or InspectItemLink(itemID, itemLink)
    if not item then return nil end

    local activeInfo = BuildSpecEvalDetail(snap, item, inst, snap.activeSpec, snap.eqA, "active", "activeFuture")
    local offInfo = snap.offSpec and BuildSpecEvalDetail(snap, item, inst, snap.offSpec, snap.eqO, "off", "offFuture") or nil
    if not activeInfo and not offInfo then return nil end

    return {
        active = activeInfo,
        off    = offInfo,
        isBestAny = ((activeInfo and activeInfo.isBest) or (offInfo and offInfo.isBest)) and true or false,
    }
end

function ns.DebugGearEval()
    ns.InvalidateGearEvalCache(true)
    local snap = ns.RefreshGearEval()
    local eqCnt, bagCnt, bankCnt = 0, 0, 0
    local bySlot = {}
    for _, inst in pairs(snap.byLoc or {}) do
        if inst.isEquipped then eqCnt = eqCnt + 1
        elseif inst.isBank then bankCnt = bankCnt + 1
        else bagCnt = bagCnt + 1 end
        local sk = inst.item.slotKey
        bySlot[sk] = bySlot[sk] or {}
        table.insert(bySlot[sk], inst)
    end
    print(string.format("|cff00ccff[Mykola GearDebug]|r active=%s off=%s pool(eq=%d bag=%d bank=%d)",
        tostring(snap.activeSpec), tostring(snap.offSpec), eqCnt, bagCnt, bankCnt))
    for sk, list in pairs(bySlot) do
        if #list > 1 or sk == "TWOHAND" or sk == "MAINHAND" or sk == "OFFHAND" or sk == "ONEHAND" then
            print("  -- " .. sk .. " --")
            for _, inst in ipairs(list) do
                local st = inst.item.stats or {}
                local m = snap.marks[inst.locKey]
                local fl = (m and m.active and "A" or "") .. (m and m.off and "O" or "") .. (m and (m.activeFuture or m.offFuture) and "*" or "") .. (m and m.bankUpgrade and "B" or "")
                print(string.format("    [%d] %s scA=%.1f scO=%.1f [sp=%d sh=%d h=%d int=%d spi=%d] win=%s",
                    inst.item.id or 0, inst.locKey,
                    inst.scores[snap.activeSpec] or 0,
                    snap.offSpec and (inst.scores[snap.offSpec] or 0) or 0,
                    st.sp or 0, st.shadow or 0, st.heal or 0, st.int or 0, st.spi or 0, fl ~= "" and fl or "-"))
            end
        end
    end
end
