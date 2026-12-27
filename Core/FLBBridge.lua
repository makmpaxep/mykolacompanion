-- Core/FLBBridge.lua: Optional read-only runtime adapter for ForeverLevelingBiS (_G.ForeverLevelingBiS_API v2-v9)
-- Strictly uses the public global runtime API only (never bundles or reads ForeverLevelingBiS Data files).
local _, ns = ...

local FLB_SPEC_TO_MYKOLA = {
    PRIEST = {
        shadow        = "PRIEST_SHADOW",
        shadowpvp     = "PRIEST_SHADOW",
        holy          = "PRIEST_HOLY",
        holypvp       = "PRIEST_HOLY",
        discipline    = "PRIEST_HOLY",
        disciplinepvp = "PRIEST_HOLY",
    },
    WARRIOR = {
        arms          = "WARRIOR_ARMS",
        armspvp       = "WARRIOR_ARMS",
        fury          = "WARRIOR_FURY",
        furypvp       = "WARRIOR_FURY",
        protection    = "WARRIOR_TANK",
        protectionpvp = "WARRIOR_TANK",
    },
    PALADIN = {
        holy          = "PALADIN_HOLY",
        holypvp       = "PALADIN_HOLY",
        protection    = "PALADIN_TANK",
        protectionpvp = "PALADIN_TANK",
        retribution   = "PALADIN_RET",
        retributionpvp = "PALADIN_RET",
        shockadin     = "PALADIN_RET",
    },
    HUNTER = {
        survivalmelee   = "HUNTER_SV_MELEE",
        beastmastery    = "HUNTER_PVE",
        beastmasterypvp = "HUNTER_PVE",
        marksmanship    = "HUNTER_PVE",
        marksmanshippvp = "HUNTER_PVE",
        survival        = "HUNTER_PVE",
        survivalweave   = "HUNTER_PVE",
        survivalpvp     = "HUNTER_PVE",
    },
    ROGUE = {
        assassination    = "ROGUE_ASSASSIN",
        assassinationpvp = "ROGUE_ASSASSIN",
        combat           = "ROGUE_COMBAT",
        combatvenom      = "ROGUE_COMBAT",
        combatpvp        = "ROGUE_COMBAT",
        subtlety         = "ROGUE_COMBAT",
        hemosealfate     = "ROGUE_COMBAT",
        subtletypvp      = "ROGUE_COMBAT",
    },
    SHAMAN = {
        elemental      = "SHAMAN_ELE",
        elementalpvp   = "SHAMAN_ELE",
        enhancement    = "SHAMAN_ENH",
        enhancementpvp = "SHAMAN_ENH",
        restoration    = "SHAMAN_RESTO",
        restorationpvp = "SHAMAN_RESTO",
    },
    MAGE = {
        arcane     = "MAGE_ARCANE",
        arcanefire = "MAGE_ARCANE",
        arcanepvp  = "MAGE_ARCANE",
        fire       = "MAGE_FIRE",
        frostfire  = "MAGE_FIRE",
        firepvp    = "MAGE_FIRE",
        frost      = "MAGE_FROST",
        frostpvp   = "MAGE_FROST",
    },
    WARLOCK = {
        affliction     = "WARLOCK_PVE",
        afflictionpvp  = "WARLOCK_PVE",
        demonology     = "WARLOCK_PVE",
        firebrand      = "WARLOCK_PVE",
        demonologypvp  = "WARLOCK_PVE",
        destruction    = "WARLOCK_PVE",
        destructionpvp = "WARLOCK_PVE",
    },
    DRUID = {
        balance        = "DRUID_BALANCE",
        balancepvp     = "DRUID_BALANCE",
        feral          = "DRUID_FERAL",
        feralpvp       = "DRUID_FERAL",
        bear           = "DRUID_TANK",
        restoration    = "DRUID_RESTO",
        restorationpvp = "DRUID_RESTO",
    },
}

local bridgeInitialized        = false
local subscribedChanged        = false
local subscribedWish           = false
local specLinesCache           = nil
local gainCache                = {}
local wishCache                = nil
local loadingPending           = false
local changeTimer              = nil
local wishTimer                = nil
local pendingChangeAfterCombat = false
local pendingWishAfterCombat   = false

