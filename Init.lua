-- Init.lua: Shared namespace, constants, container helpers, localization, and settings
local ADDON_NAME, ns = ...

ns.ADDON_NAME = ADDON_NAME
ns.VERSION    = "5.2.3"

ns.SKILL = {
    COOKING        = 185,
    ENCHANTING     = 333,
    TAILORING      = 197,
    FIRST_AID      = 129,
    FISHING        = 356,
    ALCHEMY        = 171,
    HERBALISM      = 182,
    BLACKSMITHING  = 164,
    ENGINEERING    = 202,
    MINING         = 186,
    LEATHERWORKING = 165,
    SKINNING       = 393,
}

ns.MAX_PROF_SKILL = 300

-- Skill-up difficulty levels (matching WoW TradeSkill UI)
ns.DIFF = {
    NONE   = 0, -- Grey / maxed / not usable by player's professions
    GREEN  = 1, -- Easy (low skill-up chance)
    YELLOW = 2, -- Medium (good skill-up chance)
    ORANGE = 3, -- Optimal (guaranteed skill-up right now)
    FUTURE = 4, -- Needed soon/later for a profession player owns (rank < minLearn)
}

-- Border colors matching WoW profession recipe probability: green / yellow / orange-red
ns.DIFF_COLORS = {
    [ns.DIFF.ORANGE] = { 1.00, 0.36, 0.10, 0.96 }, -- Orange-red (optimal)
    [ns.DIFF.FUTURE] = { 1.00, 0.36, 0.10, 0.72 }, -- Slightly softer orange-red (upcoming optimal)
    [ns.DIFF.YELLOW] = { 1.00, 0.86, 0.10, 0.96 }, -- Yellow (medium)
    [ns.DIFF.GREEN]  = { 0.25, 0.85, 0.28, 0.96 }, -- Green (easy)
}

-- Corner marker tiers & colors for class/spec-relevant food and cooking ingredients
ns.FOOD_TIER = {
    NONE      = 0,
    SECONDARY = 1, -- Helpful utility stat (Int/Spi/etc.)
    FEAST     = 2, -- Group / Raid feast dish or ingredient
    ALT_SPEC  = 3, -- Top stat for another spec of the player's class
    PRIMARY   = 4, -- Best stat for the player's currently active spec
}

ns.FOOD_TIER_COLORS = {
    [ns.FOOD_TIER.PRIMARY]   = { 0.12, 0.90, 1.00, 1.00 }, -- Bright Cyan (Active spec top)
    [ns.FOOD_TIER.ALT_SPEC]  = { 0.78, 0.45, 1.00, 1.00 }, -- Violet (Alt spec top)
    [ns.FOOD_TIER.FEAST]     = { 1.00, 0.78, 0.14, 1.00 }, -- Gold / Amber (Group/Raid Feast)
    [ns.FOOD_TIER.SECONDARY] = { 0.55, 0.76, 0.96, 0.95 }, -- Soft Blue (Helpful utility stat)
}

-- Bottom-Left corner marker tiers & colors for leftover / forgotten quest items
ns.QUEST_TAIL_TIER = {
    NONE      = 0,
    FORGOTTEN = 1, -- Yellow: quest item from unaccepted / abandoned non-repeatable quest
    TAIL      = 2, -- Red: 100% completed quest leftover (safe to delete)
}

ns.QUEST_TAIL_COLORS = {
    [ns.QUEST_TAIL_TIER.FORGOTTEN] = { 1.00, 0.80, 0.16, 1.00 }, -- Yellow-Amber
    [ns.QUEST_TAIL_TIER.TAIL]      = { 1.00, 0.22, 0.18, 1.00 }, -- Bright Red
}

