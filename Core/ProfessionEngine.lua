-- Core/ProfessionEngine.lua: Exact All-Professions Skill-Up Difficulty & Live TradeSkill Cache
local _, ns = ...

local DIFF = ns.DIFF

-- Priority ranking when multiple of the player's professions can use the same reagent:
-- Active right now (ORANGE > YELLOW > GREEN) beats upcoming FUTURE, which beats NONE.
local DIFF_PRIORITY = {
    [DIFF.NONE]   = 0,
    [DIFF.FUTURE] = 1,
    [DIFF.GREEN]  = 2,
    [DIFF.YELLOW] = 3,
    [DIFF.ORANGE] = 4,
}

-- Evaluate a single packed skill-run array { minLearn, maxGrey, start1, end1, col1, ... } at player's rank.
-- Returns: diff (DIFF.*), minLearn, maxGrey
local function EvalRuns(runs, rank)
    if type(runs) ~= "table" or #runs < 5 then
        return DIFF.NONE, 0, 0
    end
    local minLearn = runs[1] or 1
    local maxGrey  = runs[2] or 0

    -- Profession already at endgame cap (300): no longer needs leveling skill-ups
    if rank >= (ns.MAX_PROF_SKILL or 300) then
        return DIFF.NONE, minLearn, maxGrey
    end
    if rank >= maxGrey then
        return DIFF.NONE, minLearn, maxGrey
    end

    -- Check active runs [start, end] -> color (3=orange, 2=yellow, 1=green)
    for i = 3, #runs, 3 do
        local s = runs[i]
        local e = runs[i + 1]
        local c = runs[i + 2]
        if s and e and c and rank >= s and rank <= e then
            return c, minLearn, maxGrey
        end
    end

    -- Not active at exact current rank, but there IS a higher recipe run ahead (< 300 cap)
    local nextStart
    for i = 3, #runs, 3 do
        local s = runs[i]
        if s and s > rank and s <= (ns.MAX_PROF_SKILL or 300) then
            if not nextStart or s < nextStart then
                nextStart = s
            end
        end
    end
    if nextStart then
        return DIFF.FUTURE, nextStart, maxGrey
    end

    return DIFF.NONE, minLearn, maxGrey
end

function ns.GetProfessionDisplayName(skillLine)
    local _, _, liveName = ns.GetProfRank(skillLine)
    if liveName and liveName ~= "" then
        return liveName
    end
    local key = ns.SKILL_LINE_LOC_KEY and ns.SKILL_LINE_LOC_KEY[skillLine]
    if key then
        return ns.L(key)
    end
    return tostring(skillLine)
end

-- Record live learned recipe reagents from C_TradeSkillUI when the player opens a profession window.
-- Maps WoW Enum.TradeskillRelativeDifficulty: Optimal=0->ORANGE(3), Medium=1->YELLOW(2), Easy=2->GREEN(1), Trivial=3->NONE(0)
function ns.CaptureLiveProfessionRecipes()
    if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeSchematic) then
        return
    end
    local baseInfo = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    local skillLine = baseInfo and baseInfo.professionID
    if not skillLine or skillLine <= 0 then
        return
    end
    local rank = ns.GetProfRank(skillLine)
    if rank <= 0 then
        return
    end

    local okIDs, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not okIDs or type(recipeIDs) ~= "table" or #recipeIDs == 0 then
        return
    end

    local optVal = (Enum and Enum.TradeskillRelativeDifficulty and Enum.TradeskillRelativeDifficulty.Optimal) or 0
    local medVal = (Enum and Enum.TradeskillRelativeDifficulty and Enum.TradeskillRelativeDifficulty.Medium) or 1
    local easVal = (Enum and Enum.TradeskillRelativeDifficulty and Enum.TradeskillRelativeDifficulty.Easy) or 2

    local mats = {}
    local filler = ns.VENDOR_FILLERS or {}

    for _, recipeID in ipairs(recipeIDs) do
        local okI, info = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
        if okI and type(info) == "table" and info.learned then
            local rd = info.relativeDifficulty
            local diff = DIFF.NONE
            if rd == optVal then
                diff = DIFF.ORANGE
            elseif rd == medVal then
                diff = DIFF.YELLOW
            elseif rd == easVal then
                diff = DIFF.GREEN
            end
            if diff > DIFF.NONE then
                local okS, sch = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
                if okS and type(sch) == "table" and type(sch.reagentSlotSchematics) == "table" then
                    for _, slot in ipairs(sch.reagentSlotSchematics) do
                        if (slot.quantityRequired or 0) > 0 and type(slot.reagents) == "table" then
                            for _, r in ipairs(slot.reagents) do
                                local iid = r.itemID
                                if iid and not filler[iid] then
                                    local prev = mats[iid] or 0
                                    if diff > prev then
                                        mats[iid] = diff
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    ns.EnsureSettings()
    MykolaCharacterData.liveProfMats[skillLine] = {
        rank = rank,
        mats = mats,
    }
end

-- Master query: evaluates itemID across ALL professions owned by the current character.
-- Returns info table or nil:
--   {
--     diff      = DIFF.ORANGE | DIFF.YELLOW | DIFF.GREEN | DIFF.FUTURE | DIFF.NONE,
--     bestLine  = skillLine,
--     bestRank  = rank,
--     bestName  = professionName,
--     nextLearn = minLearn (when diff == FUTURE),
--     maxGrey   = maxGrey,
--     outgrown  = true if player owns >=1 profession that used this item, but all outgrew it,
--     outgrownLine = skillLine,
--     outgrownMax  = maxGrey,
--     otherProfOnly = true if item is a known reagent ONLY for professions the player does NOT own,
--     matches   = { { line, name, rank, diff, nextLearn, maxGrey }, ... }
--   }
function ns.EvaluateItemSkillUp(itemID, profRanks)
    if not itemID then return nil end
    if ns.VENDOR_FILLERS and ns.VENDOR_FILLERS[itemID] then
        return nil
    end

    local ranks = profRanks or ns.GetProfRanksSnapshot()
    local profMap = ns.REAGENT_SKILLS and ns.REAGENT_SKILLS[itemID]
    local liveStore = MykolaCharacterData and MykolaCharacterData.liveProfMats

    local bestDiff   = DIFF.NONE
    local bestPrio   = 0
    local bestLine   = nil
    local bestRank   = 0
    local bestNext   = 0
    local bestMaxG   = 0
    local outgrown   = false
    local outLine    = nil
    local outMaxG    = 0
    local knownByAny = (profMap ~= nil)
    local ownedUsed  = false
    local matches    = {}

    local function Consider(lineID, diff, nextLearn, maxGrey, rank)
        ownedUsed = true
        if diff > DIFF.NONE then
            table.insert(matches, {
                line      = lineID,
                name      = ns.GetProfessionDisplayName(lineID),
                rank      = rank,
                diff      = diff,
                nextLearn = nextLearn,
                maxGrey   = maxGrey,
            })
            local p = DIFF_PRIORITY[diff] or 0
            if p > bestPrio or (p == bestPrio and maxGrey > bestMaxG) then
                bestPrio = p
                bestDiff = diff
                bestLine = lineID
                bestRank = rank
                bestNext = nextLearn
                bestMaxG = maxGrey
            end
        else
            outgrown = true
            if maxGrey >= outMaxG then
                outMaxG = maxGrey
                outLine = lineID
            end
        end
    end

    -- 1. Static complete WoW Classic + WoW Forever database
    if profMap then
        for lineID, runs in pairs(profMap) do
            local rank = ranks[lineID] or 0
            if rank > 0 then
                local d, nextL, maxG = EvalRuns(runs, rank)
                Consider(lineID, d, nextL, maxG, rank)
            end
        end
    end

    -- 2. Conditional Ore -> Bar propagation ONLY when player has Mining (can smelt it) + BS/Engineering
    local bars = ns.ORE_TO_BARS and ns.ORE_TO_BARS[itemID]
    if bars and (ranks[ns.SKILL.MINING] or 0) > 0 then
        for _, barID in ipairs(bars) do
            local barMap = ns.REAGENT_SKILLS and ns.REAGENT_SKILLS[barID]
            if barMap then
                for _, targetLine in ipairs({ ns.SKILL.BLACKSMITHING, ns.SKILL.ENGINEERING }) do
                    local rank = ranks[targetLine] or 0
                    local runs = barMap[targetLine]
                    if rank > 0 and runs then
                        local d, nextL, maxG = EvalRuns(runs, rank)
                        Consider(targetLine, d, nextL, maxG, rank)
                    end
                end
            end
        end
    end

    -- 3. Live C_TradeSkillUI learned-recipe overlay (catches brand-new Forever patch recipes!)
    if type(liveStore) == "table" then
        for lineID, entry in pairs(liveStore) do
            local rank = ranks[lineID] or 0
            if rank > 0 and rank < (ns.MAX_PROF_SKILL or 300) and type(entry) == "table" and entry.rank == rank then
                local liveDiff = entry.mats and entry.mats[itemID]
                if liveDiff and liveDiff > DIFF.NONE then
                    knownByAny = true
                    Consider(lineID, liveDiff, 0, ns.MAX_PROF_SKILL, rank)
                end
            end
        end
    end

    if not knownByAny then
        return nil
    end

    return {
        diff          = bestDiff,
        bestLine      = bestLine,
        bestRank      = bestRank,
        bestName      = bestLine and ns.GetProfessionDisplayName(bestLine) or nil,
        nextLearn     = bestNext,
        maxGrey       = bestMaxG,
        outgrown      = (bestDiff == DIFF.NONE and outgrown),
        outgrownLine  = outLine,
        outgrownName  = outLine and ns.GetProfessionDisplayName(outLine) or nil,
        outgrownMax   = outMaxG,
        otherProfOnly = (not ownedUsed),
        matches       = matches,
    }
