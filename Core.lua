--[[ ClassCodex: Core.lua
Shared constants and helpers, the main window, ns.state, ns.Show() and /codex.
Files load in .toc order and share one private table, ns.
]]

local addonName, ns = ...

---------------------------------------------------------------------------
-- Errors (ETHOS 7), copied from jdru-template/template/Shared.lua until this addon
-- moves to Shared.lua. Nothing is caught silently while "Report all errors" is
-- ticked on the options page: every error ns.Try catches then goes to the error
-- display (or BugSack) with its stack. Never use a bare pcall.
---------------------------------------------------------------------------
-- The saved table, found by name so this works before and without ns.db. A -dev copy
-- saves under the same name as the release.
local SAVED = (addonName:gsub("%-dev$", "")) .. "DB"

function ns.ReportingErrors()
    local saved = _G[SAVED]
    return type(saved) == "table" and saved.reportErrors == true
end

function ns.SetReportingErrors(on)
    if type(_G[SAVED]) ~= "table" then _G[SAVED] = {} end
    _G[SAVED].reportErrors = on and true or nil
end

-- Runs inside the error, so the error handler sees the whole stack
local function Report(err)
    geterrorhandler()(err)
    return err
end

-- Whether xpcall passes arguments on (retail's does); if not, they're wrapped
local XPCALL_ARGS = select(2, xpcall(function(v) return v end, Report, true)) == true

local function Guarded(fn, ...)
    if XPCALL_ARGS then return xpcall(fn, Report, ...) end
    local n, args = select("#", ...), { ... }
    return xpcall(function() return fn(unpack(args, 1, n)) end, Report)
end

-- pcall, for a call that may fail (a secret value, a missing function, a blocked
-- action): returns true and its results, or false and the error. With reporting on,
-- the error is reported too. With it off it's a plain pcall, cheap in busy code.
function ns.Try(fn, ...)
    if not ns.ReportingErrors() then return pcall(fn, ...) end
    return Guarded(fn, ...)
end

-- Runs code whose failure must always be seen: another addon's (a callback), or a
-- step of ours that something else mustn't wait on. If it fails, the error and its
-- stack go to the error handler, ticked or not, and this addon carries on. Returns
-- true if it ran without error.
function ns.SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    return (Guarded(fn, ...))
end

-- The "Report all errors" tick box, at the bottom of the options page
function ns.OptionsErrors(f)
    local b = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    b:SetPoint("BOTTOMLEFT", 16, 36)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", b, "RIGHT", 6, 0)
    label:SetText("Report all errors")
    b:SetHitRectInsets(0, -label:GetStringWidth() - 6, 0, 0)
    local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    note:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    note:SetJustifyH("LEFT")
    note:SetText("For finding bugs. Shows every error this addon catches, even harmless ones, in BugSack or with /console scriptErrors 1.")
    b:SetScript("OnShow", function(self) self:SetChecked(ns.ReportingErrors()) end)
    b:SetScript("OnClick", function(self) ns.SetReportingErrors(self:GetChecked()) end)
    return b
end

ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- ChrClasses IDs. The client's class masks use bit (ID - 1); 6 and 10 are
-- Death Knight and Monk, which don't exist here.
ns.CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }

ns.CLASS_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}

-- ChrRaces IDs as used in race lists (race = {1, 3}) in Data/Abilities.lua
ns.RACE_NAMES = {
    [1] = "Human", [2] = "Orc", [3] = "Dwarf", [4] = "Night Elf", [5] = "Undead", [6] = "Tauren",
    [7] = "Gnome", [8] = "Troll", [9] = "Goblin", [10] = "Blood Elf", [11] = "Draenei",
}

