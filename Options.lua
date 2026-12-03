--[[ ClassCodex: Options.lua

The page under Options > AddOns > Jdru ClassCodex: what the addon does, the
window scale (JdruClassCodexDB.scale, also /codex scale and /codex reset), hiding
What can I train (JdruClassCodexDB.hideTrain), one spellbook entry per rank
(unless groupRanks), the minimap button (hideMinimap) and every slash command.

Uses the Settings API (canvas layout) when the client has it, else the old
Interface Options. /codex options opens it.
]]

local _, ns = ...

local DESCRIPTION = "Browse every class's spellbook and talent trees, with the real in-game tooltip and a role "
    .. "tag on each spell (Defensive, Crowd control, Interrupt and so on). Use it to learn what other classes can "
    .. "do, and what you can train next."

local COMMANDS = {
    { "/codex", "Open ClassCodex, on your target's class if you're targeting a player" },
    { "/codex <class> [talents]", "Open a class, e.g. /codex rogue or /codex mage talents" },
    { "/codex target [talents]", "Open your target's class" },
    { "/codex train", "What you can train, with your spellbook open" },
    { "/codex scale 0.5-1.5", "Window size" },
    { "/codex reset", "Put the window back in place, at the default size" },
    { "/codex options", "Open this page" },
}

local category -- Settings category, for /codex options

local function Build()
    local f = CreateFrame("Frame")
    f.name = ns.TITLE

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(40, 40)
    icon:SetPoint("TOPLEFT", 16, -16)
    icon:SetTexture(ns.ADDON_ICON)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    title:SetText(ns.TITLE .. ns.VERSION_TEXT)

    local by = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    by:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    by:SetText("Every class's spellbook and talents, in game")

    local desc = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -14)
    desc:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    desc:SetJustifyH("LEFT")
    desc:SetJustifyV("TOP")
    desc:SetText(DESCRIPTION)

    -- options
    local optHeader = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    optHeader:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)
    optHeader:SetText("Options")

    -- window scale: a plain slider, so it works on any client
    local scaleLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scaleLabel:SetPoint("TOPLEFT", optHeader, "BOTTOMLEFT", 0, -12)
    local slider = CreateFrame("Slider", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(180, 16)
    slider:SetPoint("LEFT", scaleLabel, "RIGHT", 12, 0)
    slider:SetMinMaxValues(0.5, 1.5)
    slider:SetValueStep(0.05)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    if slider.SetBackdrop then
        slider:SetBackdrop({
            bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
            edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
            tile = true, tileSize = 8, edgeSize = 8,
            insets = { left = 3, right = 3, top = 6, bottom = 6 },
        })
    end
    local function ShowScale(v) scaleLabel:SetText(string.format("Window scale: %.2f", v)) end
    slider:SetScript("OnValueChanged", function(self, v, userInput)
        v = math.floor(v * 20 + 0.5) / 20
        ShowScale(v)
        if userInput then ns.SetScale(v) end
    end)
    local reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    reset:SetSize(90, 22)
    reset:SetPoint("LEFT", slider, "RIGHT", 12, 0)
    reset:SetText("Default")
    reset:SetScript("OnClick", function()
        ns.ResetPosition()
        local v = ns.frame and ns.frame:GetScale() or 1
        slider:SetValue(v)
        ShowScale(v)
    end)

    local hide = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    hide:SetSize(26, 26)
    hide:SetPoint("TOPLEFT", scaleLabel, "BOTTOMLEFT", -4, -12)
    hide.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hide.label:SetPoint("LEFT", hide, "RIGHT", 4, 0)
    hide.label:SetText("Hide What can I train (the plus tab on your spellbook)")
    hide:SetScript("OnClick", function(self)
        JdruClassCodexDB.hideTrain = self:GetChecked() and true or nil
        ns.UpdateTrainTab()
    end)

    -- A checkbox under the last one, for a JdruClassCodexDB key
    local function Check(below, label, get, set)
        local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        c:SetSize(26, 26)
        c:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -2)
        c.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        c.label:SetPoint("LEFT", c, "RIGHT", 4, 0)
        c.label:SetText(label)
        c.get = get
        c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
        return c
    end
    local split = Check(hide, "List each spell rank separately",
        function() return not JdruClassCodexDB.groupRanks end,
        function(on)
            JdruClassCodexDB.groupRanks = not on or nil
            if ns.spellbook and ns.spellbook:IsVisible() then ns.RefreshSpellbook() end
        end)
    local minimap = Check(split, "Show the minimap button",
        function() return not JdruClassCodexDB.hideMinimap end,
        function(on)
            JdruClassCodexDB.hideMinimap = not on or nil
            ns.UpdateMinimap()
        end)

    -- slash commands
    local cmdHeader = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cmdHeader:SetPoint("TOPLEFT", minimap, "BOTTOMLEFT", 4, -14)
    cmdHeader:SetText("Slash commands")
    local prev = cmdHeader
    for _, c in ipairs(COMMANDS) do
        local cmd = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cmd:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -6)
        cmd:SetWidth(190)
        cmd:SetJustifyH("LEFT")
        cmd:SetText("|cffffd100" .. c[1] .. "|r")
        local what = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        what:SetPoint("LEFT", cmd, "RIGHT", 8, 0)
        what:SetPoint("RIGHT", f, "RIGHT", -24, 0)
        what:SetJustifyH("LEFT")
        what:SetText(c[2])
        prev = cmd
    end
    local keys = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    keys:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -12)
    keys:SetText("A key to open ClassCodex can be set in Options > Keybindings > AddOns.")

    f:SetScript("OnShow", function()
        hide:SetChecked(JdruClassCodexDB.hideTrain and true or false)
        for _, c in ipairs({ split, minimap }) do c:SetChecked(c.get() and true or false) end
        local v = JdruClassCodexDB.scale or (ns.frame and ns.frame:GetScale()) or 1
        slider:SetValue(v)
        ShowScale(v)
    end)
    return f
end

local function Register()
    local panel = Build()
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, ns.TITLE)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        category = panel
    end
end

function ns.OpenOptions()
    if not category then return end
    if InCombatLockdown() then -- opening the panel is restricted in combat
        print(ns.CHAT_PREFIX .. "the options can't open in combat.")
        return
    end
    if Settings and Settings.OpenToCategory and category.GetID then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(category)
        InterfaceOptionsFrame_OpenToCategory(category) -- the old panel needs it twice
    end
end

local ev = CreateFrame("Frame")
ns.RegisterEvents(ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local ok, err = pcall(Register)
    if not ok then print(ns.CHAT_PREFIX .. "couldn't add the options page: " .. tostring(err)) end
end)
