--[[ ClassCodex: TrainUI.lua
"What can I train" for the player's own class: a pane drawn over the native
spellbook's page, opened by the plus tab there (Integration.lua). Every rank is
sorted into sections, with costs read once from trainer windows.
]]

local _, ns = ...

---------------------------------------------------------------------------
-- Costs. They aren't in the client's spell tables, so they're read from the
-- trainer window. Trainers charge 10% less at Honored; other standings above
-- it aren't known, so those prices are kept apart.
--   JdruClassCodexDB.prices   spell ID -> price at Friendly
--   JdruClassCodexDB.quoted   spell ID -> price seen at Revered or Exalted
--   JdruClassCodexDB.scans    trainer NPC ID -> stamp (game build and list version) it was read in
--   JdruClassCodexDB.priceBuild   class -> stamp a trainer of every level was read in
---------------------------------------------------------------------------
local HONORED, HONORED_DISCOUNT = 6, 0.10
local LIST_VERSION = 2 -- raise when spells are added to the lists, so trainers are read again
local FULL_LEVEL = 58 -- a trainer with ranks from this level up teaches the whole class

local function round(x) return math.floor(x + 0.5) end

local function Saved(key)
    JdruClassCodexDB[key] = JdruClassCodexDB[key] or {}
    return JdruClassCodexDB[key]
end

-- Returns the price, and true when it's the Friendly price
local function TrainCost(id)
    local base = Saved("prices")[id]
    if base then return base, true end
    return Saved("quoted")[id], false
end