end

function ns.GetDiffLabelKey(diff)
    if diff == DIFF.ORANGE then return "DIFF_ORANGE" end
    if diff == DIFF.YELLOW then return "DIFF_YELLOW" end
    if diff == DIFF.GREEN  then return "DIFF_GREEN"  end
    if diff == DIFF.FUTURE then return "DIFF_FUTURE" end
    return "DIFF_GREY"
end

function ns.GetDiffHex(diff)
    if diff == DIFF.ORANGE then return "ff5c1a" end
    if diff == DIFF.FUTURE then return "ff7a33" end
    if diff == DIFF.YELLOW then return "ffdc1a" end
    if diff == DIFF.GREEN  then return "40d948" end
    return "888888"
end

function ns.IsCraftReagentItem(itemID, classID)
    if not itemID then return false end
    if ns.VENDOR_FILLERS and ns.VENDOR_FILLERS[itemID] then return false end
    if (ns.COOKING_DB and ns.COOKING_DB[itemID])
        or (ns.ENCHANTING_DB and ns.ENCHANTING_DB[itemID])
        or (ns.TAILORING_CLOTH_DB and ns.TAILORING_CLOTH_DB[itemID])
        or (ns.PROTECTED_CRAFT_MATS and ns.PROTECTED_CRAFT_MATS[itemID])
        or (ns.ALWAYS_AUCTION_DB and ns.ALWAYS_AUCTION_DB[itemID]) then
        return true
    end
    if not classID then
        local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInstant then
            local _, _, _, _, _, cID = getInstant(itemID)
            classID = cID
        end
    end
    local tgClass = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    return classID == tgClass
end

function ns.IsProtectedTradeGood(itemID, profRanks)
    if not itemID then return false end
    local ench = ns.ENCHANTING_DB and ns.ENCHANTING_DB[itemID]
    if ench then
        if ench.vendorAfter then
            local r = (profRanks and profRanks[ns.SKILL.ENCHANTING]) or 0
            return r > 0 and r < ench.vendorAfter
        end
        return true
    end
    if ns.TAILORING_CLOTH_DB and ns.TAILORING_CLOTH_DB[itemID] then return true end
    if ns.PROTECTED_CRAFT_MATS and ns.PROTECTED_CRAFT_MATS[itemID] then return true end
    if ns.ALWAYS_AUCTION_DB and ns.ALWAYS_AUCTION_DB[itemID] then return true end
    if ns.LIBRARY_BOOKS and ns.LIBRARY_BOOKS[itemID] then return true end
    local cook = ns.COOKING_DB and ns.COOKING_DB[itemID]
    if cook and cook.raidFood then return true end
    return false
end

-- =========================================================================
-- Class / Spec Food & Cooking Ingredient Relevance (All 9 Forever Classes)
-- =========================================================================
local F_TIER = ns.FOOD_TIER

local CLASS_FOOD_PROFILES = {
    PRIEST = {
        defaultTree = 3,
        [1] = { primary = { healing = true },  secondary = { spirit = true, intellect = true, spell = true, crit = true } }, -- Disc
        [2] = { primary = { healing = true },  secondary = { spirit = true, intellect = true, crit = true } },               -- Holy
        [3] = { primary = { spell = true },    secondary = { intellect = true, spirit = true, crit = true } },               -- Shadow
    },
    MAGE = {
        defaultTree = 3,
        [1] = { primary = { spell = true }, secondary = { intellect = true, spirit = true, crit = true } },
        [2] = { primary = { spell = true }, secondary = { intellect = true, spirit = true, crit = true } },
        [3] = { primary = { spell = true }, secondary = { intellect = true, spirit = true, crit = true } },
    },
    WARLOCK = {
        defaultTree = 1,
        [1] = { primary = { spell = true }, secondary = { intellect = true, crit = true } },
        [2] = { primary = { spell = true }, secondary = { intellect = true, crit = true } },
        [3] = { primary = { spell = true }, secondary = { intellect = true, crit = true } },
    },
    WARRIOR = {
        defaultTree = 1,
        [1] = { primary = { strength = true, attack = true }, secondary = { agility = true, crit = true } },                  -- Arms
        [2] = { primary = { strength = true, attack = true }, secondary = { agility = true, crit = true } },                  -- Fury
        [3] = { primary = { stamina = true, armor = true },   secondary = { strength = true, agility = true } },              -- Prot
    },
    PALADIN = {
        defaultTree = 3,
        [1] = { primary = { healing = true },                 secondary = { intellect = true, spirit = true, crit = true } },  -- Holy
        [2] = { primary = { stamina = true, armor = true },   secondary = { spell = true, strength = true, intellect = true } }, -- Prot
        [3] = { primary = { strength = true, attack = true }, secondary = { agility = true, spell = true, crit = true } },     -- Ret
    },
    HUNTER = {
        defaultTree = 1,
        [1] = { primary = { agility = true, attack = true }, secondary = { intellect = true, crit = true } },
        [2] = { primary = { agility = true, attack = true }, secondary = { intellect = true, crit = true } },
        [3] = { primary = { agility = true, attack = true }, secondary = { intellect = true, crit = true } },
    },
    ROGUE = {
        defaultTree = 2,
        [1] = { primary = { agility = true, attack = true }, secondary = { strength = true, crit = true } },
        [2] = { primary = { agility = true, attack = true }, secondary = { strength = true, crit = true } },
        [3] = { primary = { agility = true, attack = true }, secondary = { strength = true, crit = true } },
    },
    SHAMAN = {
        defaultTree = 2,
        [1] = { primary = { spell = true },                                   secondary = { intellect = true, spirit = true, crit = true } },                  -- Ele
        [2] = { primary = { strength = true, attack = true, agility = true }, secondary = { stamina = true, intellect = true, armor = true, crit = true } },   -- Enh / Tank
        [3] = { primary = { healing = true },                                 secondary = { intellect = true, spirit = true, crit = true } },                  -- Resto
    },
    DRUID = {
        defaultTree = 2,
        [1] = { primary = { spell = true },                  secondary = { intellect = true, spirit = true, crit = true } },                  -- Balance
        [2] = { primary = { strength = true, agility = true, attack = true }, secondary = { stamina = true, armor = true, crit = true } },    -- Feral Cat (Bear overrides dynamically)
        [3] = { primary = { healing = true },                secondary = { spirit = true, intellect = true, crit = true } },                  -- Resto
    },
}

local FOOD_EFFECT_LOC_KEYS = {
    spell     = "FOOD_EFF_SPELL",
    healing   = "FOOD_EFF_HEALING",
    spirit    = "FOOD_EFF_SPIRIT",
    intellect = "FOOD_EFF_INTELLECT",
    stamina   = "FOOD_EFF_STAMINA",
    strength  = "FOOD_EFF_STRENGTH",
    agility   = "FOOD_EFF_AGILITY",
    attack    = "FOOD_EFF_ATTACK",
    armor     = "FOOD_EFF_ARMOR",
    feast     = "FOOD_EFF_FEAST",
    crit      = "FOOD_EFF_CRIT",
}

local cachedFoodProfile = nil

function ns.InvalidateFoodProfileCache()
    cachedFoodProfile = nil
end