function ns.GetFLBAPI()
    local api = rawget(_G, "ForeverLevelingBiS_API")
    if type(api) == "table" then
        return api
    end
    return nil
end

function ns.GetFLBVersion()
    local api = ns.GetFLBAPI()
    if not api then return 0 end
    local v = ns.SafeNumber and ns.SafeNumber(api.version, 0) or tonumber(api.version) or 0
    return v
end

function ns.IsFLBAvailable(minVer)
    local api = ns.GetFLBAPI()
    if not api then return false end
    local need = tonumber(minVer) or 2
    return ns.GetFLBVersion() >= need
end

function ns.GetFLBUpgradeThreshold()
    local api = ns.GetFLBAPI()
    if not api then return 0.05 end
    local thr = ns.SafeNumber and ns.SafeNumber(api.UPGRADE_GAIN, 0.05) or tonumber(api.UPGRADE_GAIN)
    if type(thr) == "number" and thr > 0 then
        return thr
    end
    return 0.05
end

function ns.MarkFLBLoadingPending()
    loadingPending = true
end

function ns.HasPendingFLBLoading()
    return loadingPending == true
end

function ns.InvalidateFLBCaches(clearWish)
    specLinesCache = nil
    gainCache      = {}
    loadingPending = false
    if clearWish then
        wishCache = nil
    end
end

function ns.MapFLBSpecToMykola(classFile, flbSpec)
    if not (classFile and flbSpec) then return nil end
    local clsMap = FLB_SPEC_TO_MYKOLA[tostring(classFile)]
    if not clsMap then return nil end
    return clsMap[tostring(flbSpec)]
end

function ns.GetFLBSpecLines()
    if specLinesCache ~= nil then
        return specLinesCache
    end
    local api = ns.GetFLBAPI()
    if not api then
        return nil
    end
    local ver = ns.GetFLBVersion()
    if ver >= 4 and type(api.GetSpecLines) == "function" then
        local ok, lines = pcall(api.GetSpecLines)
        if ok and not (ns.IsSecretValue and ns.IsSecretValue(lines)) and type(lines) == "table" and #lines > 0 then
            specLinesCache = lines
            return specLinesCache
        end
    end
    if ver >= 2 and type(api.GetSpec) == "function" then
        local ok, spec, setup, cls = pcall(api.GetSpec)
        if ok and not (ns.IsSecretValue and (ns.IsSecretValue(spec) or ns.IsSecretValue(setup) or ns.IsSecretValue(cls))) then
            if type(spec) == "string" and spec ~= "" then
                specLinesCache = { { spec = spec, setup = setup, classFile = cls } }
                return specLinesCache
            end
        end
    end
    return nil
end

