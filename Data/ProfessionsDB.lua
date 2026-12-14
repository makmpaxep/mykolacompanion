-- Data/ProfessionsDB.lua: Protected Trade Goods, Quests, Library Books & Skill Line Mapping
local _, ns = ...

-- Stormwind Mage Tower / Undercity Library Books (38 books: Friend of the Library)
-- Alliance turn-in: Librarian Garion Wendell (Stormwind [48.9, 86.5]); Horde: Owen Thadd
ns.LIBRARY_BOOKS = {
    [203754] = true, -- Верховный маг Антонидас: полная автобиография (q79091)
    [203755] = true, -- Научные записи верховного мага Теокрита (q79092)
    [207972] = true, -- Уроки Та'зо (q79094)
    [208185] = true, -- The Apothecary's Metaphysical Primer (q79095)
    [208800] = true, -- Baxtan: On Destructive Magics (q79097)
    [208860] = true, -- Руми из Гномрегана: собрание трудов (q79093)
    [209843] = true, -- Нар'таласский альманах, том 74 (q78124)
    [209844] = true, -- Даларанский справочник, том 23 (q78127)
    [209845] = true, -- Заговоры и чары (q78142)
    [209846] = true, -- Тайны Дремлющих (q78143)
    [209847] = true, -- Руководство по магическим системам (q78145)
    [209848] = true, -- Свитки Гоаз (q78146)
    [209849] = true, -- Преступления против анатомии (q78147)
    [209850] = true, -- Руны королей-чародеев (q78148)
    [209851] = true, -- Ярость земли (q78149)
    [210177] = true, -- Ataeric: On Arcane Curiosities (q79096)
    [213165] = true, -- Василиски: стоит ли бояться окаменения? (q79535)
    [215683] = true, -- Геомантия: истины, высеченные в камне (q79947)
    [215815] = true, -- Защитные чары для чайников (q79948)
    [215816] = true, -- Паутина лжи: разоблачение популярных мифов (q79949)
    [215817] = true, -- Демоны и вы (q79950)
    [215820] = true, -- Мумии: крайне неприятная нежить (q79951)
    [215822] = true, -- Рвл-рвл-рвл! (q79952)
    [220345] = true, -- Кровавое святилище / Sanguine Sorcery (q81947)
    [220346] = true, -- Legends of the Tidesages (q81949)
    [220348] = true, -- Повседневный этикет / Everyday Etiquette (q81952)
    [220349] = true, -- Stonewrought Design (q81953)
    [220350] = true, -- Venomous Journeys (q81954)
    [220352] = true, -- A Mind of Metal (q81955)
    [220353] = true, -- Conjurer's Codex (q81956)
    [228132] = true, -- Undead Potatoes (q84395)
    [228133] = true, -- Magma or Lava? (q84396)
    [228134] = true, -- Northern Kalimdor - A Comprehensive Guide (q84397)
    [228135] = true, -- A Study of the Light (q84398)
    [228136] = true, -- Ka-Boom! (q84399)
    [228138] = true, -- The Knight and the Lady (q84400)
    [228140] = true, -- Scourge: Undead Menace or Misunderstood? (q84401)
    [228141] = true, -- Necromancy 101 (q84402)
}

-- Quest-critical items (checked live via C_QuestLog.IsQuestFlaggedCompleted)
ns.QUEST_PROTECTED = {
    [12207]  = { q = 6610,  rKey = "DB_Q_COOK_225_EGG" },
    [7974]   = { q = 6610,  rKey = "DB_Q_COOK_225_CLAM" },
    [8932]   = { q = 6610,  rKey = "DB_Q_COOK_225_CHEESE" },
    [13755]  = { q = 89228, rKey = "DB_Q_SQUID_45" },
    [2997]   = { q = 565,   rKey = "DB_Q_YETI_CLOAK" },
    [254432] = { q = 93227, rKey = "DB_Q_CENTAUR_TOTEM" },
}