local function ReadLiveTreePoints(classFile)
    local treeDef = ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[classFile]
    local CT = rawget(_G, "C_Traits")
    local configID = ns.GetActiveConfigIDForSpec and ns.GetActiveConfigIDForSpec()
    if treeDef and type(treeDef.trees) == "table" and type(CT) == "table" and type(configID) == "number" and configID > 0 and type(CT.GetNodeInfo) == "function" then
        local pts = { 0, 0, 0 }
        local total = 0
        for idx = 1, 3 do
            for _, nodeID in ipairs(treeDef.trees[idx] or {}) do
                local okN, info = pcall(CT.GetNodeInfo, configID, nodeID)
                if okN and type(info) == "table" and info.isVisible ~= false then
                    local rk = tonumber(info.currentRank) or tonumber(info.activeRank) or tonumber(info.ranksPurchased) or 0
                    pts[idx] = pts[idx] + rk
                    total = total + rk
                end
            end
        end
        if total > 0 then
            return pts
        end
    end

    local saved = MykolaCharacterData and MykolaCharacterData.talents and MykolaCharacterData.talents.tabs
    if type(saved) == "table" and #saved >= 3 then
        local pts = {
            tonumber(saved[1] and saved[1].points) or 0,
            tonumber(saved[2] and saved[2].points) or 0,
            tonumber(saved[3] and saved[3].points) or 0,
        }
        if (pts[1] + pts[2] + pts[3]) > 0 then
            return pts
        end
    end
    return nil
end

function ns.GetPlayerFoodProfile()
    if cachedFoodProfile then
        return cachedFoodProfile
    end
    local classFile
    if UnitClass then
        local _, cf = UnitClass("player")
        classFile = cf
    end
    classFile = classFile or "PRIEST"
    local cfg = CLASS_FOOD_PROFILES[classFile] or CLASS_FOOD_PROFILES.PRIEST

    local activeTree = cfg.defaultTree or 1
    local pts = ReadLiveTreePoints(classFile)
    if pts then
        local bestPts = -1
        for i = 1, 3 do
            if (pts[i] or 0) > bestPts then
                bestPts = pts[i] or 0
                activeTree = i
            end
        end
    end

    local altPrimary = {}
    for i = 1, 3 do
        if i ~= activeTree and cfg[i] and cfg[i].primary then
            for eff in pairs(cfg[i].primary) do
                altPrimary[eff] = true
            end
        end
    end

    local activeDef = cfg[activeTree] or cfg[1]
    local prim = activeDef.primary or {}
    local sec = activeDef.secondary or {}
    -- Distinguish Druid Bear Tank vs Feral Cat dynamically via GearEngine spec key
    if classFile == "DRUID" and activeTree == 2 and ns.GetActiveGearSpecKey then
        local okS, gSpec = pcall(ns.GetActiveGearSpecKey)
        if okS and gSpec == "DRUID_TANK" then
            prim = { stamina = true, armor = true }
            sec = { agility = true, strength = true }
        end
    end
    cachedFoodProfile = {
        classFile  = classFile,
        activeTree = activeTree,
        primary    = prim,
        secondary  = sec,
        altPrimary = altPrimary,
    }
    return cachedFoodProfile
end

local FOOD_EFF_CAP = {
    armor = 225,
    crit  = 240,
}

local function GetMinFoodSkillForLevel(lvl)
    if lvl >= 58 then return 250 end
    if lvl >= 50 then return 200 end
    if lvl >= 40 then return 150 end
    if lvl >= 30 then return 100 end
    if lvl >= 20 then return 50 end
    return 1
end

local cachedMaxFoodSkill = nil
local function GetMaxFoodSkillMap()
    if cachedMaxFoodSkill then
        return cachedMaxFoodSkill
    end
    local maxByEff = {}
    if ns.FOOD_SKILL then
        for iid, skEntry in pairs(ns.FOOD_SKILL) do
            if type(skEntry) == "table" then
                for eff, sk in pairs(skEntry) do
                    if type(sk) == "number" and sk > (maxByEff[eff] or 0) then
                        maxByEff[eff] = sk
                    end
                end
            elseif type(skEntry) == "number" then
                local effs = ns.FOOD_EFFECTS and ns.FOOD_EFFECTS[iid]
                if type(effs) == "table" then
                    for _, eff in ipairs(effs) do
                        if skEntry > (maxByEff[eff] or 0) then
                            maxByEff[eff] = skEntry
                        end
                    end
                end
            end
        end
    end
    cachedMaxFoodSkill = maxByEff
    return maxByEff
end

function ns.EvaluateFoodForPlayer(itemID, ignoreLevelFilter)
    local effs = itemID and ns.FOOD_EFFECTS and ns.FOOD_EFFECTS[itemID]
    if type(effs) ~= "table" or #effs == 0 then
        return nil
    end
    local skillEntry = ns.FOOD_SKILL and ns.FOOD_SKILL[itemID] or nil
    local pLevel = (UnitLevel and UnitLevel("player")) or 60
    local lvlMin = (not ignoreLevelFilter) and GetMinFoodSkillForLevel(pLevel) or 0
    local maxByEff = (not ignoreLevelFilter) and GetMaxFoodSkillMap() or nil

    local profile = ns.GetPlayerFoodProfile()
    local bestTier = F_TIER.NONE
    local bestEff = nil
    local bestIsSubTop = false
    local activeEffs = {}

    for _, eff in ipairs(effs) do
        local effSkill = 0
        if skillEntry then
            effSkill = (type(skillEntry) == "table") and (skillEntry[eff] or 0) or (tonumber(skillEntry) or 0)
        end
        local keepEff = true
        if not ignoreLevelFilter and skillEntry then
            local reqMin = FOOD_EFF_CAP[eff] and math.min(lvlMin, FOOD_EFF_CAP[eff]) or lvlMin
            if effSkill > 0 and effSkill < reqMin then
                keepEff = false
            end
        end
        if keepEff then
            table.insert(activeEffs, eff)
            local t = F_TIER.NONE
            local subTop = false
            if profile.primary[eff] then
                -- Option A: Only the highest skill tier available for this effect gets PRIMARY ("TOP");
                -- weaker dishes still valid for the player's level get SECONDARY ("Good, stronger exists").
                local topSkill = maxByEff and (maxByEff[eff] or 0) or 0
                if (not ignoreLevelFilter) and topSkill >= 275 and effSkill > 0 and effSkill < 275 then
                    t = F_TIER.SECONDARY
                    subTop = true
                elseif (not ignoreLevelFilter) and topSkill >= 200 and lvlMin < 250 and effSkill > 0 and effSkill < (lvlMin + 25) and topSkill >= (lvlMin + 25) then
                    t = F_TIER.SECONDARY
                    subTop = true
                else
                    t = F_TIER.PRIMARY
                end
            elseif eff == "feast" then
                t = F_TIER.FEAST
            elseif profile.altPrimary[eff] then
                local topSkill = maxByEff and (maxByEff[eff] or 0) or 0
                if (not ignoreLevelFilter) and topSkill >= 275 and effSkill > 0 and effSkill < 275 then
                    t = F_TIER.SECONDARY
                    subTop = true
                elseif (not ignoreLevelFilter) and topSkill >= 200 and lvlMin < 250 and effSkill > 0 and effSkill < (lvlMin + 25) and topSkill >= (lvlMin + 25) then
                    t = F_TIER.SECONDARY
                    subTop = true
                else
                    t = F_TIER.ALT_SPEC
                end
            elseif profile.secondary[eff] then
                t = F_TIER.SECONDARY
            end
            if t > bestTier or (t == bestTier and not subTop and bestIsSubTop) then
                bestTier = t
                bestEff = eff
                bestIsSubTop = subTop
            end
        end
    end

    if #activeEffs == 0 then
        return nil
    end

    return {
        tier     = bestTier,
        isCooked = (ns.FOOD_COOKED and ns.FOOD_COOKED[itemID]) and true or false,
        effects  = activeEffs,
        bestEff  = bestEff or activeEffs[1],
        isSubTop = bestIsSubTop,
    }
end

function ns.FormatFoodEffectsText(effects)
    if type(effects) ~= "table" or #effects == 0 then
        return ""
    end
    local out = {}
    for _, eff in ipairs(effects) do
        local key = FOOD_EFFECT_LOC_KEYS[eff]
        table.insert(out, key and ns.L(key) or eff)
    end
    return table.concat(out, ", ")
end

-- =========================================================================
-- Universal Class / Spec / Profession Recipe Analyzer (Vendor, Bags, Tooltips)
-- =========================================================================
local RECIPE_SUBCLASS_TO_SKILL = {
    [1] = ns.SKILL.LEATHERWORKING,
    [2] = ns.SKILL.TAILORING,
    [3] = ns.SKILL.ENGINEERING,
    [4] = ns.SKILL.BLACKSMITHING,
    [5] = ns.SKILL.COOKING,
    [6] = ns.SKILL.ALCHEMY,
    [7] = ns.SKILL.FIRST_AID,
    [8] = ns.SKILL.ENCHANTING,
}