-- Talent tree key (TalentTab background name) -> display name
ns.TREE_NAMES = {
    WarriorArms = "Arms", WarriorFury = "Fury", WarriorProtection = "Protection",
    PaladinHoly = "Holy", PaladinProtection = "Protection", PaladinCombat = "Retribution",
    HunterBeastMastery = "Beast Mastery", HunterMarksmanship = "Marksmanship", HunterSurvival = "Survival",
    RogueAssassination = "Assassination", RogueCombat = "Combat", RogueSubtlety = "Subtlety",
    PriestDiscipline = "Discipline", PriestHoly = "Holy", PriestShadow = "Shadow",
    ShamanElementalCombat = "Elemental", ShamanEnhancement = "Enhancement", ShamanRestoration = "Restoration",
    MageArcane = "Arcane", MageFire = "Fire", MageFrost = "Frost",
    WarlockCurses = "Affliction", WarlockSummoning = "Demonology", WarlockDestruction = "Destruction",
    DruidBalance = "Balance", DruidFeralCombat = "Feral Combat", DruidRestoration = "Restoration",
}

-- Talent tree key -> its icon (TalentTab.SpellIconID)
ns.TREE_ICONS = {
    DruidBalance = 136096, DruidFeralCombat = 132276, DruidRestoration = 136041,
    HunterBeastMastery = 132164, HunterMarksmanship = 132222, HunterSurvival = 132215,
    MageArcane = 135932, MageFire = 135810, MageFrost = 135846,
    PaladinCombat = 135873, PaladinHoly = 135920, PaladinProtection = 135893,
    PriestDiscipline = 135987, PriestHoly = 237542, PriestShadow = 136207,
    RogueAssassination = 132292, RogueCombat = 132090, RogueSubtlety = 132320,
    ShamanElementalCombat = 136048, ShamanEnhancement = 136051, ShamanRestoration = 136052,
    WarlockCurses = 136145, WarlockDestruction = 136186, WarlockSummoning = 136172,
    WarriorArms = 132292, WarriorFury = 132347, WarriorProtection = 134952,
}

ns.TITLE = "Jdru ClassCodex"
ns.ADDON_ICON = "Interface\\Icons\\INV_Misc_Book_09" -- keep in step with the .toc IconTexture
ns.ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- circular mask texture (fallback)
ns.CHAT_PREFIX = "|cffffd100" .. ns.TITLE .. ":|r "

-- The release tag from the .toc, e.g. "v1.0.1"; a local copy still has the packager's
-- placeholder, so it's "dev"
do
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = get and get(addonName, "Version")
    ns.VERSION = type(version) == "string" and (version:find("@") and "dev" or "v" .. version:gsub("^v", "")) or nil
end
-- The version, in grey, to go after a title
ns.VERSION_TEXT = ns.VERSION and "  |cff999999" .. ns.VERSION .. "|r" or ""

---------------------------------------------------------------------------
-- API helpers. Each one copes with the API being missing, so the addon keeps
-- working if a client update renames something.
---------------------------------------------------------------------------
function ns.GetSpellName(id, fallback)
    local name
    if C_Spell and C_Spell.GetSpellName then
        name = C_Spell.GetSpellName(id)
    elseif GetSpellInfo then
        name = GetSpellInfo(id)
    end
    return name or fallback
end

function ns.GetSpellIcon(id, iconName)
    local tex
    if C_Spell and C_Spell.GetSpellTexture then
        tex = C_Spell.GetSpellTexture(id)
    elseif GetSpellTexture then
        tex = GetSpellTexture(id)
    end
    if tex then return tex end
    if iconName and iconName ~= "" then return "Interface\\Icons\\" .. iconName end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Runs fn once the client has the spell's data (tooltip text, name) loaded.
-- Other classes' spells often aren't cached until something asks for them.
function ns.WhenSpellLoaded(id, fn)
    if Spell and Spell.CreateFromSpellID then
        local spell = Spell:CreateFromSpellID(id)
        if spell and spell.ContinueOnSpellLoad and not spell:IsSpellEmpty() then
            spell:ContinueOnSpellLoad(fn)
            return
        end
    end
    fn()
end

-- Is this atlas (a named region of a texture sheet) in this client? Atlas names
-- come from wago.tools, table UiTextureAtlasMember; WoW Forever's own art has
-- the "-c60" suffix.
function ns.HasAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil
end

function ns.SetClassIcon(tex, class)
    local atlas = "classicon-" .. class:lower()
    if ns.HasAtlas(atlas) then
        tex:SetAtlas(atlas)
    elseif CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
        tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        tex:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
    else
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
end

