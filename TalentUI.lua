--[[ ClassCodex: TalentUI.lua

The talent view: a class's three trees, read-only, laid out and drawn like WoW
Forever's own talent window (Blizzard_ClassTalentsFrame) with every talent
learned, from Data/Talents.lua.

  ns.Talents[CLASS] = { tree, tree, tree }
  tree   = { key = "RogueCombat", talents = { talent, ... } }
  talent = { name, icon, row, col, maxRank, rank1Text, maxRankText,
             spell = talent spell ID, pts = points needed in the tree,
             req = { row, col, points } (prerequisite), mods = { ability IDs } }

Tooltips show both rank texts, the requirements and which spells the talent
changes ("Affects:", from ns.GetModIndex in SpellbookUI.lua). Shift-click links.
]]

local _, ns = ...

-- Native measurements, from the top left of the native talents frame
local VIEW_W, VIEW_H, VIEW_Y = 1212, 681, 4 -- the view, centred this far above the window's bottom
local BG_H = 701                            -- backdrop, from the bottom of the view
local ART_TOP, ART_BOTTOM = 70, 36          -- class art, inset from the backdrop
local TREE_X = { 113, 513, 919 }            -- centre of each tree's first column
local TREE_Y, STEP = -220, 60               -- centre of the first row, and the step between talents
local HEADER_X, HEADER_Y, HEADER_STEP = 138, -146, 400
local BTN, ICON = 40, 36
local RANK_FONT = "SystemFont16_Shadow_ThickOutline"
local view, art
local trees = {}

-- Centre of a talent, from the tree's first one
local function TalentPos(row, col)
    return col * STEP, -row * STEP
end

-- A texture from an atlas, at its own size, or nil if this client doesn't have it
local function Art(parent, layer, atlas, sublevel)
    if not ns.HasAtlas(atlas) then return nil end
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetAtlas(atlas, true)
    return tex
end

local function ShowTalentTooltip(btn)
    local t, tree = btn.talent, btn.tree
    if not t then return end
    local treeName = ns.TREE_NAMES[tree.key] or tree.key
    GameTooltip:SetOwner(btn, "ANCHOR_CURSOR_RIGHT")
    GameTooltip:SetText(t[1], 1, 1, 1)
    GameTooltip:AddLine(string.format("%s talent, %d %s", treeName, t[5], t[5] == 1 and "rank" or "ranks"), 1, 0.82, 0)
    if t.pts > 0 then
        GameTooltip:AddLine(string.format("Requires %d points in %s", t.pts, treeName), 1, 0.3, 0.3)
    end
    if t.req then
        for _, other in ipairs(tree.talents) do
            if other[3] == t.req[1] and other[4] == t.req[2] then
                GameTooltip:AddLine(string.format("Requires %d points in %s", t.req[3], other[1]), 1, 0.3, 0.3)
            end
        end
    end
    GameTooltip:AddLine(" ")
    if t[5] > 1 and t[7] then
        GameTooltip:AddLine("Rank 1:", 1, 0.82, 0)
        GameTooltip:AddLine(t[6], 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("Rank %d (max):", t[5]), 1, 0.82, 0)
        GameTooltip:AddLine(t[7], 0.4, 1, 0.4, true)
    else
        GameTooltip:AddLine(t[6], 1, 1, 1, true)
    end
    local affects = ns.GetModIndex(ns.state.class).byTalent[t]
    if affects then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Affects: " .. table.concat(affects, ", "), 0.6, 0.8, 1, true)
    end
    GameTooltip:Show()
end