-- Enchanting Reagents (NEVER vendor except 247786 Forever starter mote!)
ns.ENCHANTING_DB = {
    [247786] = { vendorAfter = 100, keepKey = "DB_ENCH_MOTE_KEEP", vendorKey = "DB_ENCH_MOTE_VEND" },
    -- Tier 1 (1-110)
    [10940] = { obsoleteAt = 125, tierKey = "DB_ENCH_T1" }, -- Strange Dust
    [10938] = { obsoleteAt = 125, tierKey = "DB_ENCH_T1" }, -- Lesser Magic Essence
    [10939] = { obsoleteAt = 125, tierKey = "DB_ENCH_T1" }, -- Greater Magic Essence
    [10978] = { obsoleteAt = 125, tierKey = "DB_ENCH_T1" }, -- Small Glimmering Shard
    -- Tier 2 (100-175)
    [11083] = { obsoleteAt = 175, tierKey = "DB_ENCH_T2" }, -- Soul Dust
    [10998] = { obsoleteAt = 175, tierKey = "DB_ENCH_T2" }, -- Lesser Astral Essence
    [11082] = { obsoleteAt = 175, tierKey = "DB_ENCH_T2" }, -- Greater Astral Essence
    [11084] = { obsoleteAt = 175, tierKey = "DB_ENCH_T2_SHARD" }, -- Large Glimmering Shard
    -- Tier 3 (150-240)
    [11137] = { obsoleteAt = 240, tierKey = "DB_ENCH_T3" }, -- Vision Dust
    [11134] = { obsoleteAt = 240, tierKey = "DB_ENCH_T3" }, -- Lesser Mystic Essence
    [11135] = { obsoleteAt = 240, tierKey = "DB_ENCH_T3" }, -- Greater Mystic Essence
    [11138] = { obsoleteAt = 240, tierKey = "DB_ENCH_T3" }, -- Small Glowing Shard
    [11139] = { obsoleteAt = 240, tierKey = "DB_ENCH_T3_ROD" }, -- Large Glowing Shard
    -- Tier 4 (225-290)
    [11176] = { obsoleteAt = 290, tierKey = "DB_ENCH_T4" }, -- Dream Dust
    [11174] = { obsoleteAt = 290, tierKey = "DB_ENCH_T4" }, -- Lesser Nether Essence
    [11175] = { obsoleteAt = 290, tierKey = "DB_ENCH_T4" }, -- Greater Nether Essence
    [11177] = { obsoleteAt = 290, tierKey = "DB_ENCH_T4" }, -- Small Radiant Shard
    [11178] = { obsoleteAt = 290, tierKey = "DB_ENCH_T4" }, -- Large Radiant Shard
    -- Tier 5 (275-300+ / Endgame)
    [16204] = { alwaysKeep = true, tierKey = "DB_ENCH_T5" }, -- Light Illusion Dust
    [16202] = { alwaysKeep = true, tierKey = "DB_ENCH_T5" }, -- Lesser Eternal Essence
    [16203] = { alwaysKeep = true, tierKey = "DB_ENCH_T5" }, -- Greater Eternal Essence
    [14343] = { alwaysKeep = true, tierKey = "DB_ENCH_T5" }, -- Small Brilliant Shard
    [14344] = { alwaysKeep = true, tierKey = "DB_ENCH_T5" }, -- Large Brilliant Shard
    [20725] = { alwaysKeep = true, tierKey = "DB_ENCH_T5" }, -- Nexus Crystal
}

