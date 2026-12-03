--[[ ClassCodex: Minimap.lua

The minimap button: click to open or close ClassCodex (like /codex),
right-click for a small menu, drag to move it around the edge. Same look and
behaviour as the other Jdru addons' buttons.

JdruClassCodexDB: hideMinimap (Options), minimapAngle, minimapPinned.
]]

local _, ns = ...

local DEFAULT_ANGLE = 225 -- degrees around the minimap: bottom-left, the usual spot for addon buttons

local button

local function Place()
    local angle = math.rad(JdruClassCodexDB.minimapAngle or DEFAULT_ANGLE)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local x, y = GetCursorPosition()
    if not mx then return end
    JdruClassCodexDB.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx)) % 360
    Place()
end

local function StopFollowing(self) self:SetScript("OnUpdate", nil) end

local function ShowMenu()
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return ns.OpenOptions() end
    -- not on the button: addons that collect minimap buttons keep it hidden
    MenuUtil.CreateContextMenu(UIParent, function(_, root)
        root:CreateTitle(ns.TITLE)
        root:CreateButton("Options", function() ns.OpenOptions() end)
        root:CreateCheckbox("Pin this button",
            function() return JdruClassCodexDB.minimapPinned end,
            function() JdruClassCodexDB.minimapPinned = not JdruClassCodexDB.minimapPinned or nil end)
    end)
end

local function Build()
    button = CreateFrame("Button", "JdruClassCodexMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", 7, -5)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexture(ns.ADDON_ICON)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function(_, which)
        GameTooltip:Hide()
        if which == "RightButton" then ShowMenu() else SlashCmdList.JDRUCLASSCODEX("") end
    end)
    button:SetScript("OnDragStart", function(self)
        if JdruClassCodexDB.minimapPinned then return end
        GameTooltip:Hide()
        self:SetScript("OnUpdate", FollowCursor)
    end)
    button:SetScript("OnDragStop", StopFollowing)
    button:SetScript("OnHide", StopFollowing)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(ns.TITLE)
        GameTooltip:AddLine("Click to open. Right-click for the menu.", 1, 1, 1)
        if not JdruClassCodexDB.minimapPinned then GameTooltip:AddLine("Drag to move.", 1, 1, 1) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function ns.UpdateMinimap()
    if not Minimap then return end
    local show = not JdruClassCodexDB.hideMinimap
    if not button then
        if not show then return end
        Build()
    end
    Place()
    button:SetShown(show)
end

local ev = CreateFrame("Frame")
ns.RegisterEvents(ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local ok, err = pcall(ns.UpdateMinimap)
    if not ok then print(ns.CHAT_PREFIX .. "couldn't add the minimap button: " .. tostring(err)) end
end)