local function CreateTalentButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(BTN, BTN)
    b:SetFrameLevel(parent:GetFrameLevel() + 5) -- above the arrows
    local shadow = Art(b, "BACKGROUND", "talents-node-square-shadow")
    if shadow then shadow:SetPoint("CENTER") end
    b.icon = b:CreateTexture(nil, "BORDER")
    b.icon:SetPoint("CENTER")
    b.icon:SetSize(ICON, ICON)
    local border = Art(b, "ARTWORK", "talents-node-square-yellow")
    if border then
        border:SetPoint("CENTER")
        local hover = Art(b, "HIGHLIGHT", "talents-node-square-yellow")
        hover:SetPoint("CENTER")
        hover:SetBlendMode("ADD")
    else
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        ns.AddBorder(b, b.icon, 2)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    end
    b.rank = b:CreateFontString(nil, "OVERLAY", _G[RANK_FONT] and RANK_FONT or "NumberFontNormal")
    b.rank:SetPoint("BOTTOM", 11, 4)
    b.rank:SetTextColor((YELLOW_FONT_COLOR or NORMAL_FONT_COLOR):GetRGB())
    b:SetScript("OnEnter", ShowTalentTooltip)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self)
        if self.talent and ns.IsLinkClick() then ns.LinkSpell(self.talent.spell) end
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

-- A tree's header: round icon in a ring, name, gold divider
local function CreateHeader(i)
    local h = CreateFrame("Frame", nil, view)
    h:SetSize(48, 48)
    h:SetPoint("CENTER", view, "TOPLEFT", HEADER_X + (i - 1) * HEADER_STEP, HEADER_Y)
    h.icon = h:CreateTexture(nil, "BORDER")
    h.icon:SetSize(36, 36)
    h.icon:SetPoint("CENTER", -3, 3)
    local mask = h:CreateMaskTexture()
    ns.SetCircleMask(mask)
    mask:SetSize(40, 40)
    mask:SetPoint("CENTER", -2, 2)
    h.icon:AddMaskTexture(mask)
    local divider = Art(h, "OVERLAY", "Talents-small-divider-c60", 1)
    if divider then divider:SetPoint("BOTTOM", 60, -20) end
    local ring = Art(h, "OVERLAY", "Talents-Main-Ring-c60", 2)
    if ring then ring:SetPoint("CENTER", h.icon) end
    h.name = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    local font, size = h.name:GetFont()
    if font then h.name:SetFont(font, size, "OUTLINE") end
    h.name:SetDrawLayer("OVERLAY", 3)
    h.name:SetPoint("LEFT", 54, 2)
    return h
end

local function CreateTree(i)
    local f = CreateFrame("Frame", nil, view)
    f:SetSize(1, 1)
    f:SetPoint("CENTER", view, "TOPLEFT", TREE_X[i], TREE_Y)
    f.header = CreateHeader(i)
    f.buttons, f.arrows = {}, {}
    return f
end

-- How far from a talent's centre an arrow stops, as a share of half its size:
-- 1.2 straight on, more towards the corners
local function EdgeOffset(angle)
    local quarter, eighth = math.pi / 2, math.pi / 4
    return 1.2 + 0.3 * math.abs((eighth + angle) % quarter - eighth)
end

-- An arrow from a prerequisite to the talent that needs it
local function DrawArrow(tree, idx, fromRow, fromCol, toRow, toCol)
    local arrow = tree.arrows[idx]
    if not arrow then
        arrow = { line = tree:CreateLine(nil, "ARTWORK") }
        if ns.HasAtlas("talents-arrow-line-yellow") then
            arrow.line:SetAtlas("talents-arrow-line-yellow")
            arrow.line:SetThickness(6)
        else
            arrow.line:SetColorTexture(0.75, 0.65, 0.4, 0.8)
            arrow.line:SetThickness(3)
        end
        arrow.head = Art(tree, "OVERLAY", "talents-arrow-head-yellow")
        tree.arrows[idx] = arrow
    end
    local x1, y1 = TalentPos(fromRow, fromCol)
    local x2, y2 = TalentPos(toRow, toCol)
    local angle = math.atan2(y1 - y2, x1 - x2) -- from the talent back to its prerequisite
    local reach = BTN / 2 * EdgeOffset(angle)
    local endX, endY = x2 + reach * math.cos(angle), y2 + reach * math.sin(angle)
    arrow.line:SetStartPoint("CENTER", tree, x1, y1)
    arrow.line:SetEndPoint("CENTER", tree, endX, endY)
    arrow.line:Show()
    if arrow.head then
        arrow.head:ClearAllPoints()
        arrow.head:SetPoint("CENTER", tree, "CENTER", endX, endY)
        arrow.head:SetRotation(angle - math.pi / 2)
        arrow.head:Show()
    end