-- Tailoring & First Aid Cloth (NEVER vendor!)
ns.TAILORING_CLOTH_DB = {
    [2589]  = { tailMax = 90,  faMax = 90,  labelKey = "DB_CLOTH_LINEN" },
    [2996]  = { tailMax = 90,  faMax = 90,  labelKey = "DB_CLOTH_LINEN_BOLT" },
    [2592]  = { tailMax = 150, faMax = 150, labelKey = "DB_CLOTH_WOOL" },
    [2997]  = { tailMax = 150, faMax = 150, labelKey = "DB_CLOTH_WOOL_BOLT" },
    [4306]  = { tailMax = 220, faMax = 210, labelKey = "DB_CLOTH_SILK" },
    [4305]  = { tailMax = 220, faMax = 210, labelKey = "DB_CLOTH_SILK_BOLT" },
    [4338]  = { tailMax = 280, faMax = 260, labelKey = "DB_CLOTH_MAGE" },
    [4339]  = { tailMax = 280, faMax = 260, labelKey = "DB_CLOTH_MAGE_BOLT" },
    [14047] = { alwaysKeep = true, labelKey = "DB_CLOTH_ENDGAME" }, -- Runecloth
    [14048] = { alwaysKeep = true, labelKey = "DB_CLOTH_ENDGAME" }, -- Bolt of Runecloth
    [14256] = { alwaysKeep = true, labelKey = "DB_CLOTH_ENDGAME" }, -- Felcloth
    [14342] = { alwaysKeep = true, labelKey = "DB_CLOTH_ENDGAME" }, -- Mooncloth
}

-- Valuable Tailoring / Enchanting silks & pearls (NEVER vendor!)
ns.PROTECTED_CRAFT_MATS = {
    [3182]  = "DB_MAT_SPIDER_SILK",
    [4337]  = "DB_MAT_SPIDER_SILK",
    [10285] = "DB_MAT_SPIDER_SILK",
    [14227] = "DB_MAT_SPIDER_SILK",
    [5498]  = "DB_MAT_PEARL",
    [5500]  = "DB_MAT_PEARL",
    [7971]  = "DB_MAT_BLACK_PEARL",
    [13926] = "DB_MAT_GOLDEN_PEARL",
}

