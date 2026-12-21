-- Data/CookingDB.lua: Complete WoW Forever Cooking Ingredient DB (123 live Forever recipes)
local _, ns = ...

ns.COOKING_DB = {
    -- Endgame & WoW Forever Custom 240-300+ Raid Food (NEVER vendor)
    [12184]  = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-310 Prehistoric Pulled Raptor" },
    [12202]  = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-310 Swiftstrike Steak" },
    [12203]  = { maxGrey = 315, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-315 Flank au Poivre" },
    [3712]   = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-310 Savory Turtle Stew" },
    [3404]   = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-310 Soaring Pamplona" },
    [3730]   = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-310 Bear Bruscitti" },
    [5471]   = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "225-310 Steaming Stag Steak" },
    [12223]  = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275-310 Bat Hachee" },
    [7974]   = { maxGrey = 310, raidFood = true, rKey = "DB_COOK_QUEST_FOREVER", rArg = "Clam Linguine 275" },
    [13755]  = { maxGrey = 320, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "240-320" },
    [13756]  = { maxGrey = 320, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "240-320" },
    [13759]  = { maxGrey = 330, raidFood = true, rKey = "DB_COOK_ENDGAME_MANA",  rArg = "250-330" },
    [13760]  = { maxGrey = 330, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "250-330" },
    [13888]  = { maxGrey = 355, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "275-355" },
    [13889]  = { maxGrey = 355, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "275-355" },
    [13890]  = { maxGrey = 255, raidFood = false, rKey = "DB_COOK_FOREVER_MID",  rArg = "225-255 Plated Armorfish" },
    [13893]  = { maxGrey = 355, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "275-355" },
    [18255]  = { maxGrey = 355, raidFood = true, rKey = "DB_COOK_ENDGAME_INT",   rArg = "275-355" },
    [20424]  = { maxGrey = 365, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "285-365" },
    [21024]  = { maxGrey = 365, raidFood = true, rKey = "DB_COOK_ENDGAME",       rArg = "300" },
    [249796] = { maxGrey = 285, raidFood = true, rKey = "DB_COOK_FOREVER_RAID",  rArg = "275 Sweetpaw Jam" },
    [8150]   = { maxGrey = 365, alwaysAH = true, rKey = "DB_COOK_ENDGAME_ALCH" },
    [9061]   = { maxGrey = 365, alwaysAH = true, rKey = "DB_COOK_ENDGAME_ENG" },

    -- Mid/Upper-tier Cooking (225-305)
    [4603]   = { maxGrey = 305, rKey = "DB_COOK_ENDGAME",     rArg = "225-305" },
    [12206]  = { maxGrey = 305, rKey = "DB_COOK_ENDGAME",     rArg = "225-305" },
    [12207]  = { maxGrey = 305, rKey = "DB_COOK_ENDGAME",     rArg = "225-305" },
    [12208]  = { maxGrey = 305, rKey = "DB_COOK_ENDGAME",     rArg = "225-305" },
    [13754]  = { maxGrey = 305, rKey = "DB_COOK_ENDGAME",     rArg = "225-305" },
    [13758]  = { maxGrey = 305, rKey = "DB_COOK_ENDGAME",     rArg = "225-305" },
    [12037]  = { maxGrey = 280, rKey = "DB_COOK_MID",         rArg = "175-280" },
    [12204]  = { maxGrey = 280, rKey = "DB_COOK_MID",         rArg = "200-280" },
    [12205]  = { maxGrey = 280, rKey = "DB_COOK_MID",         rArg = "200-280" },
    [4402]   = { maxGrey = 280, alwaysAH = true, rKey = "DB_COOK_MID_AH",      rArg = "200-280" },
    [8146]   = { maxGrey = 270, alwaysAH = true, rKey = "DB_COOK_FOREVER_MID", rArg = "250-270 Wicked Smoothie" },
    [4655]   = { maxGrey = 255, rKey = "DB_COOK_MID",         rArg = "175-255" },
    [8365]   = { maxGrey = 255, rKey = "DB_COOK_MID",         rArg = "175-255" },
    [21153]  = { maxGrey = 255, alwaysAH = true, rKey = "DB_COOK_MID_MANA",    rArg = "175-255" },
    [730]    = { maxGrey = 240, rKey = "DB_COOK_FOREVER_MID", rArg = "200-240 Briny Stew" },
    [6362]   = { maxGrey = 230, rKey = "DB_COOK_MID",         rArg = "175-230" },
    [3731]   = { maxGrey = 230, rKey = "DB_COOK_MID",         rArg = "150-230" },
    [769]    = { maxGrey = 230, rKey = "DB_COOK_FOREVER_MID", rArg = "185-230 Paletusk" },

    -- Low-tier Cooking (maxGrey <= 210 across ALL of WoW Forever)
    [6291]   = { maxGrey = 85 },
    [6303]   = { maxGrey = 85 },
    [2672]   = { maxGrey = 90 },
    [5465]   = { maxGrey = 90 },
    [5466]   = { maxGrey = 100 },
    [2886]   = { maxGrey = 100 },
    [5467]   = { maxGrey = 115 },
    [6889]   = { maxGrey = 115 },
    [723]    = { maxGrey = 130 },
    [2673]   = { maxGrey = 130 },
    [5468]   = { maxGrey = 130 },
    [5469]   = { maxGrey = 130 },
    [6289]   = { maxGrey = 130 },
    [6317]   = { maxGrey = 130 },
    [6361]   = { maxGrey = 130 },
    [3172]   = { maxGrey = 140 },
    [3173]   = { maxGrey = 140 },
    [3174]   = { maxGrey = 140 },
    [729]    = { maxGrey = 155 },
    [731]    = { maxGrey = 155 },
    [2674]   = { maxGrey = 155 },
    [2924]   = { maxGrey = 160 },
    [21071]  = { maxGrey = 160, alwaysAH = true, rKey = "DB_COOK_TWINK_MANA" },
    [2675]   = { maxGrey = 165 },
    [5051]   = { maxGrey = 170 },
    [5503]   = { maxGrey = 170 },
    [2677]   = { maxGrey = 170 },
    [1468]   = { maxGrey = 170 },
    [1080]   = { maxGrey = 175 },
    [1081]   = { maxGrey = 175 },
    [5470]   = { maxGrey = 180 },
    [6308]   = { maxGrey = 180 },
    [2251]   = { maxGrey = 190 },
    [5637]   = { maxGrey = 195 },
    [3667]   = { maxGrey = 200 },
    [1015]   = { maxGrey = 205 },
    [5504]   = { maxGrey = 205 },
    [3685]   = { maxGrey = 210 },
}

-- Cheap vendor spices / campfire wood (user toggleable)
ns.VENDOR_SPICES = {
    [2678]  = true, -- Пряные травы
    [2692]  = true, -- Острые специи
    [3713]  = true, -- Ароматные специи
    [4470]  = true, -- Простые дрова
    [11291] = true, -- Дрова подмастерья
}