function ns.FindFLBLineForSpec(specKey, classFile, allowLine1, excludeLine)
    if not specKey then return nil end
    local lines = ns.GetFLBSpecLines()
    if type(lines) ~= "table" or #lines == 0 then return nil end
    local cf = classFile or (ns.GetPlayerClassFile and ns.GetPlayerClassFile())
    local startIdx = allowLine1 and 1 or 2
    local maxIdx = math.min(#lines, 4)
    local pvpFallback = nil
    for i = startIdx, maxIdx do
        if i ~= excludeLine then
            local ln = lines[i]
            if type(ln) == "table" and type(ln.spec) == "string" then
                local mapped = ns.MapFLBSpecToMykola(cf, ln.spec)
                if mapped == specKey then
                    if not ln.spec:find("pvp", 1, true) then
                        return i
                    elseif not pvpFallback then
                        pvpFallback = i
                    end
                end
            end
        end
    end
    return pvpFallback
end

function ns.ScoreItemWithFLB(itemLink, offHand, line)
    if not itemLink then return nil, false end
    local api = ns.GetFLBAPI()
    if not (api and type(api.ScoreItem) == "function") then
        return nil, false
    end
    local ver = ns.GetFLBVersion()
    if ver < 2 then return nil, false end
    if line ~= nil and line ~= 1 and ver < 4 then
        return nil, false
    end
    local ok, score, loading
    local oh = offHand and true or false
    if line ~= nil and ver >= 4 then
        ok, score, loading = pcall(api.ScoreItem, itemLink, oh, line)
    else
        ok, score, loading = pcall(api.ScoreItem, itemLink, oh)
    end
    if not ok then return nil, false end
    if ns.IsSecretValue and (ns.IsSecretValue(score) or ns.IsSecretValue(loading)) then
        return nil, false
    end
    if loading == true then
        loadingPending = true
        return nil, true
    end
    if type(score) == "number" then
        return score, false
    end
    return nil, false
end

function ns.GetFLBGain(itemLinkOrID, line, allowLater)
    if not itemLinkOrID then return nil, false, false end
    local api = ns.GetFLBAPI()
    if not (api and type(api.GetGain) == "function") then
        return nil, false, false
    end
    local ver = ns.GetFLBVersion()
    if ver < 2 then return nil, false, false end
    if (line ~= nil and line ~= 1) and ver < 4 then
        return nil, false, false
    end

    local useLine = (ver >= 4) and (line or 1) or nil
    local pLevel = (UnitLevel and UnitLevel("player")) or 60
    local wantLater = (allowLater and ver >= 4 and pLevel < 60) and true or false
    local ck = tostring(itemLinkOrID) .. "|" .. tostring(useLine or 1) .. "|" .. (wantLater and "L" or "N")
    local cached = gainCache[ck]
    if cached ~= nil then
        return cached.gain, false, cached.isLater
    end

    local ok, gain, loading
    if useLine ~= nil then
        ok, gain, loading = pcall(api.GetGain, itemLinkOrID, useLine)
    else
        ok, gain, loading = pcall(api.GetGain, itemLinkOrID)
    end
    if not ok then return nil, false, false end
    if ns.IsSecretValue and (ns.IsSecretValue(gain) or ns.IsSecretValue(loading)) then
        return nil, false, false
    end
    if loading == true then
        loadingPending = true
        return nil, true, false
    end

    local isLater = false
    if gain == nil and wantLater then
        local ok2, gain2, loading2 = pcall(api.GetGain, itemLinkOrID, useLine, { later = true })
        if ok2 and not (ns.IsSecretValue and (ns.IsSecretValue(gain2) or ns.IsSecretValue(loading2))) then
            if loading2 == true then
                loadingPending = true
                return nil, true, false
            end
            if type(gain2) == "number" then
                gain = gain2
                isLater = true
            end
        end
    end

    if type(gain) ~= "number" then
        gain = nil
    end
    gainCache[ck] = { gain = gain, isLater = isLater }
    return gain, false, isLater
end

local function ExtractItemID(itemID, itemLink)
    local iid = tonumber(itemID)
    if iid and iid > 0 then return iid end
    if type(itemLink) == "string" then
        local m = itemLink:match("item:(%d+)")
        if m then return tonumber(m) end
    end
    return nil
end

local function ExtractVariantSig(linkOrStr)
    if type(linkOrStr) ~= "string" then return nil end
    local body = linkOrStr:match("item:([^|]+)")
    if not body then return nil end
    local parts = {}
    for seg in (body .. ":"):gmatch("([^:]*):") do
        table.insert(parts, seg)
    end
    local suf = parts[7] or ""
    if suf == "0" then suf = "" end
    local nBonus = tonumber(parts[13]) or 0
    local bonuses = {}
    for i = 14, 13 + nBonus do
        local b = parts[i]
        if b and b ~= "" and b ~= "0" then
            table.insert(bonuses, b)
        end
    end
    table.sort(bonuses)
    if suf == "" and #bonuses == 0 then
        return ""
    end
    return suf .. "#" .. table.concat(bonuses, ",")
end

local function BuildWishCache()
    local byID = {}
    if not ns.IsFLBAvailable(6) then
        wishCache = byID
        return byID
    end
    local api = ns.GetFLBAPI()
    local lists = nil
    if api and type(api.GetWishLists) == "function" then
        local ok, res = pcall(api.GetWishLists)
        if ok and not (ns.IsSecretValue and ns.IsSecretValue(res)) and type(res) == "table" then
            lists = res
        end
    elseif api and type(api.GetWishList) == "function" then
        local ok, items = pcall(api.GetWishList)
        if ok and not (ns.IsSecretValue and ns.IsSecretValue(items)) and type(items) == "table" then
            lists = { { name = "", open = true, account = false, items = items } }
        end
    end

    if type(lists) == "table" then
        for _, list in ipairs(lists) do
            if type(list) == "table" and type(list.items) == "table" then
                local listName = (type(list.name) == "string") and list.name or ""
                local isAcct = (list.account == true)
                for _, entry in ipairs(list.items) do
                    if type(entry) == "table" then
                        local eid = tonumber(entry.id)
                        if eid and eid > 0 then
                            local itemStr = (type(entry.itemString) == "string" and entry.itemString ~= "") and entry.itemString or nil
                            local byName = (type(entry.by) == "string" and entry.by ~= "") and entry.by or nil
                            byID[eid] = byID[eid] or {}
                            table.insert(byID[eid], {
                                id         = eid,
                                itemString = itemStr,
                                sig        = itemStr and ExtractVariantSig(itemStr) or nil,
                                by         = byName,
                                listName   = listName,
                                account    = isAcct,
                            })
                        end
                    end
                end
            end
        end
    end

    wishCache = byID
    return byID
end

function ns.GetFLBWishEntry(itemID, itemLink)
    if not ns.IsFLBAvailable(6) then return nil end
    local iid = ExtractItemID(itemID, itemLink)
    if not iid then return nil end
    local cache = wishCache or BuildWishCache()
    local bucket = cache[iid]
    if not bucket or #bucket == 0 then return nil end

    local linkSig = (type(itemLink) == "string" and itemLink ~= "") and ExtractVariantSig(itemLink) or nil
    local altMatch = nil
    for _, rec in ipairs(bucket) do
        local variantOk = true
        if rec.sig and rec.sig ~= "" and linkSig ~= nil then
            variantOk = (rec.sig == linkSig)
        end
        if variantOk then
            if not rec.by then
                return rec
            elseif not altMatch then
                altMatch = rec
            end
        end
    end
    return altMatch
end

local function ApplyFLBChangeRefresh()
    if InCombatLockdown and InCombatLockdown() then
        pendingChangeAfterCombat = true
        return
    end
    if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
    if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() and ns.RefreshUI then
        ns.RefreshUI()
    end
end

local function ApplyFLBWishRefresh()
    if InCombatLockdown and InCombatLockdown() then
        pendingWishAfterCombat = true
        return
    end
    if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() and ns.RefreshUI then
        ns.RefreshUI()
    end
end

local function OnFLBChanged()
    ns.InvalidateFLBCaches(false)
    if changeTimer and changeTimer.Cancel then
        changeTimer:Cancel()
        changeTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        changeTimer = C_Timer.NewTimer(0.25, function()
            changeTimer = nil
            ApplyFLBChangeRefresh()
        end)
    else
        ApplyFLBChangeRefresh()
    end
end

local function OnFLBWishListChanged()
    wishCache = nil
    if wishTimer and wishTimer.Cancel then
        wishTimer:Cancel()
        wishTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        wishTimer = C_Timer.NewTimer(0.25, function()
            wishTimer = nil
            ApplyFLBWishRefresh()
        end)
    else
        ApplyFLBWishRefresh()
    end
end

function ns.FlushPendingFLBUpdates()
    if pendingChangeAfterCombat then
        pendingChangeAfterCombat = false
        ApplyFLBChangeRefresh()
    end
    if pendingWishAfterCombat then
        pendingWishAfterCombat = false
        ApplyFLBWishRefresh()
    end
end

function ns.InitFLBBridge()
    local api = ns.GetFLBAPI()
    if not api then return false end
    if not subscribedChanged and type(api.OnChanged) == "function" then
        local ok = pcall(api.OnChanged, OnFLBChanged)
        if ok then subscribedChanged = true end
    end
    if not subscribedWish and ns.IsFLBAvailable(6) and type(api.OnWishListChanged) == "function" then
        local ok = pcall(api.OnWishListChanged, OnFLBWishListChanged)
        if ok then subscribedWish = true end
    end
    bridgeInitialized = subscribedChanged or subscribedWish
    return bridgeInitialized
end