-- Top-Left mini-square colors for Dual-Spec Best-Owned Gear Markers
ns.GEAR_SPEC_COLORS = {
    ACTIVE     = { 0.12, 0.90, 1.00, 1.00 }, -- Bright Cyan (Active Spec best)
    OFF        = { 0.78, 0.45, 1.00, 1.00 }, -- Violet (Off-Spec best)
    FUTURE_RIM = { 1.00, 0.80, 0.18, 1.00 }, -- Gold 1px rim for future upgrades (reqLvl > playerLvl)
}

ns.REAGENT_BAG = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5

-- Subtle inner-slot background tints for specialty containers (ReagentBag & profession/ammo bags)
ns.BAG_REAGENT_TINT = { 0.10, 0.84, 0.92, 0.30 } -- Soft Cyan/Teal (ReagentBag / Reagentbank)
ns.BAG_CUSTOM_TINT  = { 0.24, 0.78, 0.68, 0.28 } -- Soft Mint (other custom specialty bags 1..4)
ns.BAG_FAMILY_TINTS = {
    { mask = 0x0040, color = { 0.68, 0.36, 0.98, 0.32 } }, -- Enchanting Bag (Violet)
    { mask = 0x0020, color = { 0.20, 0.82, 0.36, 0.30 } }, -- Herb Bag (Emerald Green)
    { mask = 0x0400, color = { 0.44, 0.60, 0.80, 0.30 } }, -- Mining Bag (Steel Blue)
    { mask = 0x0008, color = { 0.76, 0.46, 0.20, 0.30 } }, -- Leatherworking Bag (Warm Brown)
    { mask = 0x0080, color = { 0.90, 0.54, 0.18, 0.30 } }, -- Engineering Bag (Copper Amber)
    { mask = 0x0200, color = { 0.24, 0.58, 0.98, 0.30 } }, -- Gem Bag (Sapphire Blue)
    { mask = 0x0010, color = { 0.84, 0.74, 0.30, 0.28 } }, -- Inscription Bag (Parchment Gold)
    { mask = 0x0004, color = { 0.62, 0.26, 0.86, 0.30 } }, -- Soul Bag (Warlock Magenta)
    { mask = 0x0001, color = { 0.86, 0.72, 0.26, 0.28 } }, -- Quiver / Arrows (Warm Gold)
    { mask = 0x0002, color = { 0.86, 0.72, 0.26, 0.28 } }, -- Ammo Pouch / Bullets (Warm Gold)
}

-- Returns (orderedBagIDs, bagIDSet) for player inventory bags including WoW Forever Reagent Bag (5).
function ns.GetBagIDs()
    local bags = {}
    local seen = {}
    local numBags = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for b = 0, numBags do
        if not seen[b] then
            seen[b] = true
            table.insert(bags, b)
        end
    end
    local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or ns.REAGENT_BAG or 5
    if type(reagentBag) == "number" and not seen[reagentBag] then
        local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
        local slots = getSlots and getSlots(reagentBag) or 0
        if slots > 0 or reagentBag == 5 then
            seen[reagentBag] = true
            table.insert(bags, reagentBag)
        end
    end
    return bags, seen
end