-- A bronze frame around an icon: an outer coloured edge and a thin dark inner
-- line, drawn behind the icon. Plain colour textures, so it always shows (the
-- game's ornate icon-frame atlas drew blank for us).
-- Returns setColor(c): c is an {r, g, b} such as ns.GOLD, or false to hide the
-- coloured edge and keep just the dark line, or "none" to hide the border
-- completely (round passive icons have no square edge at all).
ns.BRONZE = { 0.62, 0.45, 0.22 }
ns.GOLD = { 1, 0.82, 0.1 }
function ns.AddBorder(owner, region, width, innerAlpha)
    width = width or 3
    local outer = owner:CreateTexture(nil, "BACKGROUND", nil, 1)
    outer:SetPoint("TOPLEFT", region, "TOPLEFT", -width, width)
    outer:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", width, -width)
    local inner = owner:CreateTexture(nil, "BACKGROUND", nil, 2)
    inner:SetPoint("TOPLEFT", region, "TOPLEFT", -1, 1)
    inner:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 1, -1)
    inner:SetColorTexture(0, 0, 0, innerAlpha or 1)
    local function setColor(c)
        inner:SetShown(c ~= "none")
        if c == "none" then outer:Hide() return end
        if c then outer:SetColorTexture(c[1], c[2], c[3], 1) end
        outer:SetShown(c and true or false)
    end
    setColor(ns.BRONZE)
    return setColor
end

-- Makes a mask texture a circle. Uses the client's scalable circle atlas when
-- it has one, else the old portrait mask file every client ships with.
function ns.SetCircleMask(mask)
    if mask.SetAtlas and ns.HasAtlas("CircleMaskScalable") then
        mask:SetAtlas("CircleMaskScalable")
    else
        mask:SetTexture(ns.ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
end

-- The client's own UI font, so Korean, Chinese and Russian clients get a font
-- that has their letters (FRIZQT__.TTF only covers Latin).
function ns.FontFile()
    local f = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
    return f or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

-- Every ClassCodex button tooltip (not spell tooltips) has this under its
-- title, so players can tell which addon a button belongs to.
function ns.AddCredit(tooltip)
    (tooltip or GameTooltip):AddLine(ns.TITLE, 0.55, 0.55, 0.55)
end

-- Register events safely. WoW Forever doesn't have every retail/Classic event
-- (LEARNED_SPELL_IN_TAB, for one), and registering an unknown event is an
-- error. Events the client doesn't know are skipped. Returns how many were
-- registered. Never pass COMBAT_LOG_EVENT_UNFILTERED: it's protected in
-- Forever, and that error can't be caught.
function ns.RegisterEvents(frame, ...)
    local valid = C_EventUtils and C_EventUtils.IsEventValid
    local n = 0
    for i = 1, select("#", ...) do
        local e = select(i, ...)
        if valid then
            if valid(e) then frame:RegisterEvent(e); n = n + 1 end
        elseif ns.Try(frame.RegisterEvent, frame, e) then
            n = n + 1
        end
    end
    return n
end

-- Windows out of the way in combat: hidden when it starts, back when it ends.
-- Only for plain frames: a secure one can't be shown or hidden in combat.
local combatWatched, combatHidden = {}, {}
ns.HidingForCombat = false -- true while windows are being hidden for combat: OnHide handlers check it

-- Watch a window. onRestore(frame), optional, reopens it instead of frame:Show(), and
-- may choose not to. A window opened during combat stays open.
function ns.HideInCombat(frame, onRestore)
    if combatWatched[frame] then return end
    combatWatched[frame] = onRestore or true
    frame:HookScript("OnShow", function(self) combatHidden[self] = nil end) -- opened again: not tucked away
end

local combatEvents = CreateFrame("Frame")
ns.RegisterEvents(combatEvents, "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED")
combatEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        ns.HidingForCombat = true
        for f in pairs(combatWatched) do
            if f:IsShown() then
                ns.Try(f.Hide, f)
                combatHidden[f] = true
            end
        end
        ns.HidingForCombat = false
        return
    end
    for f in pairs(combatHidden) do
        combatHidden[f] = nil
        local restore = combatWatched[f]
        if not f:IsShown() then
            if type(restore) == "function" then ns.SafeCall(restore, f) else f:Show() end
        end
    end
end)