-- Protected Trade Goods across ALL professions (NEVER vendor! Kept if needed for leveling, else AH if profitable)
ns.ALWAYS_AUCTION_DB = {
    -- Alchemy / Special Fish
    [6358]   = { isFish = true, rKey = "DB_AUC_ALCH_FISH" },    -- Oily Blackmouth
    [6359]   = { isFish = true, rKey = "DB_AUC_ALCH_FISH" },    -- Firefin Snapper
    [13422]  = { isFish = true, rKey = "DB_AUC_ALCH_FISH" },    -- Stonescale Eel
    [6522]   = { rKey = "DB_AUC_DEVIATE" },                     -- Deviate Fish
    [251524] = { rKey = "DB_AUC_FOREVER_FISH" },                -- WoW Forever Special Fish
    -- All Classic & Forever Herbs (used by Alchemy, First Aid Healing Potions, Cooking Teas!)
    [765]    = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Silverleaf
    [2447]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Peacebloom
    [2449]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Earthroot
    [785]    = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Mageroyal
    [2450]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Briarthorn
    [2452]   = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Swiftthistle
    [2453]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Bruiseweed
    [3820]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Stranglekelp
    [3355]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Wild Steelbloom
    [3369]   = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Grave Moss
    [3356]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Kingsblood
    [3357]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Liferoot
    [3818]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Fadeleaf
    [3821]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Goldthorn
    [3358]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Khadgar's Whisker
    [3819]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Wintersbite
    [4625]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Firebloom
    [8831]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Purple Lotus
    [8836]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Arthas' Tears
    [8838]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Sungrass
    [8839]   = { isHerb = true, rKey = "DB_AUC_HERB" },         -- Blindweed
    [8845]   = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Ghost Mushroom
    [8846]   = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Gromsblood
    [13464]  = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Golden Sansam
    [13463]  = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Dreamfoil
    [13465]  = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Mountain Silversage
    [13466]  = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Plaguebloom
    [13467]  = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Icecap
    [13468]  = { isHerb = true, rKey = "DB_AUC_HERB_RARE" },    -- Black Lotus
    -- Gems
    [774]    = { isGem = true, rKey = "DB_AUC_GEM" },           -- Malachite
    [818]    = { isGem = true, rKey = "DB_AUC_GEM" },           -- Tigerseye
    [1210]   = { isGem = true, rKey = "DB_AUC_GEM" },           -- Shadowgem
    [1206]   = { isGem = true, rKey = "DB_AUC_GEM" },           -- Moss Agate
    [1529]   = { isGem = true, rKey = "DB_AUC_GEM_VALUABLE" },  -- Jade
    [1705]   = { isGem = true, rKey = "DB_AUC_GEM" },           -- Lesser Moonstone
    [3864]   = { isGem = true, rKey = "DB_AUC_GEM_VALUABLE" },  -- Citrine
    [7909]   = { isGem = true, rKey = "DB_AUC_GEM_VALUABLE" },  -- Aquamarine
    [7910]   = { isGem = true, rKey = "DB_AUC_GEM_VALUABLE" },  -- Star Ruby
    [12361]  = { isGem = true, rKey = "DB_AUC_GEM_TOP" },       -- Blue Sapphire
    [12364]  = { isGem = true, rKey = "DB_AUC_GEM_TOP" },       -- Huge Emerald
    [12799]  = { isGem = true, rKey = "DB_AUC_GEM_TOP" },       -- Large Opal
    [12800]  = { isGem = true, rKey = "DB_AUC_GEM_TOP" },       -- Azerothian Diamond
    -- Leather & Hides
    [2318]   = { isLeather = true, rKey = "DB_AUC_LEATHER" },   -- Light Leather
    [2319]   = { isLeather = true, rKey = "DB_AUC_LEATHER" },   -- Medium Leather
    [4234]   = { isLeather = true, rKey = "DB_AUC_LEATHER" },   -- Heavy Leather
    [4304]   = { isLeather = true, rKey = "DB_AUC_LEATHER" },   -- Thick Leather
    [8170]   = { isLeather = true, rKey = "DB_AUC_LEATHER" },   -- Rugged Leather
    [783]    = { isLeather = true, rKey = "DB_AUC_HIDE" },      -- Light Hide
    [4461]   = { isLeather = true, rKey = "DB_AUC_HIDE" },      -- Raptor Hide
    [4232]   = { isLeather = true, rKey = "DB_AUC_HIDE" },      -- Medium Hide
    [4235]   = { isLeather = true, rKey = "DB_AUC_HIDE" },      -- Heavy Hide
    [8169]   = { isLeather = true, rKey = "DB_AUC_HIDE" },      -- Thick Hide
    [8171]   = { isLeather = true, rKey = "DB_AUC_HIDE" },      -- Rugged Hide
    -- Ores, Bars & Stones
    [2770]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Copper Ore
    [2771]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Tin Ore
    [2772]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Iron Ore
    [2775]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Silver Ore
    [2776]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Gold Ore
    [3858]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Mithril Ore
    [7911]   = { isOre = true, rKey = "DB_AUC_ORE" },           -- Truesilver Ore
    [10620]  = { isOre = true, rKey = "DB_AUC_ORE" },           -- Thorium Ore
    [11370]  = { isOre = true, rKey = "DB_AUC_ORE" },           -- Dark Iron Ore
    [2840]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Copper Bar
    [2841]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Bronze Bar
    [3576]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Tin Bar
    [2842]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Silver Bar
    [3575]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Iron Bar
    [3577]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Gold Bar
    [3859]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Steel Bar
    [3860]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Mithril Bar
    [6037]   = { isOre = true, rKey = "DB_AUC_BAR" },           -- Truesilver Bar
    [11371]  = { isOre = true, rKey = "DB_AUC_BAR" },           -- Dark Iron Bar
    [12359]  = { isOre = true, rKey = "DB_AUC_BAR" },           -- Thorium Bar
    [2835]   = { isOre = true, rKey = "DB_AUC_STONE" },         -- Rough Stone
    [2836]   = { isOre = true, rKey = "DB_AUC_STONE" },         -- Coarse Stone
    [2838]   = { isOre = true, rKey = "DB_AUC_STONE" },         -- Heavy Stone
    [7912]   = { isOre = true, rKey = "DB_AUC_STONE" },         -- Solid Stone
    [12365]  = { isOre = true, rKey = "DB_AUC_STONE" },         -- Dense Stone
    -- Elementals & Essences (NEVER vendor!)
    [7067]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Elemental Earth
    [7068]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Elemental Fire
    [7069]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Elemental Air
    [7070]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Elemental Water
    [7075]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Core of Earth
    [7076]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Essence of Earth
    [7077]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Heart of Fire
    [7078]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Essence of Fire
    [7079]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Globe of Water
    [7080]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Essence of Water
    [7081]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Breath of Wind
    [7082]   = { rKey = "DB_AUC_ELEMENTAL" },                   -- Essence of Air
    [12803]  = { rKey = "DB_AUC_ELEMENTAL" },                   -- Living Essence
    [12808]  = { rKey = "DB_AUC_ELEMENTAL" },                   -- Essence of Undeath
    -- Quest / Misc Auctionable
    [254432] = { rKey = "DB_AUC_TOTEM" },                       -- Centaur Totem
}