-- Returns (orderedBankBagIDs, bankBagIDSet), strictly disjoint from player bags so ReagentBag can NEVER overlap!
function ns.GetBankBagIDs()
    local _, playerSet = ns.GetBagIDs()
    local bankBags = {}
    local seen = {}

    local function Add(b)
        if type(b) == "number" and not seen[b] and not playerSet[b] then
            seen[b] = true
            table.insert(bankBags, b)
        end
    end

    local mainBank = rawget(_G, "BANK_CONTAINER") or (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
    Add(mainBank)

    if Enum and Enum.BagIndex then
        local numBankBags = NUM_BANKBAGSLOTS or 7
        for i = 1, numBankBags do
            Add(Enum.BagIndex["BankBag_" .. i])
        end
        for i = 1, 6 do
            Add(Enum.BagIndex["CharacterBankTab_" .. i])
        end
        Add(Enum.BagIndex.Reagentbank)
    end

    if rawget(_G, "REAGENTBANK_CONTAINER") then
        Add(rawget(_G, "REAGENTBANK_CONTAINER"))
    end

    -- Fallback numeric bank bag slots strictly after all player bags
    if #bankBags == 1 then
        local maxPlayer = 0
        for b in pairs(playerSet) do
            if b > maxPlayer then maxPlayer = b end
        end
        local numBankBags = NUM_BANKBAGSLOTS or 7
        for b = maxPlayer + 1, maxPlayer + numBankBags do
            Add(b)
        end
    end

    return bankBags, seen
end

-- Tracks live bank interaction (works even when Bagnon/Baganator/ElvUI hide Blizzard's BankFrame)
function ns.IsBankOpen()
    if ns._bankInteractionOpen then return true end
    local bf = rawget(_G, "BankFrame")
    return (bf and bf.IsShown and bf:IsShown()) and true or false
end

ns.ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"
ns.MINIMAP_ICON  = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\MykolaIcon"
ns.BUYBACK_LIMIT = 12

ns.DEFAULT_SETTINGS = {
    minimapAngle        = 195,
    minimapHidden       = false,
    includePoorGrey     = true,
    includeVendorSpices = false,
    showBagOverlays     = true,
    showSpecBagTint     = true,
    showFoodMarkers     = true,
    showRecipeMarkers   = true,
    recipeOnlyOwnProfs  = true,
    showProfListSpecMarks = true,
    rememberLastTab     = true,
    lastTab             = "VENDOR",
    showGearSpecMarkers = true,
    useFLBScoring       = true,
    markerCorner        = "TOPRIGHT",
    hideBagnonUpgradeArrows = false,
    gearOffSpec         = "AUTO", -- "AUTO" | "OFF" | specKey
    showQuestMarkers    = true,
    showBarOverlays     = true,
    showTalentOverlays  = true,
    showTalentDrawer    = true,
    showForeverTooltips = true,
    showGearTooltips    = true,
    showBisTooltips     = true,
    uiFont              = "noto", -- "noto" | "arial" | "wow"
    profCalcKey         = nil,
    profCalcFromZero    = false,
    profCalcBuffer      = true,
    profCalcUseOwned    = true,
    profCalcView        = "SHOP", -- "SHOP" | "STEPS"
    profSubTab          = "LEVELING", -- "LEVELING" | "CRATES"
    cratesFilter        = "ALL", -- "ALL" | "BIG" | "OWNED"
    cratesTargetFavor   = 240, -- 0 = 1 crate | 240 | 480 | 1000
    cratesUseOwned      = true,
    cratesSelectedId    = nil,
    autoCombatLogRaid   = false,
    autoCombatLogDungeons = false,
    hideQuestTrackerInRaid = "OFF", -- "OFF" | "RAID_BG" | "RAID_ONLY"
    autoAdvancedCombatLog = true,
    lockoutsView        = "RAIDS", -- "RAIDS" | "DUNGEONS" | "PROFS"
    lockoutsPhase       = "P1",    -- "P1" | "P2" | "P3" | "ALL"
    bisClass            = nil,
    bisSpecByClass      = nil,
    bisPhase            = "P0", -- "P0" (Pre-Raid) | "P1" (Phase 1: Raids T1)
    bisHideUnconfirmed  = true,
    bisFilterFaction    = true,
    bisShowAllAlts      = false,
    routeShowIncomplete = true,
    routeChainMode      = false,
    routeSameContinent  = false,
    routeSetWaypoint    = true,
    routeCatFilter      = "ALL",
    showDownranksInList = false,
    notifyOnTrain       = true,
    cursorTooltip       = "RIGHT", -- "RIGHT" | "LEFT" | "OFF"
    ahMinProfitCopper   = 500,   -- 5 silver minimum risk-adjusted net stack profit over vendor
    ahCutRate           = 0.05,  -- 5% Auction House cut
    ahDepositRate       = 0.30,  -- ~30% of vendor price for 24h posting (min 1s)
    ahMinVendorRatio    = 1.25,  -- AH unit price must beat vendor price by at least 25%
    lang                = nil,   -- auto-resolved on first access
}

ns.Locales = ns.Locales or {}

function ns.EnsureSettings()
    MykolaCharacterData = MykolaCharacterData or {}
    if type(MykolaCharacterData.settings) ~= "table" then
        MykolaCharacterData.settings = {}
    end
    if type(MykolaCharacterData.overrides) ~= "table" then
        MykolaCharacterData.overrides = {}
    end
    if type(MykolaCharacterData.ignoredBarRanks) ~= "table" then
        MykolaCharacterData.ignoredBarRanks = {}
    end
    if type(MykolaCharacterData.liveProfMats) ~= "table" then
        MykolaCharacterData.liveProfMats = {}
    end
    local s = MykolaCharacterData.settings
    for k, v in pairs(ns.DEFAULT_SETTINGS) do
        if s[k] == nil then
            s[k] = v
        end
    end
    if not s.routeDefaultAllV2 then
        s.routeShowIncomplete = true
        s.routeDefaultAllV2 = true
    end
    return s
end

function ns.GetLang()
    local s = ns.EnsureSettings()
    if s.lang and ns.Locales[s.lang] then
        return s.lang
    end
    local loc = GetLocale and GetLocale() or "enUS"
    if loc == "ruRU" or loc == "ukUA" then
        return "uk"
    end
    return "en"
end

function ns.SetLang(code)
    if not ns.Locales[code] then return end
    local s = ns.EnsureSettings()
    s.lang = code
end

ns.FONT_PATHS = {
    noto  = "Interface\\AddOns\\MykolaCompanion\\Media\\Fonts\\NotoSans-Regular.ttf",
    arial = "Fonts\\ARIALN.TTF",
    wow   = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
}

-- Balanced "L" typography scale (single place to tweak all addon text sizes)
ns.FONT_SIZES = {
    HEADER = 14,
    TAB    = 12,
    BODY   = 12.5,
    SMALL  = 11,
    TINY   = 10,
}

function ns.GetFontPath(choice)
    local key = choice or (ns.EnsureSettings and ns.EnsureSettings().uiFont) or "noto"
    return ns.FONT_PATHS[key] or ns.FONT_PATHS.noto
end

function ns.ApplyFont(obj, role, flags)
    if not obj then return end
    local fs = (obj.GetFontString and obj:GetFontString()) or obj
    if not (fs and fs.SetFont) then return end
    local size = (type(role) == "number" and role) or (ns.FONT_SIZES[role or "BODY"] or 12.5)
    local path = ns.GetFontPath()
    local ok = pcall(fs.SetFont, fs, path, size, flags or "")
    if not ok and path ~= "Fonts\\ARIALN.TTF" then
        ok = pcall(fs.SetFont, fs, "Fonts\\ARIALN.TTF", size, flags or "")
    end
    if not ok and STANDARD_TEXT_FONT then
        pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size, flags or "")
    end
end

function ns.L(key, ...)
    local lang = ns.GetLang()
    local tbl  = ns.Locales[lang] or ns.Locales.en or {}
    local str  = tbl[key] or (ns.Locales.en and ns.Locales.en[key]) or key
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, str, ...)
        if ok then return formatted end
    end
    return str