local CLASS_RECIPE_PROFILES = {
    PRIEST = {
        defaultTree = 3,
        weapons = { staff = true, dagger = true, mace_1h = true, wand = true },
        [1] = { primary = { healing = true, mp5 = true, spirit = true }, secondary = { intellect = true, spell = true, holy = true, spell_crit = true } },
        [2] = { primary = { healing = true, mp5 = true, spirit = true }, secondary = { intellect = true, holy = true, spell_crit = true } },
        [3] = { primary = { spell = true, shadow = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, mp5 = true } },
    },
    MAGE = {
        defaultTree = 3,
        weapons = { staff = true, dagger = true, sword_1h = true, wand = true },
        [1] = { primary = { spell = true, arcane = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, spirit = true, mp5 = true } },
        [2] = { primary = { spell = true, fire = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, spirit = true, mp5 = true } },
        [3] = { primary = { spell = true, frost = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, spirit = true, mp5 = true } },
    },
    WARLOCK = {
        defaultTree = 1,
        weapons = { staff = true, dagger = true, sword_1h = true, wand = true },
        [1] = { primary = { spell = true, shadow = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, mp5 = true } },
        [2] = { primary = { spell = true, shadow = true, fire = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, mp5 = true } },
        [3] = { primary = { spell = true, fire = true, shadow = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, mp5 = true } },
    },
    WARRIOR = {
        defaultTree = 1,
        weapons = { axe_1h = true, axe_2h = true, sword_1h = true, sword_2h = true, mace_1h = true, mace_2h = true, polearm = true, dagger = true, fist = true, staff = true, bow = true, crossbow = true, gun = true, thrown = true },
        [1] = { primary = { strength = true, attack = true, agility = true, phys_crit = true, phys_hit = true }, secondary = {} },
        [2] = { primary = { strength = true, attack = true, agility = true, phys_crit = true, phys_hit = true }, secondary = {} },
        [3] = { primary = { armor_bonus = true, defense = true, stamina = true, block = true }, secondary = { strength = true, agility = true, attack = true, phys_hit = true } },
    },
    PALADIN = {
        defaultTree = 3,
        weapons = { mace_1h = true, mace_2h = true, sword_1h = true, sword_2h = true, axe_1h = true, axe_2h = true, polearm = true },
        [1] = { primary = { healing = true, mp5 = true, spell_crit = true }, secondary = { intellect = true, spirit = true, holy = true } },
        [2] = { primary = { armor_bonus = true, defense = true, stamina = true, block = true, spell = true, holy = true }, secondary = { strength = true, intellect = true, mp5 = true } },
        [3] = { primary = { strength = true, attack = true, phys_crit = true, phys_hit = true }, secondary = { agility = true, spell = true, holy = true, intellect = true } },
    },
    HUNTER = {
        defaultTree = 1,
        weapons = { bow = true, crossbow = true, gun = true, polearm = true, staff = true, axe_1h = true, axe_2h = true, sword_1h = true, sword_2h = true, fist = true, dagger = true },
        [1] = { primary = { agility = true, attack = true, phys_crit = true, phys_hit = true, ranged = true }, secondary = { intellect = true, mp5 = true } },
        [2] = { primary = { agility = true, attack = true, phys_crit = true, phys_hit = true, ranged = true }, secondary = { intellect = true, mp5 = true } },
        [3] = { primary = { agility = true, attack = true, phys_crit = true, phys_hit = true, ranged = true }, secondary = { intellect = true, mp5 = true } },
    },
    ROGUE = {
        defaultTree = 2,
        weapons = { dagger = true, sword_1h = true, mace_1h = true, fist = true, bow = true, crossbow = true, gun = true, thrown = true },
        [1] = { primary = { agility = true, attack = true, phys_crit = true, phys_hit = true }, secondary = { strength = true } },
        [2] = { primary = { agility = true, attack = true, phys_crit = true, phys_hit = true }, secondary = { strength = true } },
        [3] = { primary = { agility = true, attack = true, phys_crit = true, phys_hit = true }, secondary = { strength = true } },
    },
    SHAMAN = {
        defaultTree = 2,
        weapons = { mace_1h = true, mace_2h = true, axe_1h = true, axe_2h = true, staff = true, dagger = true, fist = true },
        [1] = { primary = { spell = true, nature = true, fire = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, mp5 = true } },
        [2] = { primary = { strength = true, attack = true, agility = true, phys_crit = true, phys_hit = true }, secondary = { stamina = true, armor_bonus = true, defense = true, block = true, spell = true, intellect = true, nature = true, mp5 = true } },
        [3] = { primary = { healing = true, mp5 = true }, secondary = { intellect = true, spirit = true, spell = true } },
    },
    DRUID = {
        defaultTree = 2,
        weapons = { staff = true, dagger = true, mace_1h = true, mace_2h = true, polearm = true, fist = true },
        [1] = { primary = { spell = true, arcane = true, nature = true, spell_crit = true, spell_hit = true }, secondary = { intellect = true, spirit = true, mp5 = true } },
        [2] = { primary = { agility = true, attack = true, strength = true, phys_crit = true, phys_hit = true }, secondary = { stamina = true, armor_bonus = true, defense = true } },
        [3] = { primary = { healing = true, mp5 = true, spirit = true }, secondary = { intellect = true, spell = true } },
    },
}

local RECIPE_STAT_LOC_KEYS = {
    healing     = "FOOD_EFF_HEALING",
    spell       = "FOOD_EFF_SPELL",
    shadow      = "REC_EFF_SHADOW",
    fire        = "REC_EFF_FIRE",
    frost       = "REC_EFF_FROST",
    arcane      = "REC_EFF_ARCANE",
    nature      = "REC_EFF_NATURE",
    holy        = "REC_EFF_HOLY",
    spirit      = "FOOD_EFF_SPIRIT",
    intellect   = "FOOD_EFF_INTELLECT",
    mp5         = "REC_EFF_MP5",
    stamina     = "FOOD_EFF_STAMINA",
    armor_bonus = "FOOD_EFF_ARMOR",
    defense     = "REC_EFF_DEFENSE",
    block       = "REC_EFF_DEFENSE",
    strength    = "FOOD_EFF_STRENGTH",
    agility     = "FOOD_EFF_AGILITY",
    attack      = "FOOD_EFF_ATTACK",
    phys_crit   = "REC_EFF_CRIT",
    phys_hit    = "REC_EFF_HIT",
    spell_crit  = "REC_EFF_SPELL_CRIT",
    spell_hit   = "REC_EFF_SPELL_HIT",
    ranged      = "REC_EFF_RANGED",
    feast       = "FOOD_EFF_FEAST",
    bag         = "REC_EFF_BAG",
    first_aid   = "REC_EFF_UTILITY",
    all_stats   = "REC_EFF_UTILITY",
    speed       = "REC_EFF_UTILITY",
}

local ARMOR_KEY_TO_LOC = {
    cloth   = "REC_ARMOR_CLOTH",
    leather = "REC_ARMOR_LEATHER",
    mail    = "REC_ARMOR_MAIL",
    plate   = "REC_ARMOR_PLATE",
    shield  = "REC_ARMOR_SHIELD",
}

local ARMOR_TOKEN_MAP = {
    ["ткань"] = "cloth",   ["cloth"] = "cloth",
    ["кожа"] = "leather",  ["leather"] = "leather",
    ["кольчуга"] = "mail", ["mail"] = "mail",
    ["латы"] = "plate",    ["plate"] = "plate",
    ["щит"] = "shield",    ["shield"] = "shield",
}

local WEAPON_TOKEN_MAP = {
    ["посох"] = "staff", ["staff"] = "staff",
    ["жезл"] = "wand", ["wand"] = "wand",
    ["кинжал"] = "dagger", ["dagger"] = "dagger",
    ["древковое"] = "polearm", ["polearm"] = "polearm",
    ["кистевое"] = "fist", ["fist weapon"] = "fist",
    ["лук"] = "bow", ["bow"] = "bow",
    ["арбалет"] = "crossbow", ["crossbow"] = "crossbow",
    ["огнестрельное"] = "gun", ["gun"] = "gun",
    ["метательное"] = "thrown", ["thrown"] = "thrown",
}

local cachedRecipeProfile = nil
local recipeStaticCache = {}
local craftedRecipeCache = {}
local recipeScanTip = nil

function ns.InvalidateRecipeCache()
    cachedRecipeProfile = nil
    recipeStaticCache = {}
    craftedRecipeCache = {}
end