end

-- The frame around the class art, and the dividers between the trees
local function AddFrameArt()
    local border = Art(view, "OVERLAY", "Talents-inner-frame-c60")
    if border then
        border:SetPoint("TOPLEFT", art, -2, 4)
        border:SetPoint("BOTTOMRIGHT", art, 2, -4)
    end
    for _, d in ipairs({ { "left", "TOPRIGHT", 95 }, { "right", "TOPLEFT", -95 } }) do
        local across = Art(view, "OVERLAY", "Talents-divider-" .. d[1] .. "-c60", 1)
        if across then
            across:SetPoint(d[2], art, "TOP")
            local down = Art(view, "OVERLAY", "Talents-divider-vertical-c60", 1)
            if down then down:SetPoint("TOP", across, "CENTER", d[3], -60) end
        end
    end
end

function ns.CreateTalents(parent)
    view = CreateFrame("Frame", nil, parent)
    view:SetSize(VIEW_W, VIEW_H)
    view:SetPoint("BOTTOM", ns.frame, "BOTTOM", 0, VIEW_Y) -- the native frame's place in its window
    ns.talents = view

    local bg = Art(view, "BACKGROUND", "Talents-Background-c60", 0)
    if not bg then
        bg = view:CreateTexture(nil, "BACKGROUND", nil, 0)
        bg:SetColorTexture(0.05, 0.05, 0.06, 1)
    end
    bg:SetPoint("TOPLEFT", view, "BOTTOMLEFT", 0, BG_H)
    bg:SetPoint("BOTTOMRIGHT")
    art = view:CreateTexture(nil, "BACKGROUND", nil, 1) -- the class's scene, set in RefreshTalents
    art:SetPoint("TOPLEFT", bg, 0, -ART_TOP)
    art:SetPoint("BOTTOMRIGHT", bg, 0, ART_BOTTOM)
    AddFrameArt()

    for i = 1, 3 do trees[i] = CreateTree(i) end
end

function ns.RefreshTalents()
    local class = ns.state.class
    local atlas = "talent-background-" .. class:lower()
    local hasArt = ns.HasAtlas(atlas) or false
    if hasArt then art:SetAtlas(atlas) end
    art:SetShown(hasArt)

    local data = ns.Talents[class] or {}
    for i, f in ipairs(trees) do
        local tree = data[i]
        for _, b in ipairs(f.buttons) do b:Hide() end
        for _, a in ipairs(f.arrows) do
            a.line:Hide()
            if a.head then a.head:Hide() end
        end
        f:SetShown(tree ~= nil)
        f.header:SetShown(tree ~= nil)
        if tree then
            f.header.name:SetText(ns.TREE_NAMES[tree.key] or tree.key)
            f.header.icon:SetTexture(ns.TREE_ICONS[tree.key])
            local arrows = 0
            for j, t in ipairs(tree.talents) do
                local b = f.buttons[j] or CreateTalentButton(f)
                f.buttons[j] = b
                b.talent, b.tree = t, tree
                b:ClearAllPoints()
                b:SetPoint("CENTER", f, "CENTER", TalentPos(t[3], t[4]))
                b.icon:SetTexture(t[2] or ns.GetSpellIcon(t.spell))
                b.rank:SetText(t[5])
                b:Show()
                if t.req then
                    arrows = arrows + 1
                    DrawArrow(f, arrows, t.req[1], t.req[2], t[3], t[4])
                end
            end
        end
    end
end
