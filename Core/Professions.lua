-- Core/Professions.lua: Live WoW Forever 16001 GetProfessions() reader & summary
local _, ns = ...

local DISPLAY_ORDER = {
    ns.SKILL.COOKING,
    ns.SKILL.ENCHANTING,
    ns.SKILL.TAILORING,
    ns.SKILL.FIRST_AID,
    ns.SKILL.ALCHEMY,
    ns.SKILL.BLACKSMITHING,
    ns.SKILL.ENGINEERING,
    ns.SKILL.LEATHERWORKING,
    ns.SKILL.HERBALISM,
    ns.SKILL.MINING,
    ns.SKILL.SKINNING,
    ns.SKILL.FISHING,
}

function ns.ReadProfessions()
    local profByLine   = {}
    local skillsByName = {}
    local isLive       = false

    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        local n = select("#", GetProfessions())
        for i = 1, n do
            local idx = slots[i]
            if idx then
                local ok, name, _, rank, maxRank, _, _, skillLine = pcall(GetProfessionInfo, idx)
                if ok and name and skillLine then
                    isLive = true
                    profByLine[skillLine] = { name = name, rank = rank or 0, max = maxRank or 0 }
                    skillsByName[name]    = { rank = rank or 0, max = maxRank or 0, line = skillLine }
                end
            end
        end
    end

    if not isLive and GetNumSkillLines and GetSkillLineInfo then
        local total = GetNumSkillLines() or 0
        for s = 1, total do
            local skillName, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(s)
            if skillName and not isHeader then
                local line = ns.SKILL_NAME_TO_LINE[skillName]
                skillsByName[skillName] = { rank = rank or 0, max = maxRank or 0, line = line }
                if line then
                    isLive = true
                    profByLine[line] = { name = skillName, rank = rank or 0, max = maxRank or 0 }
                end
            end
        end
    end

    -- Fallback when live API is unavailable (e.g. early login / logout):
    -- Merge saved profByLine + skills so MealbookChar Cooking NEVER wipes out other professions!
    if not isLive and MykolaCharacterData then
        if type(MykolaCharacterData.profByLine) == "table" then
            for lineID, c in pairs(MykolaCharacterData.profByLine) do
                if type(c) == "table" and not profByLine[lineID] then
                    profByLine[lineID] = { name = c.name, rank = c.rank or 0, max = c.max or 0 }
                end
            end
        end
        if type(MykolaCharacterData.skills) == "table" then
            for sName, c in pairs(MykolaCharacterData.skills) do
                if type(c) == "table" and c.line and not profByLine[c.line] then
                    profByLine[c.line] = { name = sName, rank = c.rank or 0, max = c.max or 0 }
                end
            end
        end
    end

    if not profByLine[ns.SKILL.COOKING] and MealbookChar and MealbookChar.skill and (MealbookChar.skill.rank or 0) > 0 then
        profByLine[ns.SKILL.COOKING] = {
            name = ns.L("PROF_NAME_185"),
            rank = MealbookChar.skill.rank or 0,
            max  = MealbookChar.skill.max or 0,
        }
    end

    return profByLine, skillsByName, isLive
end

function ns.GetProfRanksSnapshot()
    local profByLine = ns.ReadProfessions()
    local ranks = {}
    if next(profByLine) ~= nil then
        for lineID, p in pairs(profByLine) do
            ranks[lineID] = p.rank or 0
        end
        return ranks
    end

    if MykolaCharacterData then
        if type(MykolaCharacterData.profByLine) == "table" then
            for lineID, c in pairs(MykolaCharacterData.profByLine) do
                if type(c) == "table" then
                    ranks[lineID] = c.rank or 0
                end
            end
        end
        if not ranks[ns.SKILL.COOKING] and (MykolaCharacterData.cookingRank or 0) > 0 then
            ranks[ns.SKILL.COOKING] = MykolaCharacterData.cookingRank
        end
    end
    return ranks