local function GetPlayerRecipeProfile()
    if cachedRecipeProfile then
        return cachedRecipeProfile
    end
    local classFile
    if UnitClass then
        local _, cf = UnitClass("player")
        classFile = cf
    end
    classFile = classFile or "PRIEST"
    local cfg = CLASS_RECIPE_PROFILES[classFile] or CLASS_RECIPE_PROFILES.PRIEST

    local activeTree = cfg.defaultTree or 1
    local pts = ReadLiveTreePoints(classFile)
    if pts then
        local bestPts = -1
        for i = 1, 3 do
            if (pts[i] or 0) > bestPts then
                bestPts = pts[i] or 0
                activeTree = i
            end
        end
    end

    local altPrimary = {}
    for i = 1, 3 do
        if i ~= activeTree and cfg[i] and cfg[i].primary then
            for eff in pairs(cfg[i].primary) do
                altPrimary[eff] = true
            end
        end
    end

    local lvl = (UnitLevel and UnitLevel("player")) or 60
    local armorAllowed = {}
    if classFile == "PRIEST" or classFile == "MAGE" or classFile == "WARLOCK" then
        armorAllowed.cloth = true
    elseif classFile == "ROGUE" then
        armorAllowed.leather = true
    elseif classFile == "DRUID" then
        armorAllowed.leather = true
        if activeTree == 1 or activeTree == 3 then
            armorAllowed.cloth = true
        end
    elseif classFile == "HUNTER" then
        armorAllowed.mail = true
        armorAllowed.leather = true
    elseif classFile == "SHAMAN" then
        armorAllowed.mail = true
        armorAllowed.shield = true
        if lvl < 40 or activeTree == 1 or activeTree == 3 then
            armorAllowed.leather = true
        end
        if activeTree == 1 or activeTree == 3 then
            armorAllowed.cloth = true
        end
    elseif classFile == "WARRIOR" then
        armorAllowed.plate = true
        armorAllowed.shield = true
        if lvl < 40 or activeTree ~= 3 then
            armorAllowed.mail = true
            armorAllowed.leather = true
        end
    elseif classFile == "PALADIN" then
        armorAllowed.plate = true
        armorAllowed.shield = true
        if lvl < 40 or activeTree == 3 then
            armorAllowed.mail = true
            armorAllowed.leather = true
        elseif activeTree == 1 then
            armorAllowed.mail = true
            armorAllowed.leather = true
            armorAllowed.cloth = true
        end
    end

    local activeDef = cfg[activeTree] or cfg[1]
    local prim = activeDef.primary or {}
    local sec  = activeDef.secondary or {}
    if classFile == "DRUID" and activeTree == 2 and ns.GetActiveGearSpecKey then
        local okG, gSpec = pcall(ns.GetActiveGearSpecKey)
        if okG and gSpec == "DRUID_TANK" then
            prim = { stamina = true, armor_bonus = true, defense = true, agility = true }
            sec  = { strength = true, attack = true, phys_crit = true, phys_hit = true }
        end
    end
    cachedRecipeProfile = {
        classFile  = classFile,
        activeTree = activeTree,
        primary    = prim,
        secondary  = sec,
        altPrimary = altPrimary,
        armor      = armorAllowed,
        weapons    = cfg.weapons or {},
    }
    return cachedRecipeProfile
end

local function CollectTooltipLines(itemID, itemLink, merchantIndex, bag, slot)
    local lefts, rights = {}, {}
    local CTI = rawget(_G, "C_TooltipInfo")
    local data = nil
    if CTI then
        if merchantIndex and type(CTI.GetMerchantItem) == "function" then
            local ok, res = pcall(CTI.GetMerchantItem, merchantIndex)
            if ok and type(res) == "table" then data = res end
        end
        if (not data) and type(bag) == "number" and type(slot) == "number" and slot > 0 and type(CTI.GetBagItem) == "function" then
            local ok, res = pcall(CTI.GetBagItem, bag, slot)
            if ok and type(res) == "table" then data = res end
        end
        if (not data) and itemLink and type(CTI.GetHyperlink) == "function" then
            local ok, res = pcall(CTI.GetHyperlink, itemLink)
            if ok and type(res) == "table" then data = res end
        end
        if (not data) and itemID and type(CTI.GetItemByID) == "function" then
            local ok, res = pcall(CTI.GetItemByID, itemID)
            if ok and type(res) == "table" then data = res end
        end
    end
    if data and type(data.lines) == "table" and #data.lines > 0 then
        for _, ln in ipairs(data.lines) do
            table.insert(lefts, type(ln.leftText) == "string" and ln.leftText or "")
            table.insert(rights, type(ln.rightText) == "string" and ln.rightText or "")
        end
        return lefts, rights
    end

    if not recipeScanTip and CreateFrame then
        recipeScanTip = CreateFrame("GameTooltip", "MykolaRecipeScanTip", nil, "GameTooltipTemplate")
        if recipeScanTip and recipeScanTip.SetOwner then
            recipeScanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
        end
    end
    if not recipeScanTip then return lefts, rights end

    recipeScanTip:ClearLines()
    local setOk = false
    if merchantIndex and recipeScanTip.SetMerchantItem then
        setOk = pcall(recipeScanTip.SetMerchantItem, recipeScanTip, merchantIndex)
    elseif itemLink and recipeScanTip.SetHyperlink then
        setOk = pcall(recipeScanTip.SetHyperlink, recipeScanTip, itemLink)
    elseif itemID and recipeScanTip.SetItemByID then
        setOk = pcall(recipeScanTip.SetItemByID, recipeScanTip, itemID)
    end
    if not setOk then return lefts, rights end

    local num = recipeScanTip.NumLines and recipeScanTip:NumLines() or 0
    for i = 1, num do
        local lf = rawget(_G, "MykolaRecipeScanTipTextLeft" .. i)
        local rf = rawget(_G, "MykolaRecipeScanTipTextRight" .. i)
        table.insert(lefts, (lf and lf.GetText and lf:GetText()) or "")
        table.insert(rights, (rf and rf.GetText and rf:GetText()) or "")
    end
    return lefts, rights
end

local function DetectKnownInLines(lefts)
    local knownConst = ns.Utf8Lower(_G.ITEM_SPELL_KNOWN or "")
    for _, raw in ipairs(lefts or {}) do
        if type(raw) == "string" and raw ~= "" then
            local l = ns.Utf8Lower(raw)
            if (knownConst ~= "" and l == knownConst)
                or l:find("уже известно", 1, true)
                or l:find("already known", 1, true) then
                return true
            end
        end
    end
    return false
end

local function ExtractStatPower(blob, isBag)
    if type(blob) ~= "string" or blob == "" then return 0 end
    if isBag then
        local slots = tonumber(blob:match("(%d+)[%-%s]*яче") or blob:match("(%d+)[%-%s]*slot"))
        if slots and slots > 0 then return slots end
    end
    local clean = blob
        :gsub("восполняет.-за%s*%d+%s*сек%.?", " ")
        :gsub("restores.-over%s*%d+%s*sec%.?", " ")
        :gsub("%d+%s*мин%.?", " ")
        :gsub("%d+%s*сек%.?", " ")
        :gsub("%d+%s*час%S*", " ")
        :gsub("%d+%s*min%S*", " ")
        :gsub("%d+%s*sec%S*", " ")
        :gsub("%d+%s*hour%S*", " ")
        :gsub("раз в%s*%d+", " ")
        :gsub("каждые%s*%d+", " ")
        :gsub("every%s*%d+", " ")
        :gsub("per%s*%d+", " ")
        :gsub("уровня%s*%d+", " ")
        :gsub("уровней%s*%d+", " ")
        :gsub("level%s*%d+", " ")
        :gsub("%d+%s*заряд%S*", " ")
        :gsub("заряд%S*%s*%d+", " ")
        :gsub("%d+%s*charge%S*", " ")
        :gsub("%(%d+%)", " ")
    local best = 0
    for n in clean:gmatch("на%s*(%d+)") do
        local v = tonumber(n) or 0
        if v <= 5000 and v > best then best = v end
    end
    for n in clean:gmatch("%+(%d+)") do
        local v = tonumber(n) or 0
        if v <= 5000 and v > best then best = v end
    end
    for n in clean:gmatch("by%s*(%d+)") do
        local v = tonumber(n) or 0
        if v <= 5000 and v > best then best = v end
    end
    for n in clean:gmatch("to%s*(%d+)") do
        local v = tonumber(n) or 0
        if v <= 5000 and v > best then best = v end
    end
    for n in clean:gmatch("(%d+)%s*ед%.") do
        local v = tonumber(n) or 0
        if v <= 5000 and v > best then best = v end
    end
    if best == 0 then
        for n in clean:gmatch("(%d+)") do
            local v = tonumber(n) or 0
            if v <= 5000 and v > best then best = v end
        end
    end
    return best
end