-- Shift-click: put a spell link into the open chat box (or start one).
function ns.LinkSpell(id)
    if not id then return false end
    local link = (C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(id)) or (GetSpellLink and GetSpellLink(id))
    if not link then return false end
    if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return true end
    if ChatFrame_OpenChat then ChatFrame_OpenChat(link) return true end
    return false
end

-- True for the player's "link to chat" modifier (Shift by default)
function ns.IsLinkClick()
    if IsModifiedClick then return IsModifiedClick("CHATLINK") end
    return IsShiftKeyDown and IsShiftKeyDown()
end

function ns.ClassColor(class)
    local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[class]
    if c then return c.r, c.g, c.b end
    return 1, 0.82, 0
end

function ns.PlayerClass() return select(2, UnitClass("player")) end

-- Does the player know this spell (any rank ID)?
function ns.Knows(id)
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if bank and C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook then
        return C_SpellBook.IsSpellKnownOrInSpellBook(id, bank, false) -- false: not overrides
    end
    return IsPlayerSpell ~= nil and IsPlayerSpell(id) -- old name, only there with a game setting on
end

-- Copper amount as coins, or as "1g 20s" in the game's colourblind mode
function ns.FormatMoney(c)
    if not c then return nil end
    if GetMoneyString then return GetMoneyString(c) end
    local g, sv, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "g" end
    if sv > 0 then out[#out + 1] = sv .. "s" end
    if cp > 0 or #out == 0 then out[#out + 1] = cp .. "c" end
    return table.concat(out, " ")
end

---------------------------------------------------------------------------
-- Bookmark tabs: 32px icons on the classic spellbook tab backdrop, hanging off
-- a window's edge. Used for classes (left), specs (right) and the tabs on the
-- native spellbook. The tooltip comes from .label, .labelColor and .hint.
---------------------------------------------------------------------------
-- The native spellbook's selected-tab art. It's drawn for tabs on top of the
-- page, so it's turned a quarter for the open side to face the window.
-- inset: how far the open side sits inside the icon. nil if the art is missing.
local GLOW_ATLASES = { { "spellbook-Tab-Frame-Glow-C60", 1 }, { "spellbook-Tab-Frame-glow-gradient-C60", 0 } }
local function AddGlow(b, side, atlas, inset)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    local file = info and (info.file or info.filename)
    if not file then return nil end
    local l, r, t, bot = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local tex = b:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(file)
    tex:SetSize(32 * 38 / 35, 32 * 43 / 36) -- 43x38 around a 36x35 icon, turned
    if side == "LEFT" then
        tex:SetTexCoord(r, t, l, t, r, bot, l, bot) -- bottom edge to the right
        tex:SetPoint("RIGHT", -inset, 0)
    else
        tex:SetTexCoord(l, bot, r, bot, l, t, r, t) -- bottom edge to the left
        tex:SetPoint("LEFT", inset, 0)
    end
    tex:Hide()
    return tex
end

function ns.CreateBookmark(parent, side, onClick, name)
    local b = CreateFrame("Button", name, parent)
    b:SetSize(32, 32)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    b.bg:SetSize(64, 64)
    if side == "LEFT" then
        b.bg:SetTexCoord(1, 0, 0, 1) -- mirrored
        b.bg:SetPoint("TOPRIGHT", 3, 11)
    else
        b.bg:SetPoint("TOPLEFT", -3, 11)
    end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.glow = {}
    for _, g in ipairs(GLOW_ATLASES) do b.glow[#b.glow + 1] = AddGlow(b, side, g[1], g[2]) end
    if #b.glow == 0 then
        local tex = b:CreateTexture(nil, "OVERLAY")
        tex:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        tex:SetBlendMode("ADD")
        tex:SetAllPoints()
        tex:Hide()
        b.glow[1] = tex
    end
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, side == "LEFT" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        local c = self.labelColor or ns.GOLD
        GameTooltip:SetText(self.label or "", c[1], c[2], c[3])
        if self.label ~= ns.TITLE then ns.AddCredit() end
        if self.hint then GameTooltip:AddLine(self.hint, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    function b:SetSelected(on)
        for _, tex in ipairs(self.glow) do tex:SetShown(on) end
    end
    return b
end

---------------------------------------------------------------------------
-- Main window. Sized 1:1 with the native spellbook and talent windows, whose scale
-- MatchScale() copies. The header row and page have the same padding as the native book.
--
--        +-----------------------------------------+
--        | title bar                               |
--        | spec icons        [Spellbook][Talents]  |
-- class  +-----------------------------------------+  role
-- tabs   | content: parchment page or talent trees |  tabs
--        +-----------------------------------------+
---------------------------------------------------------------------------
-- The native spellbook's and talent window's own sizes
local SIZES = { spells = { 577, 720 }, talents = { 1218, 708 } }
local PAD, TOP, BOTTOM = 5, 74, 8  -- content insets: sides, title bar + header row, bottom
ns.HEADER_Y = -60                  -- centre of the Spellbook/Talents buttons, under the search box
ns.TAB_Y, ns.TAB_STEP = -110, 50   -- centre of the first bookmark, and the step between them
local TAB_REACH = 40               -- how far bookmarks stick out, kept on screen
local MODE_W, MODE_H = 86, 22      -- Spellbook/Talents buttons
local OPEN_GAP = 80                -- gap to the native book: its tabs plus our class tabs

local frame

local function CreateWindow()
    local f = CreateFrame("Frame", "JdruClassCodexFrame", UIParent, "PortraitFrameTemplate")
    local pc = type(f.PortraitContainer) == "table" and f.PortraitContainer
    local portrait = pc and pc.portrait or (type(f.portrait) == "table" and f.portrait) or nil
    if portrait then
        -- set the texture directly and round it with a mask (not SetPortraitToTexture)
        portrait:SetTexture(ns.ADDON_ICON)
        portrait:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- trims the icon's built-in border
        if portrait.AddMaskTexture and pc and pc.CreateMaskTexture then
            local mask = pc:CreateMaskTexture()
            ns.SetCircleMask(mask)
            mask:SetAllPoints(portrait)
            portrait:AddMaskTexture(mask)
        end
    end
    return f
end

local function CreateMainFrame()
    local f = CreateWindow()
    f:SetSize(unpack(SIZES.spells))
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetClampRectInsets(-TAB_REACH, TAB_REACH, 0, 0)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- Saved by the top-left corner. Only the spellbook's place is kept: the
        -- talent view always opens in the middle.
        local left, top = self:GetLeft(), self:GetTop()
        if left and top and ns.state.mode ~= "talents" then JdruClassCodexDB.pos = { "TOPLEFT", "BOTTOMLEFT", left, top } end
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left or 0, top or 0)
    end)
    f:Hide()
    tinsert(UISpecialFrames, "JdruClassCodexFrame") -- close with Escape
    ns.HideInCombat(f) -- out of the way in a fight, back afterwards

    f.classTabs = {}
    for i, class in ipairs(ns.CLASSES) do
        local b = ns.CreateBookmark(f, "LEFT", function() ns.Show(class) end)
        b:SetPoint("RIGHT", f, "TOPLEFT", 0, ns.TAB_Y - (i - 1) * ns.TAB_STEP)
        ns.SetClassIcon(b.icon, class)
        b.label = ns.CLASS_NAMES[class]
        b.labelColor = { ns.ClassColor(class) }
        f.classTabs[class] = b
    end

    local function ModeButton(label, mode, x)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(MODE_W, MODE_H)
        b:SetFrameLevel(f:GetFrameLevel() + 20) -- above the talent backdrop
        b:SetPoint("RIGHT", f, "TOPRIGHT", x, ns.HEADER_Y)
        b:SetText(label)
        b:SetScript("OnClick", function() ns.Show(nil, mode) end)
        return b
    end
    f.talentsBtn = ModeButton("Talents", "talents", -14)
    f.spellsBtn = ModeButton("Spellbook", "spells", -14 - MODE_W - 4)

    -- content area shared by both views
    f.content = CreateFrame("Frame", nil, f)
    f.content:SetPoint("TOPLEFT", PAD, -TOP)
    f.content:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    return f
end

-- What the window is showing.
--   class: "ROGUE" etc.  mode: "spells" or "talents"
--   tab:   a spec tab index (1 = All specs), or "weapons"
--   role:  a role key from ns.ROLES filtering the grid, or nil for all
ns.state = { class = nil, mode = "spells", tab = 1, role = nil }

-- 1:1 with the native spellbook: copy its scale unless the player chose one
local function MatchScale(f)
    local book = PlayerSpellsFrame
    local s = JdruClassCodexDB.scale
    local ui = UIParent:GetEffectiveScale()
    local bs = not s and book and book.GetEffectiveScale and book:GetEffectiveScale()
    if bs and ui and ui > 0 then s = bs / ui end
    f:SetScale(s or 1)
end

-- Where the window opens: where it was last dragged to, otherwise just right of
-- the native spellbook when that is open, otherwise the middle of the screen.
-- It is never anchored to the spellbook, so it can always be dragged freely.
local function PlaceWindow(f)
    f:ClearAllPoints()
    local p = JdruClassCodexDB.pos
    if p and p[1] == "TOPLEFT" and p[2] == "BOTTOMLEFT" then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[3], p[4])
        return
    end
    local book = PlayerSpellsFrame
    if book and book:IsShown() and book:GetRight() and book:GetTop() then
        local k = book:GetEffectiveScale() / f:GetEffectiveScale() -- book coords -> ours
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", book:GetRight() * k + OPEN_GAP, book:GetTop() * k)
        return
    end
    f:SetPoint("CENTER")