end

function ns.GetProfRank(skillLine)
    local profByLine = ns.ReadProfessions()
    if next(profByLine) ~= nil then
        local p = profByLine[skillLine]
        if p then
            return p.rank or 0, p.max or 0, p.name
        end
        return 0, 0, nil
    end

    if MykolaCharacterData then
        if type(MykolaCharacterData.profByLine) == "table" and MykolaCharacterData.profByLine[skillLine] then
            local c = MykolaCharacterData.profByLine[skillLine]
            return c.rank or 0, c.max or 0, c.name
        end
        if skillLine == ns.SKILL.COOKING then
            return MykolaCharacterData.cookingRank or 0, MykolaCharacterData.cookingMax or 0, (ns.L and ns.L("PROF_CALC_COOKING")) or "Cooking"
        end
    end
    return 0, 0, nil
end

function ns.GetLocalizedProfName(skillLine, fallbackName, compact)
    local lineID = tonumber(skillLine)
    local lang = ns.GetLang and ns.GetLang() or "uk"
    local loc = ns.Locales and (ns.Locales[lang] or ns.Locales.en)
    local enLoc = ns.Locales and ns.Locales.en
    if lineID then
        if compact then
            local sk = "PROF_SHORT_" .. tostring(lineID)
            local s = (loc and loc[sk]) or (enLoc and enLoc[sk])
            if s and s ~= "" then return s end
        end
        local fk = "PROF_NAME_" .. tostring(lineID)
        local f = (loc and loc[fk]) or (enLoc and enLoc[fk])
        if f and f ~= "" then return f end
    end
    return fallbackName or (lineID and ("Prof #" .. tostring(lineID))) or "?"
end

function ns.GetProfTooltipLines()
    local profByLine = ns.ReadProfessions()
    if next(profByLine) == nil and MykolaCharacterData and type(MykolaCharacterData.profByLine) == "table" then
        profByLine = MykolaCharacterData.profByLine
    end
    local lines, seen = {}, {}
    local function Add(lineID, p)
        if not p or seen[lineID] then return end
        seen[lineID] = true
        table.insert(lines, {
            lineID = lineID,
            name   = ns.GetLocalizedProfName(lineID, p.name, false),
            rank   = p.rank or 0,
            max    = p.max or 0,
        })
    end
    for _, lineID in ipairs(DISPLAY_ORDER) do Add(lineID, profByLine[lineID]) end
    for lineID, p in pairs(profByLine) do Add(lineID, p) end
    return lines
end

function ns.GetPrimaryProfSummary(plainText, compactMode)
    local profByLine = ns.ReadProfessions()
    if next(profByLine) == nil and MykolaCharacterData and type(MykolaCharacterData.profByLine) == "table" then
        profByLine = MykolaCharacterData.profByLine
    end

    local parts = {}
    local seen = {}
    local useCompact = (compactMode == true) and (not plainText)
    local function AddLine(lineID, p)
        if not p or seen[lineID] then return end
        seen[lineID] = true
        local disp = ns.GetLocalizedProfName(lineID, p.name, useCompact)
        if plainText then
            table.insert(parts, string.format("%s %d/%d", disp, p.rank or 0, p.max or 0))
        elseif useCompact then
            table.insert(parts, string.format("%s |cffffffff%d|r", disp, p.rank or 0))
        else
            table.insert(parts, string.format("%s |cffffffff%d/%d|r", disp, p.rank or 0, p.max or 0))
        end
    end

    for _, lineID in ipairs(DISPLAY_ORDER) do
        AddLine(lineID, profByLine[lineID])
    end
    for lineID, p in pairs(profByLine) do
        AddLine(lineID, p)
    end

    if #parts == 0 then
        return plainText and "None" or ns.L("NO_PROFS")
    end
    return table.concat(parts, plainText and ", " or "  •  ")
end