local function ParseRecipeStatic(lefts, rights, skillLine, itemName)
    local isPending = false
    if #lefts <= 2 then
        for _, raw in ipairs(lefts) do
            local low = ns.Utf8Lower(raw)
            if low:find("получение сведен", 1, true) or low:find("retrieving item", 1, true) then
                isPending = true
                break
            end
        end
    end
    if #lefts == 0 or isPending then
        return nil, true
    end

    local isCraftGear = (skillLine == ns.SKILL.TAILORING or skillLine == ns.SKILL.LEATHERWORKING
        or skillLine == ns.SKILL.BLACKSMITHING or skillLine == ns.SKILL.ENGINEERING)

    local armorType, weaponType, isBag, reqSkill = nil, nil, false, nil
    local stats = {}

    local fullLower = {}
    for idx, rawL in ipairs(lefts) do
        local l = ns.Utf8Lower(rawL or "")
        local r = ns.Utf8Lower((rights and rights[idx]) or "")

        if not reqSkill then
            local rk = l:match("%((%d+)%)")
            if rk and (l:find("требуется", 1, true) or l:find("requires", 1, true)) then
                reqSkill = tonumber(rk)
            end
        end

        if isCraftGear then
            if r ~= "" then
                if ARMOR_TOKEN_MAP[r] then
                    armorType = ARMOR_TOKEN_MAP[r]
                elseif WEAPON_TOKEN_MAP[r] then
                    weaponType = WEAPON_TOKEN_MAP[r]
                elseif r == "меч" or r == "sword" then
                    weaponType = (l:find("двуруч", 1, true) or l:find("two%-hand")) and "sword_2h" or "sword_1h"
                elseif r == "топор" or r == "axe" then
                    weaponType = (l:find("двуруч", 1, true) or l:find("two%-hand")) and "axe_2h" or "axe_1h"
                elseif r == "дробящее" or r == "mace" then
                    weaponType = (l:find("двуруч", 1, true) or l:find("two%-hand")) and "mace_2h" or "mace_1h"
                end
            end
            if l:find("сумка", 1, true) or l:find("ячеек", 1, true) or l:find("подсумок", 1, true)
                or l:find("колчан", 1, true) or l:find("slot bag", 1, true) or l:find("quiver", 1, true)
                or l:find("ammo pouch", 1, true) then
                isBag = true
            end
        end

        -- Skip reagent list lines ("Требуется: Рулон ткани (4), ...", "Реагенты: ...") for stat extraction
        local isSkillReqLine = l:match("^требуется:%s*[^,]+%(%d+%)%s*$") or l:match("^requires%s+[^,]+%(%d+%)%s*$")
        local isReagentList = (l:find("^реагенты:") or l:find("^reagents:"))
            or ((not isSkillReqLine) and (l:find("^требуется:") or l:find("^requires ")))
        if idx > 1 and not isReagentList then
            table.insert(fullLower, l)
        end
    end

    if not isBag and type(itemName) == "string" then
        local nm = ns.Utf8Lower(itemName)
        if nm:find("сумк", 1, true) or nm:find("подсумок", 1, true) or nm:find("колчан", 1, true)
            or nm:find(" bag", 1, true) or nm:find("quiver", 1, true) or nm:find("pouch", 1, true) then
            isBag = true
        end
    end

    local blob = table.concat(fullLower, "\n")

    if blob:find("исцел", 1, true) or blob:find("лечащ", 1, true)
        or blob:find("эффективность лечени", 1, true) or blob:find("и лечени", 1, true)
        or blob:find("healing", 1, true) then
        stats.healing = true
    end
    if blob:find("темной магии", 1, true) or blob:find("тёмной магии", 1, true) or blob:find("shadow damage", 1, true)
        or blob:find("shadow spell", 1, true) or blob:find("магии тьмы", 1, true) then
        stats.shadow = true
    end
    if blob:find("магии огня", 1, true) or blob:find("урона от огня", 1, true) or blob:find("урону от огня", 1, true)
        or blob:find("fire damage", 1, true) or blob:find("fire spell", 1, true) then
        stats.fire = true
    end
    if blob:find("магии льда", 1, true) or blob:find("урона от льда", 1, true) or blob:find("урону от льда", 1, true)
        or blob:find("frost damage", 1, true) or blob:find("frost spell", 1, true) then
        stats.frost = true
    end
    if blob:find("тайной магии", 1, true) or blob:find("arcane damage", 1, true) or blob:find("arcane spell", 1, true) then
        stats.arcane = true
    end
    if blob:find("сил природы", 1, true) or blob:find("силы природы", 1, true) or blob:find("магии природы", 1, true)
        or blob:find("nature damage", 1, true) or blob:find("nature spell", 1, true) then
        stats.nature = true
    end
    if blob:find("светлой магии", 1, true) or blob:find("магии света", 1, true)
        or blob:find("holy damage", 1, true) or blob:find("holy spell", 1, true) then
        stats.holy = true
    end
    if blob:find("силу заклинаний", 1, true) or blob:find("силы заклинаний", 1, true) or blob:find("силе заклинаний", 1, true)
        or blob:find("урон от заклинаний", 1, true) or blob:find("урону от заклинаний", 1, true)
        or blob:find("урона от магических", 1, true) or blob:find("урону от магических", 1, true)
        or blob:find("магических заклинан", 1, true) or blob:find("spell damage", 1, true)
        or blob:find("spell power", 1, true) or blob:find("magical damage", 1, true) then
        stats.spell = true
    end
    if blob:find("критического удара заклинан", 1, true) or blob:find("критический удар заклинан", 1, true)
        or blob:find("spell critical", 1, true) then
        stats.spell_crit = true
    elseif blob:find("критического удара", 1, true) or blob:find("critical strike", 1, true) then
        stats.phys_crit = true
    end
    if blob:find("меткости заклинан", 1, true) or blob:find("меткость заклинан", 1, true) or blob:find("spell hit", 1, true) then
        stats.spell_hit = true
    elseif blob:find("меткост", 1, true) or blob:find("chance to hit", 1, true) or blob:find("hit rating", 1, true) then
        stats.phys_hit = true
    end
    if blob:find("к интеллекту", 1, true) or blob:find("интеллект", 1, true) or blob:find("intellect", 1, true)
        or blob:match("%+%d+%s*к мане") or blob:match("%+%d+%s*маны") or blob:match("%+%d+%s*mana") then
        stats.intellect = true
    end
    if blob:find("все характеристики", 1, true) or blob:find("всех характеристик", 1, true)
        or blob:find("к характеристикам", 1, true) or blob:find("all stats", 1, true) then
        stats.all_stats = true
    end
    if (blob:find("скорост", 1, true) and (blob:find("бега", 1, true) or blob:find("передвижен", 1, true)))
        or blob:find("movement speed", 1, true) or blob:find("minor speed", 1, true) then
        stats.speed = true
    end
    if blob:find("к духу", 1, true) or blob:find("духа", 1, true) or blob:find("дух повыш", 1, true)
        or blob:find("дух увелич", 1, true) or blob:match("%+%d+%s*дух")
        or (" " .. blob .. " "):match("[%s%p]дух[%s%p]") or blob:find("spirit", 1, true) then
        stats.spirit = true
    end
    local hasMp5Tick = blob:find("раз в 5", 1, true) or blob:find("каждые 5", 1, true)
        or blob:find("per 5", 1, true) or blob:find("every 5", 1, true)
    if hasMp5Tick
        or (skillLine ~= ns.SKILL.COOKING and (blob:find("восполн", 1, true) or blob:find("восстанав", 1, true)) and blob:find("ман", 1, true))
        or (skillLine ~= ns.SKILL.COOKING and blob:find("restores", 1, true) and blob:find("mana", 1, true)) then
        stats.mp5 = true
    end
    if blob:find("выносливост", 1, true) or blob:find("stamina", 1, true)
        or blob:match("%+%d+%s*к здоровью") or blob:match("%+%d+%s*health") then
        stats.stamina = true
    end
    if blob:find("к ловкости", 1, true) or blob:find("ловкост", 1, true) or blob:find("agility", 1, true) then
        stats.agility = true
    end
    if blob:find("силы атаки", 1, true) or blob:find("силу атаки", 1, true) or blob:find("силе атаки", 1, true)
        or blob:find("урон от оруж", 1, true) or blob:find("урону от оруж", 1, true) or blob:find("урона от оруж", 1, true)
        or blob:find("attack power", 1, true) or blob:find("weapon damage", 1, true) then
        stats.attack = true
        if blob:find("дальнего боя", 1, true) or blob:find("ranged attack", 1, true) then
            stats.ranged = true
        end
    end
    -- Strip multi-word "сил... заклинаний/атаки/природы/исцеления" explicitly (UTF-8 safe in Lua 5.1!)
    local noMultiStr = blob
        :gsub("силы заклинаний", " ")
        :gsub("силе заклинаний", " ")
        :gsub("силу заклинаний", " ")
        :gsub("сила заклинаний", " ")
        :gsub("силы атаки", " ")
        :gsub("силе атаки", " ")
        :gsub("силу атаки", " ")
        :gsub("сила атаки", " ")
        :gsub("силы природы", " ")
        :gsub("силе природы", " ")
        :gsub("сил природы", " ")
        :gsub("силы исцеления", " ")
        :gsub("силе исцеления", " ")
        :gsub("силу исцеления", " ")
    local paddedStr = " " .. noMultiStr .. " "
    if noMultiStr:find("к силе", 1, true)
        or noMultiStr:match("%+%d+%s*силе")
        or noMultiStr:match("%+%d+%s*силы")
        or noMultiStr:match("%+%d+%s*сила")
        or noMultiStr:match("%+%d+%s*сил[ %p]")
        or paddedStr:find(" сила ", 1, true)
        or paddedStr:find(" силу ", 1, true)
        or paddedStr:find(" силе ", 1, true)
        or noMultiStr:find("strength", 1, true) then
        stats.strength = true
    end
    if blob:find("к защите", 1, true) or blob:find("уклонен", 1, true) or blob:find("парирован", 1, true)
        or blob:find("defense", 1, true) or blob:find("dodge", 1, true) or blob:find("parry", 1, true) then
        stats.defense = true
    end
    if blob:find("блокирован", 1, true) or blob:find("block", 1, true) then
        stats.block = true
    end
    if blob:match("%+%d+.-брон") or blob:find("увеличивает броню", 1, true) or blob:find("дополнит", 1, true) and blob:find("брон", 1, true)
        or blob:match("%+%d+%s*armor") or blob:find("increases armor", 1, true) then
        stats.armor_bonus = true
    end
    if skillLine == ns.SKILL.COOKING and (blob:find("участник", 1, true) or blob:find("групп", 1, true) or blob:find("party", 1, true) or blob:find("raid", 1, true)) then
        stats.feast = true
    end
    if skillLine == ns.SKILL.FIRST_AID then
        stats.first_aid = true
    end

    return {
        skillLine  = skillLine,
        reqSkill   = reqSkill,
        armorType  = armorType,
        weaponType = weaponType,
        isBag      = isBag,
        stats      = stats,
        power      = ExtractStatPower(blob, isBag),
    }, false