-- The player's class abilities, without hidden ones
local function ClassSpells()
    local out, hide = {}, ns.Overrides.hideSpells
    for _, tab in ipairs(ns.Abilities[ns.PlayerClass()] or {}) do
        for _, s in ipairs(tab.spells) do
            if not hide[s[1][1]] then out[#out + 1] = s end
        end
    end
    return out
end

-- Every rank of the player's class (spell ID -> level), and whether any unknown rank
-- still has no Friendly price
local function ClassRanks()
    local ids, missing = {}, false
    for _, s in ipairs(ClassSpells()) do
        for i = 1, #s[1], 2 do
            local id = s[1][i]
            ids[id] = s[1][i + 1]
            if not Saved("prices")[id] and not ns.Knows(id) then missing = true end
        end
    end
    return ids, missing
end

-- What a saved scan is valid for
local function Stamp() return (select(2, GetBuildInfo())) .. "." .. LIST_VERSION end

local FILTERS = { "available", "unavailable" }
local scanTip

-- Reads every listed service. Returns how many there were, how many the client
-- couldn't name yet, and the highest level of this class's ranks among them.
local function ReadServices(ids, standing)
    scanTip = scanTip or CreateFrame("GameTooltip", "JdruClassCodexScanTip", nil, "GameTooltipTemplate")
    local total, unnamed, top = GetNumTrainerServices(), 0, 0
    for i = 1, total do
        local _, a, b = GetTrainerServiceInfo(i)
        if a ~= "header" and b ~= "header" then
            local cost = GetTrainerServiceCost(i)
            scanTip:SetOwner(UIParent, "ANCHOR_NONE")
            scanTip:SetTrainerService(i)
            local _, id = scanTip:GetSpell()
            if not id then
                unnamed = unnamed + 1
            elseif ids[id] and cost and cost > 0 then
                top = math.max(top, ids[id])
                if standing and standing < HONORED then
                    Saved("prices")[id] = cost
                elseif standing == HONORED then
                    Saved("prices")[id] = round(cost / (1 - HONORED_DISCOUNT))
                else
                    Saved("quoted")[id] = cost
                end
            end
        end
    end
    scanTip:Hide()
    return total, unnamed, top
end

-- The trainer window only lists what its filter shows: show everything, read
-- it, then put the player's filter back.
local function ReadAll(ids, standing)
    local old = {}
    for _, f in ipairs(FILTERS) do
        local v = GetTrainerServiceTypeFilter(f)
        old[f] = v and v ~= 0 or false
    end
    local ok, total, unnamed, top = ns.Try(function()
        for _, f in ipairs(FILTERS) do SetTrainerServiceTypeFilter(f, true) end
        return ReadServices(ids, standing)
    end)
    for _, f in ipairs(FILTERS) do ns.Try(SetTrainerServiceTypeFilter, f, old[f]) end
    if ok then return total, unnamed, top end
    return 0, 0, 0
end

local plain = ns.Plain -- nil for a secret value

local trainerOpen
local SCAN_TRIES, SCAN_WAIT = 4, 0.5

-- Runs when a trainer opens, only if costs are missing or from an older game
-- build, and this trainer hasn't been read in this build. Retries while spell
-- names are still loading.
local function ScanTrainer(try)
    if not trainerOpen or not (GetNumTrainerServices and SetTrainerServiceTypeFilter and GetTrainerServiceTypeFilter) then return end
    if IsTradeskillTrainer and IsTradeskillTrainer() then return end
    local ids, missing = ClassRanks()
    local class, build = ns.PlayerClass(), Stamp()
    if not missing and Saved("priceBuild")[class] == build then return end
    local guid = plain(UnitGUID("npc"))
    local npc = type(guid) == "string" and tonumber((select(6, strsplit("-", guid)))) or nil
    if npc and Saved("scans")[npc] == build and try == 1 then return end
    local total, unnamed, top = ReadAll(ids, plain(UnitReaction("npc", "player")))
    if (total == 0 or unnamed > 0) and try < SCAN_TRIES then
        C_Timer.After(SCAN_WAIT, function() ns.Try(ScanTrainer, try + 1) end)
        return
    end
    if npc and total > 0 then Saved("scans")[npc] = build end
    if top >= FULL_LEVEL then Saved("priceBuild")[class] = build end
    ns.RefreshTrain()
end

-- A grouped row's ranks ("Ranks 2-4"), each with its level and, when known, its cost
local function AddGroupLines(group)
    GameTooltip:AddLine(" ")
    for i, id in ipairs(group.ids) do
        local cost = TrainCost(id)
        GameTooltip:AddDoubleLine(string.format("Rank %d, level %d", group.ranks[i], group.levels[i]),
            cost and ns.FormatMoney(cost) or "", 1, 0.82, 0, 1, 1, 1)
    end
end

-- Tooltip lines for a rank you can (or will be able to) train. train.group: the
-- grouped row it came from, if any.
function ns.AddTrainCostLines(train, id)
    GameTooltip:AddLine(" ")
    if train.other then
        GameTooltip:AddLine("Not sold by your class trainer: from a book, a quest or another trainer", 0.85, 0.75, 0.6, true)
        if train.group then AddGroupLines(train.group) end
        return
    elseif train.now then
        GameTooltip:AddLine("You can train this now", 0.25, 1, 0.25)
    else
        GameTooltip:AddLine(string.format("Trainable at level %d", train.level), 1, 0.82, 0)
    end
    local cost, friendly = TrainCost(id)
    if cost and friendly then
        GameTooltip:AddDoubleLine("Cost", ns.FormatMoney(cost), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine("Honored (10% off)", ns.FormatMoney(round(cost * (1 - HONORED_DISCOUNT))), 0.6, 0.8, 1, 0.8, 0.8, 0.8)
    elseif cost then
        GameTooltip:AddDoubleLine("Cost at your trainer", ns.FormatMoney(cost), 1, 0.82, 0, 1, 1, 1)
    else
        GameTooltip:AddLine("Visit your class trainer to see costs here", 0.5, 0.5, 0.5)
    end
    if train.group then AddGroupLines(train.group) end
end

---------------------------------------------------------------------------
-- Sorting every rank into a section
---------------------------------------------------------------------------
local SOON = 2 -- levels ahead that count as "coming soon"

-- Most useful first. The first two start open, the rest folded.
local SECTIONS = {
    { key = "now",   label = "Available now",                  color = { 0.13, 0.42, 0.12 }, open = true },
    { key = "soon",  label = "Coming soon (next " .. SOON .. " levels)", color = { 0.12, 0.28, 0.55 }, open = true },
    { key = "later", label = "Later",                          color = { 0.58, 0.13, 0.08 } },
    { key = "other", label = "Not sold by your class trainer", color = { 0.45, 0.33, 0.16 } },
    { key = "known", label = "Already known",                  color = { 0.5, 0.4, 0.28 } },
}
local GROUPED = { later = true, other = true } -- one row per spell, not per rank

-- "needs the Mana Tide Totem talent", or "needs the talent" when the talent
-- has the spell's own name
local function TalentNeed(s)
    local t = ns.GetSpellName(s.talent)
    if t and t ~= ns.AbilityName(s) then return "needs the " .. t .. " talent" end
    return "needs the talent"
end

-- Has a trainer that teaches the whole class been read, in this build? (Starter
-- zone trainers only have low ranks.) Then a rank with no price isn't sold by
-- class trainers.
local function FullyRead() return Saved("priceBuild")[ns.PlayerClass()] == Stamp() end

local function RaceOK(s, race)
    if not s.race then return true end
    for _, r in ipairs(s.race) do if r == race then return true end end
    return false
end

-- Returns section key -> list of { s = ability, rank, n = number of ranks,
-- id = that rank's spell ID, level, need = why you can't train it yet }. A row
-- in a GROUPED section covers ranks rank..last (levels level..lastLevel), with
-- every rank's spell ID, number and level in ids, ranks and levels.
--   now    the next rank after the highest you know, and your level allows it;
--          also later ranks your level allows ("needs Rank 2 first"), and
--          weapon skills you can learn
--   soon   your level is too low, by up to SOON levels
--   later  further off, ranks 2+ of a talent spell whose talent you haven't
--          taken, and weapon skills for a higher level
--   other  not sold by class trainers: books, quests, portal trainers
--   known  one row per ability: the highest rank you know; weapon skills known
local function BuildTrainSections(spells)
    local plevel = UnitLevel("player") or 1
    local race = select(3, UnitRace("player"))
    local fullyRead = FullyRead()
    local by, groups = {}, {}
    for _, sec in ipairs(SECTIONS) do by[sec.key], groups[sec.key] = {}, {} end
    local function add(key, s, r, n, id, level, need)
        local g = GROUPED[key] and groups[key][s]
        if g then
            g.last, g.lastLevel = r, level
            g.ids[#g.ids + 1] = id
            g.ranks[#g.ranks + 1], g.levels[#g.levels + 1] = r, level
            return
        end
        local it = { s = s, rank = r, n = n, id = id, level = level, need = need, ids = { id },
            ranks = { r }, levels = { level } }
        if GROUPED[key] then groups[key][s] = it end
        table.insert(by[key], it)
    end
    for _, s in ipairs(spells) do
        if RaceOK(s, race) then
            local ranks = s[1] -- { id1, level1, id2, level2, ... }
            local n = math.floor(#ranks / 2)
            local highest = 0
            for r = n, 1, -1 do
                if ns.Knows(ranks[r * 2 - 1]) then highest = r; break end
            end
            if highest > 0 then
                add("known", s, highest, n, ranks[highest * 2 - 1], ranks[highest * 2])
            end
            for r = highest + 1, n do
                local id, level = ranks[r * 2 - 1], ranks[r * 2]
                local key, need
                if s.talent and highest == 0 then
                    -- rank 1 is the talent itself, not trainable
                    if r > 1 then key, need = "later", TalentNeed(s) end
                elseif fullyRead and not TrainCost(id) then
                    key = "other"
                elseif level <= plevel then
                    key = "now"
                    if r > highest + 1 then need = string.format("needs Rank %d first", r - 1) end
                elseif level <= plevel + SOON then
                    key = "soon"
                else
                    key = "later"
                end
                if key then add(key, s, r, n, id, level, need) end
            end
        end
    end
    -- the class's weapon skills (WeaponUI.lua), after the spells in each section
    local weapons = {}
    for _, s in ipairs(ns.WeaponList(ns.PlayerClass())) do
        local id = s.weapon.spell
        local level = s[1][2]
        local key = ns.Knows(id) and "known" or level <= plevel and "now" or "later"
        weapons[key] = weapons[key] or {}
        table.insert(weapons[key], { s = s, rank = 1, n = 1, id = id, level = level, ids = { id } })
    end

    local function byLevel(a, b)
        if a.level ~= b.level then return a.level < b.level end
        local x, y = ns.AbilityName(a.s), ns.AbilityName(b.s)
        if x ~= y then return x < y end
        return a.rank < b.rank
    end
    local function byName(a, b) return ns.AbilityName(a.s) < ns.AbilityName(b.s) end
    for key, items in pairs(by) do
        local sort = key == "known" and byName or byLevel
        table.sort(items, sort)
        if weapons[key] then
            table.sort(weapons[key], sort)
            for _, it in ipairs(weapons[key]) do items[#items + 1] = it end
        end
    end
    return by
end

---------------------------------------------------------------------------
-- The pane's list, styled like chapters of the book: one pool of row buttons,
-- each a section header or a two-line spell row (name over rank, level, cost).
---------------------------------------------------------------------------
local LIST_W = 440
local ROW_H, HEAD_H, HEAD_SIZE = 38, 30, 15 -- headers look the same open or folded
local GAP_OPEN, GAP_FOLDED = 14, 2 -- below a section
local NAME_X, NAME_W, LEVEL_X, LEVEL_W = 56, 230, 290, 70
local INK = { 0.149, 0.075, 0.024 } -- the native book's
local INK_SUB = INK
local INK_FADED = { 0.5, 0.4, 0.28 } -- what you already know
local HAS_TOTAL = { now = true, soon = true, later = true }

local pane, page, list
local rows = {}

-- The player's choice if they've folded or opened it, else the section's default.
-- (trainFolds2: the sections changed in 1.2.0, so older choices are dropped.)
local function Folded(sec)
    local choice = Saved("trainFolds2")[sec.key]
    if choice ~= nil then return choice end
    return not sec.open
end

local function RowEnter(self)
    local it = self.item
    if not it then return end
    -- ShowSpellTooltip reads .spell, .rank, .class and (for cost lines) .train
    self.spell, self.rank, self.class = it.s, it.rank, ns.PlayerClass()
    local costs = not it.s.weapon and self.sec.key ~= "known"
    self.train = costs and { level = it.level, other = self.sec.key == "other",
        now = self.sec.key == "now" } or nil
    if self.train and it.last then self.train.group = it end -- "Ranks 2-4": list each rank
    ns.ShowSpellTooltip(self)
end

local function Text(r, size, justify)
    local fs = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(ns.FontFile(), size, "")
    fs:SetShadowOffset(0, 0)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    fs:SetTextColor(unpack(INK_SUB))
    return fs
end

local function Wash(r, layer, alpha)
    local tex = r:CreateTexture(nil, layer)
    tex:SetAllPoints()
    tex:SetColorTexture(0.35, 0.2, 0.05, alpha)
    return tex
end

local function CreateRow(i)
    local r = CreateFrame("Button", nil, list.child)
    r:SetWidth(LIST_W)
    r:RegisterForClicks("LeftButtonUp")
    Wash(r, "HIGHLIGHT", 0.14)

    -- header: accent bar, fold mark, title, count and total, divider when open
    r.bar = r:CreateTexture(nil, "ARTWORK")
    r.bar:SetSize(3, 16)
    r.bar:SetPoint("TOPLEFT", 2, -6)
    r.mark = Text(r, 18)
    r.mark:SetPoint("LEFT", r.bar, "RIGHT", 8, 0)
    r.title = Text(r, 16)
    r.title:SetPoint("LEFT", r.bar, "RIGHT", 26, 0)
    r.title:SetTextColor(unpack(INK))
    r.total = Text(r, 12, "RIGHT")
    r.total:SetPoint("RIGHT", r, "TOPRIGHT", -4, -14)
    r.rule = r:CreateTexture(nil, "ARTWORK")
    r.rule:SetAtlas("spellbook-divider")
    r.rule:SetSize(LIST_W, LIST_W * 11 / 657)
    r.rule:SetPoint("BOTTOM", 0, 2)

    -- spell row: icon in its native frame, name over rank, level, cost
    r.stripe = Wash(r, "BACKGROUND", 0.06)
    r.look = ns.CreateSpellIcon(r, 32)
    r.look:SetPoint("LEFT", 14, 1)
    r.name = Text(r, 14)
    r.sub = Text(r, 12)
    r.sub:SetPoint("BOTTOMLEFT", NAME_X, 6)
    r.level = Text(r, 12)
    r.level:SetPoint("LEFT", LEVEL_X, 0)
    r.level:SetWidth(LEVEL_W)
    r.cost = Text(r, 12, "RIGHT")
    r.cost:SetPoint("RIGHT", -4, 0)
    r.cost:SetWidth(LIST_W - LEVEL_X - LEVEL_W - 8)

    r.headParts = { r.bar, r.mark, r.title, r.total, r.rule }
    r.itemParts = { r.stripe, r.look, r.name, r.sub, r.level, r.cost }
    r:SetScript("OnClick", function(self)
        if self.sec and not self.item then -- header: fold or unfold
            Saved("trainFolds2")[self.sec.key] = not Folded(self.sec)
            ns.RefreshTrain()
        elseif self.item and ns.IsLinkClick() then
            ns.LinkSpell(self.item.id)
        end
    end)
    r:SetScript("OnEnter", RowEnter)
    r:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = r
    return r
end

local function SetKind(r, header)
    for _, part in ipairs(r.headParts) do part:SetShown(header) end
    for _, part in ipairs(r.itemParts) do part:SetShown(not header) end
end

-- The cost of a list of rows (every rank of a grouped row), and how many ranks
-- have no known cost. Weapon skills aren't counted.
local function CostOf(items)
    local total, unknown = 0, 0
    for _, it in ipairs(items) do
        if not it.s.weapon then
            for _, id in ipairs(it.ids) do
                local c = TrainCost(id)
                if c then total = total + c else unknown = unknown + 1 end
            end
        end
    end
    return total, unknown
end

-- Fills a header row and returns its height
local function SetHeader(r, sec, items, folded)
    r.item, r.sec = nil, sec
    SetKind(r, true)
    local height = HEAD_H
    r:SetHeight(height)
    r.rule:SetShown(not folded)
    r.bar:SetColorTexture(sec.color[1], sec.color[2], sec.color[3], 1)
    r.mark:SetText(folded and "+" or "\226\128\147") -- en dash (UTF-8)
    r.mark:SetTextColor(unpack(sec.color))
    r.title:SetFont(ns.FontFile(), HEAD_SIZE, "")
    r.title:SetText(sec.label)
    local text = tostring(#items)
    local total, unknown = CostOf(items)
    if HAS_TOTAL[sec.key] and total > 0 then
        text = text .. "  \194\183  " .. (unknown > 0 and "at least " or "") .. ns.FormatMoney(total) -- middle dot (UTF-8)
    end
    r.total:SetText(text)
    return height
end

local SHOW_LEVEL = { soon = true, later = true, other = true }

-- Fills a spell row and returns its height. n: its place in the section
local function SetItem(r, sec, it, n)
    r.item, r.sec = it, sec
    SetKind(r, false)
    r:SetHeight(ROW_H)
    r.stripe:SetShown(n % 2 == 0)
    local s, weapon = it.s, it.s.weapon
    local passive = not weapon and ns.IsPassive(s) or false
    r.look.icon:SetTexture(ns.GetSpellIcon(it.id))
    r.look.icon:SetDesaturated(sec.key == "later" or sec.key == "other")
    r.look:SetLook(passive, s.talent ~= nil and not passive)

    local sub, level, cost
    if weapon then
        sub = sec.key ~= "known" and ns.WeaponWhere(weapon, ns.PlayerClass()) or ""
        level = sec.key == "later"
    else
        if it.last then
            sub = string.format("Ranks %d-%d", it.rank, it.last)
        else
            sub = it.n > 1 and ("Rank " .. it.rank) or s.note or (passive and "Passive") or ""
        end
        if it.need then sub = (sub ~= "" and sub .. ", " or "") .. it.need end
        level = SHOW_LEVEL[sec.key]
        if sec.key ~= "known" then
            local total = CostOf({ it })
            cost = total > 0 and total or nil
        end
    end
    local width = weapon and not level and (LIST_W - NAME_X - 4) or NAME_W
    r.name:ClearAllPoints()
    if sub == "" then r.name:SetPoint("LEFT", NAME_X, 0) else r.name:SetPoint("TOPLEFT", NAME_X, -5) end
    r.name:SetWidth(width)
    r.sub:SetWidth(width)
    local known = sec.key == "known"
    r.name:SetTextColor(unpack(known and INK_FADED or INK))
    r.sub:SetTextColor(unpack(known and INK_FADED or INK_SUB))
    r.name:SetText(ns.AbilityName(s))
    r.sub:SetText(sub)
    r.level:SetText(not level and "" or it.last and string.format("Level %d-%d", it.level, it.lastLevel)
        or ("Level " .. it.level))
    r.cost:SetText(cost and ns.FormatMoney(cost) or "")
    return ROW_H
end

-- The top line: the cost of everything left to buy from your class trainer
local function Summary(by)
    local total, unknown = 0, 0
    for _, key in ipairs({ "now", "soon", "later" }) do
        local t, u = CostOf(by[key])
        total, unknown = total + t, unknown + u
    end
    local who = string.format("Level %d %s", UnitLevel("player") or 1, ns.CLASS_NAMES[ns.PlayerClass()] or "")
    if total + unknown == 0 then return who .. ": nothing left to train" end
    if total == 0 then return who .. ": visit your class trainer to see costs" end
    return who .. ", total: " .. (unknown > 0 and "at least " or "") .. ns.FormatMoney(total)
end

-- Redraws the pane, if it's open
function ns.RefreshTrain()
    if not (pane and pane:IsVisible()) then return end
    local by = BuildTrainSections(ClassSpells())
    local y, i = 0, 0
    local function place()
        i = i + 1
        local r = rows[i] or CreateRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:Show()
        return r
    end
    for _, sec in ipairs(SECTIONS) do
        local items = by[sec.key]
        if #items > 0 then
            local folded = Folded(sec)
            y = y + SetHeader(place(), sec, items, folded)
            if not folded then
                for n, it in ipairs(items) do y = y + SetItem(place(), sec, it, n) end
            end
            y = y + (folded and GAP_FOLDED or GAP_OPEN)
        end
    end
    for j = i + 1, #rows do rows[j]:Hide() end
    list.child:SetHeight(math.max(1, y))
    local bar = list.ScrollBar or _G.JdruClassCodexTrainScrollScrollBar
    local scrolls = y > list:GetHeight()
    if bar then bar:SetShown(scrolls) end
    if not scrolls then list:SetVerticalScroll(0) end
    page.summary:SetText(Summary(by))
end

---------------------------------------------------------------------------
-- The pane: covers everything under the native spellbook's title bar. It's an
-- ordinary frame on top, so nothing of Blizzard's is changed or hidden. It's part
-- of the native window, not one of ours, so it isn't given to ns.HideInCombat: it
-- opens and closes with the spellbook.
---------------------------------------------------------------------------
local function CreatePane(root)
    pane = CreateFrame("Frame", "JdruClassCodexTrainPane", root)
    pane:SetPoint("TOPLEFT", 5, -24)
    pane:SetPoint("BOTTOMRIGHT", -5, 8)
    pane:SetFrameLevel(root:GetFrameLevel() + 300) -- above the book's page, below its border and portrait
    pane:EnableMouse(true)                         -- clicks and the wheel don't reach the book behind
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function() end)
    pane:Hide()
    local bg = pane:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(0.09, 0.07, 0.05, 1)

    page = ns.CreatePage(pane)
    page.header:SetText("What can I train")
    -- the total lines up with the section totals, clear of the page's edge
    page.summary:ClearAllPoints()
    page.summary:SetPoint("TOPRIGHT", page, "TOPLEFT", 50 + LIST_W - 4, -94)

    local back = CreateFrame("Button", nil, page.fg, "UIPanelButtonTemplate")
    back:SetSize(90, 22)
    back:SetPoint("TOPRIGHT", -56, -44)
    back:SetText("Spellbook")
    back:SetScript("OnClick", function() pane:Hide() end)

    list = CreateFrame("ScrollFrame", "JdruClassCodexTrainScroll", page.fg, "UIPanelScrollFrameTemplate")
    list:SetPoint("TOPLEFT", 50, -112)     -- below the heading, divider and summary
    list:SetPoint("BOTTOMLEFT", 50, 34)
    list:SetWidth(LIST_W)
    list.scrollBarHideable = true
    list.child = CreateFrame("Frame", nil, list)
    list.child:SetSize(LIST_W, 1)
    list:SetScrollChild(list.child)

    pane:SetScript("OnShow", function() ns.UpdateTrainTab(); ns.RefreshTrain() end)
    pane:SetScript("OnHide", function(self)
        self:Hide() -- also when the book closes, so it reopens on the spellbook
        ns.UpdateTrainTab()
    end)
end

function ns.TrainPaneShown() return pane ~= nil and pane:IsShown() end

function ns.HideTrainPane()
    if pane then pane:Hide() end
end

-- root: the native spellbook window
function ns.ToggleTrainPane(root)
    if not pane then CreatePane(root) end
    pane:SetShown(not pane:IsShown())
end

local ev = CreateFrame("Frame")
-- Unknown events are skipped by ns.RegisterEvents
ns.RegisterEvents(ev, "PLAYER_LOGIN", "TRAINER_SHOW", "TRAINER_CLOSED", "SPELLS_CHANGED",
    "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- left by earlier builds: 0.0.0 tests, and the section folds before 1.2.0
        for _, key in ipairs({ "costs", "trainCollapsed", "p", "a", "b", "g", "w", "trainFolds" }) do JdruClassCodexDB[key] = nil end
    elseif event == "TRAINER_SHOW" then
        trainerOpen = true
        C_Timer.After(0.2, function() ns.Try(ScanTrainer, 1) end)
    elseif event == "TRAINER_CLOSED" then
        trainerOpen = false
    else
        ns.RefreshTrain() -- learning a spell or levelling up changes the sections
    end
end)
