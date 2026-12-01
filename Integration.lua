--[[ ClassCodex: Integration.lua
Two bookmark tabs on the native spellbook, below Clique's: ClassCodex, and What can
I train. Plain buttons, wrapped in pcall, so a Blizzard change can only remove the
tabs. PlayerSpellsFrame loads on demand.
]]

local _, ns = ...

local TAB_TOP = -175 -- Clique's tab is at -125; ours go below it

local codexTab, trainTab

local function PlayOpenSound()
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_SPELLBOOK_OPEN then PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN) end
end

-- Is the native window on its spellbook (not on talents)?
local function OnSpellbook()
    local book = PlayerSpellsFrame and PlayerSpellsFrame.SpellBookFrame
    return not book or book:IsShown()
end

-- The train tab only shows on the spellbook, and not if it's hidden in Options.
-- It's lit while its pane is open.
function ns.UpdateTrainTab()
    if not trainTab then return end
    local show = OnSpellbook() and not JdruClassCodexDB.hideTrain
    if not show and ns.TrainPaneShown() then ns.HideTrainPane() end
    trainTab:SetShown(show)
    trainTab:SetSelected(ns.TrainPaneShown())
end

local function Attach()
    local root = PlayerSpellsFrame
    codexTab = ns.CreateBookmark(root, "RIGHT", function()
        ns.Toggle(OnSpellbook() and "spells" or "talents")
        PlayOpenSound()
    end, "JdruClassCodexSpellbookButton")
    codexTab:SetPoint("LEFT", root, "TOPRIGHT", 0, TAB_TOP)
    codexTab.icon:SetTexture(ns.ADDON_ICON)
    codexTab.label = ns.TITLE
    codexTab.hint = "Browse other classes' spells and talents"

    trainTab = ns.CreateBookmark(root, "RIGHT", function()
        ns.ToggleTrainPane(root)
        PlayOpenSound()
    end, "JdruClassCodexTrainButton")
    trainTab:SetPoint("LEFT", root, "TOPRIGHT", 0, TAB_TOP - ns.TAB_STEP)
    trainTab.icon:SetColorTexture(0.12, 0.09, 0.05, 1)
    trainTab.plus = trainTab:CreateTexture(nil, "ARTWORK", nil, 1)
    trainTab.plus:SetSize(26, 26)
    trainTab.plus:SetPoint("CENTER")
    trainTab.plus:SetTexture("Interface\\Buttons\\UI-PlusButton-Up")
    trainTab.label = "What can I train"
    trainTab.hint = "Spells and ranks you can learn now, and what's coming up"
    ns.UpdateTrainTab()
    if root.SpellBookFrame then
        root.SpellBookFrame:HookScript("OnShow", ns.UpdateTrainTab)
        root.SpellBookFrame:HookScript("OnHide", ns.UpdateTrainTab)
    end
end

-- /codex train
function ns.ShowTrain()
    if JdruClassCodexDB.hideTrain then
        return print(ns.CHAT_PREFIX .. "What can I train is hidden. Turn it back on in /codex options.")
    end
    if not (trainTab and PlayerSpellsFrame and PlayerSpellsFrame:IsShown() and OnSpellbook()) then
        return print(ns.CHAT_PREFIX .. "open your spellbook, then click the plus tab on its right edge.")
    end
    if not ns.TrainPaneShown() then ns.ToggleTrainPane(PlayerSpellsFrame) end
end

local function TryAttach()
    if codexTab or not PlayerSpellsFrame then return end
    local ok, err = pcall(Attach)
    if not ok then
        print(ns.CHAT_PREFIX .. "couldn't add the spellbook tabs (" .. tostring(err) .. "). Use /codex instead.")
    end
end

-- PlayerSpellsFrame only exists once Blizzard_PlayerSpells has loaded
if EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("Blizzard_PlayerSpells", TryAttach)
end
local f = CreateFrame("Frame")
ns.RegisterEvents(f, "PLAYER_LOGIN")
f:SetScript("OnEvent", TryAttach)