end

-- Fallback skillLine detection for WoW Forever custom/Book recipes (subClassID == 0)
local function DetectSkillLineFromRecipe(itemID, lefts)
    local fi = ns.FOREVER_ITEMS and ns.FOREVER_ITEMS[itemID]
    if fi and fi.prof and fi.prof > 0 then
        return fi.prof
    end
    for _, raw in ipairs(lefts or {}) do
        if type(raw) == "string" and raw ~= "" then
            local l = ns.Utf8Lower(raw)
            if l:find("требуется", 1, true) or l:find("requires", 1, true) then
                if l:find("кулинар", 1, true) or l:find("cooking", 1, true) then return ns.SKILL.COOKING end
                if l:find("наложение чар", 1, true) or l:find("enchanting", 1, true) then return ns.SKILL.ENCHANTING end
                if l:find("портняж", 1, true) or l:find("tailoring", 1, true) then return ns.SKILL.TAILORING end
                if l:find("алхим", 1, true) or l:find("alchemy", 1, true) then return ns.SKILL.ALCHEMY end
                if l:find("кузнеч", 1, true) or l:find("blacksmithing", 1, true) then return ns.SKILL.BLACKSMITHING end
                if l:find("кожевн", 1, true) or l:find("leatherworking", 1, true) then return ns.SKILL.LEATHERWORKING end
                if l:find("инженер", 1, true) or l:find("engineering", 1, true) then return ns.SKILL.ENGINEERING end
                if l:find("первая помощь", 1, true) or l:find("first aid", 1, true) then return ns.SKILL.FIRST_AID end
            end
        end
    end
    return nil
end

function ns.EvaluateRecipeForPlayer(itemID, itemLink, merchantIndex, tooltipLinesOverride, bag, slot)
    if not itemID then return nil end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return nil end
    local _, _, _, _, _, classID, subClassID = getInstant(itemLink or itemID)
    local recipeClass = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID ~= recipeClass then return nil end

    local lefts, rights
    local function EnsureLines()
        if lefts then return lefts, rights end
        if type(tooltipLinesOverride) == "table" and #tooltipLinesOverride > 0 then
            lefts = {}
            rights = {}
            for _, row in ipairs(tooltipLinesOverride) do
                if type(row) == "table" then
                    table.insert(lefts, row[1] or "")
                    table.insert(rights, row[2] or "")
                elseif type(row) == "string" then
                    table.insert(lefts, row)
                    table.insert(rights, "")
                end
            end
        else
            lefts, rights = CollectTooltipLines(itemID, itemLink, merchantIndex, bag, slot)
        end
        return lefts, rights
    end

    local skillLine = subClassID and RECIPE_SUBCLASS_TO_SKILL[subClassID]
    if not skillLine then
        EnsureLines()
        skillLine = DetectSkillLineFromRecipe(itemID, lefts)
    end
    if not skillLine then return nil end

    EnsureLines()

    local known = DetectKnownInLines(lefts)
    local parsed = recipeStaticCache[itemID]
    local pending = false
    if not parsed then
        local getName = C_Item and C_Item.GetItemNameByID
        local itemName = (getName and getName(itemID)) or (GetItemInfo and GetItemInfo(itemID)) or nil
        parsed, pending = ParseRecipeStatic(lefts, rights, skillLine, itemName)
        if parsed and not pending then
            recipeStaticCache[itemID] = parsed
        elseif pending and C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, itemID)
        end
    end

    local profRanks = ns.GetProfRanksSnapshot and ns.GetProfRanksSnapshot() or {}
    local profRank = profRanks[skillLine] or 0
    local ownProf = profRank > 0
    local profName = ns.GetProfessionDisplayName and ns.GetProfessionDisplayName(skillLine) or ""

    if not parsed then
        return {
            tier      = F_TIER.NONE,
            rawTier   = F_TIER.NONE,
            skillLine = skillLine,
            profName  = profName,
            ownProf   = ownProf,
            profRank  = profRank,
            known     = known,
            pending   = pending,
        }
    end

    local profile = GetPlayerRecipeProfile()
    local wrongArmor = false
    if parsed.armorType and not profile.armor[parsed.armorType] then
        wrongArmor = true
    elseif parsed.weaponType and not profile.weapons[parsed.weaponType] then
        wrongArmor = true
    end

    local rawTier = F_TIER.NONE
    local bestStat = nil
    if not wrongArmor then
        for st in pairs(parsed.stats) do
            local t = F_TIER.NONE
            if st == "all_stats" then
                t = F_TIER.PRIMARY
            elseif st == "speed" then
                t = F_TIER.SECONDARY
            elseif profile.primary[st] then
                t = F_TIER.PRIMARY
            elseif profile.altPrimary[st] then
                t = F_TIER.ALT_SPEC
            elseif st == "feast" then
                t = F_TIER.FEAST
            elseif profile.secondary[st] or st == "first_aid" then
                t = F_TIER.SECONDARY
            end
            if t > rawTier then
                rawTier = t
                bestStat = st
            end
        end
        if rawTier == F_TIER.NONE and parsed.isBag then
            rawTier = F_TIER.SECONDARY
            bestStat = "bag"
        end
    end

    local s = ns.EnsureSettings and ns.EnsureSettings()
    local onlyOwn = not s or (s.recipeOnlyOwnProfs ~= false)

    local cornerTier = rawTier
    if known or wrongArmor or (onlyOwn and not ownProf) then
        cornerTier = F_TIER.NONE
    end

    return {
        tier        = cornerTier,
        rawTier     = rawTier,
        skillLine   = skillLine,
        profName    = profName,
        ownProf     = ownProf,
        profRank    = profRank,
        reqSkill    = parsed.reqSkill,
        known       = known,
        wrongArmor  = wrongArmor,
        armorType   = parsed.armorType,
        matchedStat = bestStat and RECIPE_STAT_LOC_KEYS[bestStat] or nil,
        armorLocKey = parsed.armorType and ARMOR_KEY_TO_LOC[parsed.armorType] or nil,
        weaponType  = parsed.weaponType,
        isBag       = parsed.isBag,
        pending     = pending,
    }
end

