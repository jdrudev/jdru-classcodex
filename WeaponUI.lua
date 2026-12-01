--[[ ClassCodex: WeaponUI.lua
The "Weapon skills" side tab: the list, entry text and tooltip. SpellbookUI draws
them; TrainUI lists the player's own. Cities are curated.
]]

local _, ns = ...

local FACTION_COLOR = { Alliance = { 0.45, 0.65, 1 }, Horde = { 1, 0.4, 0.35 } }

-- Is the class's bit set in a client class mask? (bit = ChrClasses ID - 1)
local function HasClass(mask, class)
    local bitv = 2 ^ (ns.CLASS_IDS[class] - 1)
    return math.floor((mask or 0) / bitv) % 2 == 1
end

local function MinLevel(w, class)
    return w.levels and w.levels[ns.CLASS_IDS[class]]
end

-- Learned from a weapon master (rather than known from the start or taught by
-- the class trainer)?
local function FromMaster(w, class)
    return not w.classTrainer and not HasClass(w.starts, class)
end

-- The cities with a weapon master for this weapon, for the player's faction
-- (both factions, Alliance first, if the faction is unknown), e.g.
-- "Ironforge, Darnassus". nil if the data has no trainers for it.
local function Cities(w)
    local t = w.trainers
    if not t then return nil end
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if t[f] then return table.concat(t[f], ", ") end
    local all = {}
    for _, side in ipairs({ "Alliance", "Horde" }) do
        for _, c in ipairs(t[side] or {}) do all[#all + 1] = c end
    end
    return #all > 0 and table.concat(all, ", ") or nil
end

-- How this class gets the skill, in a few words
function ns.WeaponHow(w, class)
    local lvl = MinLevel(w, class)
    if HasClass(w.starts, class) then return "Known from the start" end
    if w.classTrainer then return string.format("Class trainer, level %d", lvl or 1) end
    return lvl and string.format("Weapon master, level %d", lvl) or "Weapon master"
end

-- Where to go, in one or two words (nil when no trip is needed)
function ns.WeaponWhere(w, class)
    if FromMaster(w, class) then return Cities(w) or "Weapon master" end
    if w.classTrainer then return "Class trainer" end
end

-- The entries for a class. Each is shaped like an ability from
-- Data/Abilities.lua ({ {spellID, level} }) plus .weapon, so the grid and
-- the tooltip code can treat it like any other spell.
function ns.WeaponList(class)
    local list = {}
    for _, w in ipairs(ns.Weapons or {}) do
        if HasClass(w.classes, class) then
            list[#list + 1] = { { w.spell, MinLevel(w, class) or 1 }, weapon = w }
        end
    end
    return list
end

-- Text for a grid entry: the subtitle and the tag strings (colors = the page's
-- colour set from SpellbookUI)
function ns.WeaponEntryText(w, class, colors)
    local tags = {}
    if class == ns.PlayerClass() then
        if ns.Knows(w.spell) then
            tags[#tags + 1] = "|c" .. colors.known .. "Known|r"
        else
            tags[#tags + 1] = "|c" .. colors.mods .. "Not learned|r"
        end
    end
    if FromMaster(w, class) then tags[#tags + 1] = Cities(w) end
    return ns.WeaponHow(w, class), tags
end

-- "You know 5 of 9" for the player's own class, otherwise ""
function ns.WeaponSummary(list, class)
    if class ~= ns.PlayerClass() then return "" end
    local known = 0
    for _, s in ipairs(list) do if ns.Knows(s.weapon.spell) then known = known + 1 end end
    return string.format("You know %d of %d", known, #list)
end

local function AddWeaponLines(btn)
    local w, class = btn.spell and btn.spell.weapon, btn.class or ns.state.class
    if not w then return end
    GameTooltip:AddLine(" ")
    if class == ns.PlayerClass() then
        if ns.Knows(w.spell) then
            GameTooltip:AddLine("You know this", 0.25, 1, 0.25)
        else
            GameTooltip:AddLine("You haven't learned this yet", 1, 0.82, 0)
        end
    end
    GameTooltip:AddLine(ns.CLASS_NAMES[class] .. ": " .. ns.WeaponHow(w, class), 0.75, 0.75, 0.75)
    if FromMaster(w, class) and w.trainers then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Learn it from a weapon master in", 1, 0.82, 0)
        for _, f in ipairs({ "Alliance", "Horde" }) do
            local c = FACTION_COLOR[f]
            for _, city in ipairs(w.trainers[f] or {}) do
                GameTooltip:AddDoubleLine(city, f, c[1], c[2], c[3], c[1], c[2], c[3])
            end
        end
    end
    GameTooltip:AddLine("Shift-click to link it", 0.5, 0.5, 0.5)
end

function ns.ShowWeaponTooltip(btn)
    ns.SetSpellTooltip(btn, btn.spell.weapon.spell, AddWeaponLines)
end
