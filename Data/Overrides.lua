local _, ns = ...
-- Hand-maintained corrections applied on top of the generated data, so a data
-- rebuild keeps them. Everything is keyed by spell ID, except spec tab names,
-- which come from the English client data. Each fix is safe to apply to data
-- that already has it.
--   hideSpells     = { [first-rank ID of an ability] = true }
--   ignoreModifier = { [talent spell ID] = { [ability first-rank ID] = true } }

ns.Overrides = {
    hideSpells = {
        [12963] = true, -- Improved Overpower: an old Classic talent rank, not a spell
        [12606] = true, -- Magic Attunement: the same
    },
    ignoreModifier = {},
}

local function Tab(class, name)
    for i, tab in ipairs(ns.Abilities[class]) do
        if tab.name == name then return tab, i end
    end
end

local function Ability(tab, id)
    for i, s in ipairs(tab and tab.spells or {}) do
        if s[1][1] == id then return s, i end
    end
end

-- Beast Training: pet skills, not the hunter's own spells
do
    local _, i = Tab("HUNTER", "Beast Training")
    if i then table.remove(ns.Abilities.HUNTER, i) end
end

-- Polymorph: Turtle and Pig are variants, not ranks 5 and 6
do
    local tab = Tab("MAGE", "Arcane")
    local s, i = Ability(tab, 118)
    if s then
        local ranks = {}
        for r = 1, #s[1], 2 do
            if s[1][r] ~= 28271 and s[1][r] ~= 28272 then
                ranks[#ranks + 1] = s[1][r]
                ranks[#ranks + 1] = s[1][r + 1]
            end
        end
        s[1] = ranks
        if not Ability(tab, 28271) then
            table.insert(tab.spells, i + 1, { { 28271, 60 }, role = "cc", note = "Turtle" })
            table.insert(tab.spells, i + 2, { { 28272, 60 }, role = "cc", note = "Pig" })
        end
    end
end

-- Feral Charge (Bear) comes from the Feral Charge talent
do
    local s = Ability(Tab("DRUID", "Feral Combat"), 16979)
    if s then s.talent = 1238122 end
end

-- Poisons: the rogue's poison-making spell. A class extra (tab.extra): its
-- icon goes after Weapon skills, not with the specs.
do
    local tab = Tab("ROGUE", "Poisons")
    if tab then tab.extra = true end
    if tab and not Ability(tab, 2842) then
        table.insert(tab.spells, 1, { { 2842, 20 }, role = "utility" })
    end
end

-- General: spells class trainers teach that aren't in the spec skill lines the
-- generator reads, and the base passives every class starts with (Dodge, and
-- Block for shield users). Classes and passive flags are from the client
-- tables; the levels are the trainers'.
do
    local PARRY, PLATE, MAIL, DODGE, BLOCK = 3127, 750, 8737, 81, 107
    local function passive(id, level, role) return { { id, level }, role = role or "utility", passive = true } end
    local general = {
        WARRIOR = { passive(BLOCK, 1, "defensive"), passive(PARRY, 6, "defensive"), passive(PLATE, 40) },
        PALADIN = { passive(BLOCK, 1, "defensive"), passive(PARRY, 8, "defensive"), passive(PLATE, 40) },
        HUNTER = { passive(PARRY, 8, "defensive"), passive(MAIL, 40) },
        ROGUE = { passive(PARRY, 12, "defensive"), { { 1804, 16 }, role = "utility" } }, -- Pick Lock
        SHAMAN = { passive(BLOCK, 1, "defensive"), passive(MAIL, 40) },
        MAGE = { { { 1296017, 6 }, role = "utility" } }, -- Comprehend Scroll
        PRIEST = {},
        WARLOCK = {},
        DRUID = {},
    }
    for class, spells in pairs(general) do
        if ns.Abilities[class] and not Tab(class, "General") then
            table.insert(spells, 1, passive(DODGE, 1, "defensive")) -- every class
            table.insert(ns.Abilities[class], 1, { name = "General", spells = spells })
        end
    end
end