end

function ns.FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then
        return "|cff777777—|r"
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local uG, uS, uC = ns.L("COIN_G"), ns.L("COIN_S"), ns.L("COIN_C")
    local parts = {}
    if g > 0 then
        table.insert(parts, string.format("|cffffd700%d%s|r", g, uG))
    end
    if s > 0 then
        table.insert(parts, string.format("|cffc7c7cf%d%s|r", s, uS))
    end
    if c > 0 and g == 0 then
        table.insert(parts, string.format("|cffeda55f%d%s|r", c, uC))
    end
    return table.concat(parts, " ")
end

function ns.FormatMoneyPlain(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then
        return "0" .. ns.L("COIN_C")
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local uG, uS, uC = ns.L("COIN_G"), ns.L("COIN_S"), ns.L("COIN_C")
    local parts = {}
    if g > 0 then table.insert(parts, g .. uG) end
    if s > 0 then table.insert(parts, s .. uS) end
    if c > 0 and g == 0 then table.insert(parts, c .. uC) end
    return table.concat(parts, " ")
end

function ns.IsSecretValue(v)
    if type(issecretvalue) == "function" then
        return issecretvalue(v) == true
    end
    return false
end

function ns.SafeString(v, fallback)
    if ns.IsSecretValue(v) or type(v) ~= "string" then
        return fallback or ""
    end
    return v
end

function ns.SafeNumber(v, fallback)
    if ns.IsSecretValue(v) then
        return fallback or 0
    end
    return tonumber(v) or (fallback or 0)
end

local CYR_UPPER_MAP = {
    ["А"]="а", ["Б"]="б", ["В"]="в", ["Г"]="г", ["Д"]="д", ["Е"]="е", ["Ё"]="ё", ["Ж"]="ж",
    ["З"]="з", ["И"]="и", ["Й"]="й", ["К"]="к", ["Л"]="л", ["М"]="м", ["Н"]="н", ["О"]="о",
    ["П"]="п", ["Р"]="р", ["С"]="с", ["Т"]="т", ["У"]="у", ["Ф"]="ф", ["Х"]="х", ["Ц"]="ц",
    ["Ч"]="ч", ["Ш"]="ш", ["Щ"]="щ", ["Ъ"]="ъ", ["Ы"]="ы", ["Ь"]="ь", ["Э"]="э", ["Ю"]="ю",
    ["Я"]="я", ["І"]="і", ["Ї"]="ї", ["Є"]="є", ["Ґ"]="ґ",
}

function ns.Utf8Lower(s)
    if ns.IsSecretValue(s) or type(s) ~= "string" or s == "" then return "" end
    local low = string.lower(s)
    return (low:gsub("[\208-\210][\128-\191]", CYR_UPPER_MAP))
end

function ns.Utf8Sub(s, maxChars)
    if ns.IsSecretValue(s) or type(s) ~= "string" or s == "" or not maxChars or maxChars <= 0 then return "" end
    local out = {}
    local n = 0
    for ch in s:gmatch("[\0-\127\194-\244][\128-\191]*") do
        n = n + 1
        out[n] = ch
        if n >= maxChars then break end
    end
    return table.concat(out)
end

-- Unified FDJ-inspired Flat Bronze/Espresso Button & Circular Portrait Helpers
ns.BTN_VARIANTS = {
    DEFAULT  = { bg = { 0.14, 0.11, 0.09, 0.96 }, bd = { 0.44, 0.35, 0.22, 0.95 }, tx = { 0.93, 0.87, 0.74 } },
    ACTIVE   = { bg = { 0.26, 0.19, 0.08, 0.98 }, bd = { 0.88, 0.68, 0.26, 1.00 }, tx = { 1.00, 0.86, 0.36 } },
    GREEN    = { bg = { 0.10, 0.29, 0.15, 0.96 }, bd = { 0.42, 0.56, 0.32, 0.95 }, tx = { 0.92, 0.96, 0.84 } },
    RED      = { bg = { 0.32, 0.11, 0.10, 0.96 }, bd = { 0.58, 0.30, 0.24, 0.95 }, tx = { 0.98, 0.86, 0.80 } },
    BLUE     = { bg = { 0.11, 0.20, 0.32, 0.96 }, bd = { 0.36, 0.54, 0.76, 0.95 }, tx = { 0.84, 0.92, 1.00 } },
    GOLD     = { bg = { 0.26, 0.18, 0.07, 0.96 }, bd = { 0.72, 0.54, 0.22, 0.98 }, tx = { 1.00, 0.85, 0.38 } },
    DISABLED = { bg = { 0.11, 0.10, 0.09, 0.82 }, bd = { 0.26, 0.24, 0.21, 0.75 }, tx = { 0.48, 0.46, 0.42 } },
}

local function ApplyFlatPalette(btn, style)
    if not (btn and style and btn.SetBackdropColor) then return end
    btn:SetBackdropColor(style.bg[1], style.bg[2], style.bg[3], style.bg[4] or 0.96)
    btn:SetBackdropBorderColor(style.bd[1], style.bd[2], style.bd[3], style.bd[4] or 0.95)
    local fs = btn.GetFontString and btn:GetFontString()
    if fs and fs.SetTextColor then
        fs:SetTextColor(style.tx[1], style.tx[2], style.tx[3])
    end
end

function ns.SetButtonVariant(btn, variant)
    if not btn then return end
    btn._variant = variant or "DEFAULT"
    local isDis = btn.IsEnabled and (not btn:IsEnabled())
    local style = isDis and ns.BTN_VARIANTS.DISABLED or (ns.BTN_VARIANTS[btn._variant] or ns.BTN_VARIANTS.DEFAULT)
    ApplyFlatPalette(btn, style)
end

function ns.CreateFlatButton(parent, width, height, variant, name)
    local b = CreateFrame("Button", name, parent, "BackdropTemplate")
    b:SetSize(width or 120, height or 22)
    b:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })

    local sheen = b:CreateTexture(nil, "ARTWORK")
    sheen:SetPoint("TOPLEFT", 1, -1)
    sheen:SetPoint("TOPRIGHT", -1, -1)
    sheen:SetHeight(1)
    sheen:SetColorTexture(1.0, 0.92, 0.75, 0.07)
    b._sheen = sheen

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1.0, 0.86, 0.45, 0.12)
    hl:SetBlendMode("ADD")
    b._hl = hl

    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("LEFT", 5, 0)
    fs:SetPoint("RIGHT", -5, 0)
    fs:SetJustifyH("CENTER")
    fs:SetWordWrap(false)
    if b.SetFontString then
        b:SetFontString(fs)
    end
    b.text = fs

    local origSetEnabled = b.SetEnabled
    local origEnable = b.Enable
    local origDisable = b.Disable

    if origSetEnabled then
        function b:SetEnabled(enabled)
            origSetEnabled(self, enabled)
            ns.SetButtonVariant(self, self._variant)
        end
    end
    if origEnable then
        function b:Enable()
            origEnable(self)
            ns.SetButtonVariant(self, self._variant)
        end
    end
    if origDisable then
        function b:Disable()
            origDisable(self)
            ns.SetButtonVariant(self, self._variant)
        end
    end

    b:SetScript("OnMouseDown", function(self)
        if self.IsEnabled and not self:IsEnabled() then return end
        local t = self.GetFontString and self:GetFontString()
        if t then
            t:ClearAllPoints()
            t:SetPoint("LEFT", 6, -1)
            t:SetPoint("RIGHT", -4, -1)
        end
    end)
    b:SetScript("OnMouseUp", function(self)
        local t = self.GetFontString and self:GetFontString()
        if t then
            t:ClearAllPoints()
            t:SetPoint("LEFT", 5, 0)
            t:SetPoint("RIGHT", -5, 0)
        end
    end)

    ns.SetButtonVariant(b, variant or "DEFAULT")
    return b
end

function ns.ApplyRoundMask(owner, tex)
    if not (owner and tex and owner.CreateMaskTexture and tex.AddMaskTexture) then return end
    if tex._mkRoundMasked then return end
    local ok, mask = pcall(owner.CreateMaskTexture, owner)
    if not (ok and mask) then return end
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    pcall(tex.AddMaskTexture, tex, mask)
    tex._mkRoundMasked = true
end