end

function ns.ResetPosition()
    JdruClassCodexDB.pos, JdruClassCodexDB.scale = nil, nil
    if frame then
        MatchScale(frame)
        PlaceWindow(frame)
    end
end

function ns.SetScale(v)
    v = tonumber(v)
    if not v or v < 0.5 or v > 1.5 then return false end
    JdruClassCodexDB.scale = v
    if frame then
        -- keep the top-left corner where it is on screen
        local old, left, top = frame:GetScale(), frame:GetLeft(), frame:GetTop()
        frame:SetScale(v)
        if left and top and old and old > 0 then
            left, top = left * old / v, top * old / v
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            -- only the spellbook's place is saved (see OnDragStop)
            if JdruClassCodexDB.pos and ns.state.mode ~= "talents" then
                JdruClassCodexDB.pos = { "TOPLEFT", "BOTTOMLEFT", left, top }
            end
        end
    end
    return true
end

-- Opens the window (building it the first time). Both arguments are optional:
-- nil keeps the current class / mode.
function ns.Show(class, mode)
    if not frame then
        frame = CreateMainFrame()
        ns.frame = frame
        ns.CreateSpellbook(frame.content)
        ns.CreateTalents(frame.content)
    end
    local st = ns.state
    if class and class ~= st.class then st.tab = 1 end
    st.class = class or st.class or JdruClassCodexDB.lastClass or "ROGUE"
    local newMode = (mode or st.mode) ~= st.mode
    st.mode = mode or st.mode
    JdruClassCodexDB.lastClass = st.class

    frame:SetSize(unpack(SIZES[st.mode] or SIZES.spells))
    local opening = not frame:IsShown()
    if opening then MatchScale(frame) end
    if opening or newMode then
        -- The wide talent view opens in the middle of the screen; it can still be
        -- dragged. The spellbook goes back to where it was.
        if st.mode == "talents" then
            frame:ClearAllPoints()
            frame:SetPoint("CENTER")
        else
            PlaceWindow(frame)
        end
    end
    for c, b in pairs(frame.classTabs) do b:SetSelected(c == st.class) end
    if frame.SetTitle then frame:SetTitle(ns.TITLE .. ": " .. ns.CLASS_NAMES[st.class] .. ns.VERSION_TEXT) end
    frame.spellsBtn:SetEnabled(st.mode ~= "spells")
    frame.talentsBtn:SetEnabled(st.mode ~= "talents")

    ns.spellbook:SetShown(st.mode == "spells")
    ns.talents:SetShown(st.mode == "talents")
    if st.mode == "spells" then ns.RefreshSpellbook() else ns.RefreshTalents() end
    frame:Show()