ns.SKILL_NAME_TO_LINE = {
    ["Кулинария"]       = ns.SKILL.COOKING,
    ["Кулінарія"]       = ns.SKILL.COOKING,
    ["Cooking"]         = ns.SKILL.COOKING,
    ["Наложение чар"]   = ns.SKILL.ENCHANTING,
    ["Enchanting"]      = ns.SKILL.ENCHANTING,
    ["Портняжное дело"] = ns.SKILL.TAILORING,
    ["Tailoring"]       = ns.SKILL.TAILORING,
    ["Первая помощь"]   = ns.SKILL.FIRST_AID,
    ["First Aid"]       = ns.SKILL.FIRST_AID,
    ["Рыбная ловля"]    = ns.SKILL.FISHING,
    ["Fishing"]         = ns.SKILL.FISHING,
    ["Алхимия"]         = ns.SKILL.ALCHEMY,
    ["Alchemy"]         = ns.SKILL.ALCHEMY,
    ["Травничество"]    = ns.SKILL.HERBALISM,
    ["Herbalism"]       = ns.SKILL.HERBALISM,
    ["Кузнечное дело"]  = ns.SKILL.BLACKSMITHING,
    ["Blacksmithing"]   = ns.SKILL.BLACKSMITHING,
    ["Инженерное дело"] = ns.SKILL.ENGINEERING,
    ["Engineering"]     = ns.SKILL.ENGINEERING,
    ["Горное дело"]     = ns.SKILL.MINING,
    ["Mining"]          = ns.SKILL.MINING,
    ["Кожевничество"]   = ns.SKILL.LEATHERWORKING,
    ["Leatherworking"]  = ns.SKILL.LEATHERWORKING,
    ["Снятие шкур"]     = ns.SKILL.SKINNING,
    ["Skinning"]        = ns.SKILL.SKINNING,
}

-- Fallback localized profession names when GetProfessionInfo isn't loaded for that line
ns.SKILL_LINE_LOC_KEY = {
    [ns.SKILL.COOKING]        = "PROF_NAME_185",
    [ns.SKILL.ENCHANTING]     = "PROF_NAME_333",
    [ns.SKILL.TAILORING]      = "PROF_NAME_197",
    [ns.SKILL.FIRST_AID]      = "PROF_NAME_129",
    [ns.SKILL.FISHING]        = "PROF_NAME_356",
    [ns.SKILL.ALCHEMY]        = "PROF_NAME_171",
    [ns.SKILL.HERBALISM]      = "PROF_NAME_182",
    [ns.SKILL.BLACKSMITHING]  = "PROF_NAME_164",
    [ns.SKILL.ENGINEERING]    = "PROF_NAME_202",
    [ns.SKILL.MINING]         = "PROF_NAME_186",
    [ns.SKILL.LEATHERWORKING] = "PROF_NAME_165",
    [ns.SKILL.SKINNING]       = "PROF_NAME_393",
}