-- Evaluate an already-learned crafted recipe (by recipeID) for Blizzard's ProfessionsFrame list.
-- Handles output items (Gear/Consumables/Cooking) AND pure spell enchants without an output item.
function ns.EvaluateCraftedRecipeForPlayer(recipeID, recipeInfo, schematic)
    if not recipeID then return nil end

    if not schematic and C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic then
        local okS, sch = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
        if okS and type(sch) == "table" then schematic = sch end
    end

    local skillLine = 0
    if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
        local okB, bi = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if okB and type(bi) == "table" then
            skillLine = bi.parentProfessionID or bi.professionID or 0
        end
    end

    local catID = (recipeInfo and recipeInfo.categoryID) or 0
    local outputItemID = schematic and schematic.outputItemID
    local equipSlot = ""
    local itemClassID = nil
    if outputItemID then
        local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInstant then
            local _, _, _, eq, _, cID = getInstant(outputItemID)
            equipSlot = eq or ""
            itemClassID = cID
        end
    end
    if equipSlot == "INVTYPE_ROBE" then
        equipSlot = "INVTYPE_CHEST"
    elseif equipSlot == "INVTYPE_NON_EQUIP" or equipSlot == "INVTYPE_NON_EQUIP_IGNORE" then
        equipSlot = ""
    end

    local ilvl = 0
    if outputItemID then
        if C_Item and C_Item.GetDetailedItemLevelInfo then
            local okL, lv = pcall(C_Item.GetDetailedItemLevelInfo, outputItemID)
            if okL and type(lv) == "number" then ilvl = lv end
        elseif GetDetailedItemLevelInfo then
            local okL, lv = pcall(GetDetailedItemLevelInfo, outputItemID)
            if okL and type(lv) == "number" then ilvl = lv end
        end
        if ilvl == 0 and GetItemInfo then
            local _, _, _, lv = GetItemInfo(outputItemID)
            ilvl = tonumber(lv) or 0
        end
    end

    if outputItemID and ns.FOOD_EFFECTS and ns.FOOD_EFFECTS[outputItemID] and ns.EvaluateFoodForPlayer then
        local fRes = ns.EvaluateFoodForPlayer(outputItemID, true)
        local fTier = (type(fRes) == "table" and fRes.tier) or F_TIER.NONE
        if fTier <= F_TIER.NONE then
            return { tier = F_TIER.NONE, pending = false }
        end
        local bestEff = (type(fRes) == "table" and fRes.bestEff) or "spell"
        local foodCacheKey = "FOOD:" .. tostring(outputItemID)
        local fCached = craftedRecipeCache[foodCacheKey]
        local foodPower, foodPending, foodMp5 = 0, false, false
        if type(fCached) == "table" then
            foodPower = fCached.power or 0
            foodMp5 = fCached.isMp5 == true
        else
            local lefts = CollectTooltipLines(outputItemID, nil, nil, nil, nil)
            if #lefts <= 2 then
                for _, raw in ipairs(lefts) do
                    local low = ns.Utf8Lower(raw)
                    if low:find("получение сведен", 1, true) or low:find("retrieving item", 1, true) then
                        foodPending = true
                        break
                    end
                end
            end
            if #lefts == 0 then foodPending = true end
            if foodPending then
                if C_Item and C_Item.RequestLoadItemDataByID then
                    pcall(C_Item.RequestLoadItemDataByID, outputItemID)
                end
            else
                local body = {}
                for idx = 2, #lefts do
                    table.insert(body, ns.Utf8Lower(lefts[idx] or ""))
                end
                local blob = table.concat(body, "\n")
                foodPower = ExtractStatPower(blob, false)
                foodMp5 = (blob:find("раз в 5", 1, true) or blob:find("каждые 5", 1, true)
                    or blob:find("every 5", 1, true) or blob:find("per 5", 1, true)) and true or false
                craftedRecipeCache[foodCacheKey] = { power = foodPower, isMp5 = foodMp5 }
            end
        end
        local statGroup = foodMp5 and "food_mp5" or tostring(bestEff)
        local gk = "COOKING:FOOD:" .. statGroup
        local locKey = foodMp5 and "REC_EFF_MP5" or (RECIPE_STAT_LOC_KEYS[bestEff] or FOOD_EFFECT_LOC_KEYS[bestEff])
        return {
            tier         = fTier,
            stat         = locKey,
            bestStat     = statGroup,
            groupKey     = gk,
            score        = (foodPower or 0) * 100 + (ilvl or 0),
            ilvl         = ilvl or 0,
            isGear       = false,
            outputItemID = outputItemID,
            pending      = foodPending,
        }
    end

    local cacheKey = tostring(skillLine) .. ":" .. tostring(recipeID) .. ":" .. tostring(outputItemID or 0)
    local parsed = craftedRecipeCache[cacheKey]
    local pending = false

    if parsed == false then
        return { tier = F_TIER.NONE, pending = false }
    end

    if not parsed then
        if outputItemID then
            local lefts, rights = CollectTooltipLines(outputItemID, nil, nil, nil, nil)
            local getName = C_Item and C_Item.GetItemNameByID
            local itemName = (getName and getName(outputItemID)) or (GetItemInfo and GetItemInfo(outputItemID))
                or (recipeInfo and recipeInfo.name) or (schematic and schematic.name) or nil
            parsed, pending = ParseRecipeStatic(lefts, rights, skillLine, itemName)
            if pending and C_Item and C_Item.RequestLoadItemDataByID then
                pcall(C_Item.RequestLoadItemDataByID, outputItemID)
            end
        else
            local rName = (recipeInfo and recipeInfo.name) or (schematic and schematic.name) or ""
            local desc = ""
            if C_TradeSkillUI and C_TradeSkillUI.GetRecipeDescription then
                local okD, d = pcall(C_TradeSkillUI.GetRecipeDescription, recipeID)
                if okD and type(d) == "string" then desc = d end
            end
            if desc == "" and C_Spell and C_Spell.GetSpellDescription then
                local okD, d = pcall(C_Spell.GetSpellDescription, recipeID)
                if okD and type(d) == "string" then desc = d end
            elseif desc == "" and GetSpellDescription then
                local okD, d = pcall(GetSpellDescription, recipeID)
                if okD and type(d) == "string" then desc = d end
            end
            if rName ~= "" or desc ~= "" then
                -- Keep idx 1 placeholder so ParseRecipeStatic scans BOTH recipe name and full description
                local lefts = { "", rName, desc }
                local rights = { "", "", "" }
                parsed, pending = ParseRecipeStatic(lefts, rights, skillLine, rName)
            end
        end

        if parsed and not pending then
            craftedRecipeCache[cacheKey] = parsed
        elseif not pending then
            craftedRecipeCache[cacheKey] = false
        end
    end

    if not parsed then
        return { tier = F_TIER.NONE, outputItemID = outputItemID, pending = pending }
    end

    local profile = GetPlayerRecipeProfile()
    if (parsed.armorType and not profile.armor[parsed.armorType])
        or (parsed.weaponType and not profile.weapons[parsed.weaponType]) then
        return { tier = F_TIER.NONE, wrongArmor = true, outputItemID = outputItemID, pending = pending }
    end

    local rawTier = F_TIER.NONE
    local bestStat = nil
    for st in pairs(parsed.stats) do
        local t = F_TIER.NONE
        if st == "all_stats" then
            t = F_TIER.PRIMARY
        elseif st == "speed" then
            t = F_TIER.SECONDARY
        elseif profile.primary[st] then
            t = F_TIER.PRIMARY
        elseif profile.altPrimary[st] then
            t = F_TIER.ALT_SPEC
        elseif st == "feast" then
            t = F_TIER.FEAST
        elseif profile.secondary[st] or st == "first_aid" then
            t = F_TIER.SECONDARY
        end
        if t > rawTier then
            rawTier = t
            bestStat = st
        end
    end
    local isBag = parsed.isBag or (equipSlot == "INVTYPE_BAG")
    if rawTier == F_TIER.NONE and isBag then
        rawTier = F_TIER.SECONDARY
        bestStat = "bag"
    end

    if rawTier <= F_TIER.NONE then
        return { tier = F_TIER.NONE, outputItemID = outputItemID, pending = pending }
    end

    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local isGear = (not isBag) and (equipSlot ~= "") and (itemClassID == armorClassID or itemClassID == weaponClassID)
    local power = parsed.power or 0
    local groupSlot = isBag and "BAG" or (isGear and equipSlot or "NONE")
    local groupCat = catID
    local groupStat = isBag and "bag" or (bestStat or "none")
    local score = isGear and ((ilvl or 0) * 100 + power) or (power * 100 + (ilvl or 0))

    return {
        tier         = rawTier,
        stat         = RECIPE_STAT_LOC_KEYS[bestStat] or FOOD_EFFECT_LOC_KEYS[bestStat],
        bestStat     = bestStat,
        groupKey     = tostring(groupCat) .. ":" .. groupSlot .. ":" .. tostring(groupStat),
        score        = score,
        ilvl         = ilvl or 0,
        isGear       = isGear,
        outputItemID = outputItemID,
        pending      = pending,
    }
end