end

-- Opens the window on a view ("spells" or "talents"), or closes it if it's there already
function ns.Toggle(mode)
    if frame and frame:IsShown() and ns.state.mode == mode then frame:Hide() else ns.Show(nil, mode) end
end

---------------------------------------------------------------------------
-- Slash commands & key binding (Bindings.xml)
---------------------------------------------------------------------------
-- The target's class, or nil. The game may keep target info secret, and even
-- testing a secret value can be an error.
local function TargetClass()
    local ok, class = ns.Try(function()
        if UnitIsPlayer("target") then return (select(2, UnitClass("target"))) end
    end)
    if not ok or (issecretvalue and issecretvalue(class)) then return nil end
    return class and ns.CLASS_NAMES[class] and class or nil
end

-- "rog", "Rogue", "ROGUE" -> "ROGUE"
local function FindClass(arg)
    arg = arg:lower()
    for _, c in ipairs(ns.CLASSES) do
        if c:lower() == arg or ns.CLASS_NAMES[c]:lower():find(arg, 1, true) == 1 then return c end
    end
end

SLASH_JDRUCLASSCODEX1 = "/codex"
SlashCmdList.JDRUCLASSCODEX = function(msg)
    msg = strtrim(msg or "")
    local first, rest = msg:match("^(%S*)%s*(.-)$")
    local mode = (rest == "talents" or rest == "t") and "talents" or nil
    if first == "" then
        -- the key binding runs this too: a second press always closes
        if frame and frame:IsShown() then return frame:Hide() end
        local tc = TargetClass()
        return ns.Show(tc)
    elseif first == "target" or first == "t" then
        local tc = TargetClass()
        if not tc then return print(ns.CHAT_PREFIX .. "target a player first.") end
        return ns.Show(tc, mode)
    elseif first == "reset" then
        ns.ResetPosition()
        return print(ns.CHAT_PREFIX .. "window position and size reset.")
    elseif first == "scale" then
        if ns.SetScale(rest) then return print(ns.CHAT_PREFIX .. "scale set to " .. rest .. ".") end
        return print(ns.CHAT_PREFIX .. "/codex scale 0.5-1.5 (default: same as the spellbook; /codex reset)")
    elseif first == "train" then
        return ns.ShowTrain()
    elseif first == "options" or first == "config" or first == "settings" then
        return ns.OpenOptions()
    end
    local c = FindClass(first)
    if c then return ns.Show(c, mode) end
    print(ns.CHAT_PREFIX .. "/codex [class] [talents]  |  /codex target  |  /codex train  |  /codex reset  |  /codex scale 1  |  /codex options")
end

BINDING_HEADER_JDRUCLASSCODEX = ns.TITLE
BINDING_NAME_JDRUCLASSCODEX_TOGGLE = "Toggle " .. ns.TITLE

-- JdruClassCodexDB (saved per account) holds:
--   pos, scale       window position and size          lastClass       class last viewed
--   hideTrain        What can I train hidden in Options   trainFolds2     its folded sections
--   groupRanks       one spellbook entry per spell, not per rank   hideMinimap, minimapAngle, minimapPinned
--   prices, quoted, scans, priceBuild   training costs (TrainUI.lua)
--   reportErrors     the Report all errors box (ns.Try, at the top of this file)
local ev = CreateFrame("Frame")
ns.RegisterEvents(ev, "ADDON_LOADED")
ev:SetScript("OnEvent", function(self, _, name)
    if name == addonName then
        JdruClassCodexDB = JdruClassCodexDB or {}
        self:UnregisterEvent("ADDON_LOADED")
    end
end)
