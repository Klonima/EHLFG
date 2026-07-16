-- EHLFG minimap button: left-click opens the group browser; drag along the
-- minimap border to reposition (angle persisted in EHLFGDB.minimapAngle).

local RADIUS = 80

local btn = CreateFrame("Button", "EHLFGMinimapButton", Minimap)
btn:SetWidth(32)
btn:SetHeight(32)
btn:SetFrameStrata("MEDIUM")
btn:SetFrameLevel(8)
btn:RegisterForClicks("LeftButtonUp")
btn:RegisterForDrag("LeftButton")
btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local overlay = btn:CreateTexture(nil, "OVERLAY")
overlay:SetWidth(54)
overlay:SetHeight(54)
overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
overlay:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

local icon = btn:CreateTexture(nil, "BACKGROUND")
icon:SetWidth(20)
icon:SetHeight(20)
icon:SetTexture("Interface\\Icons\\achievement_character_bloodelf_female")
icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
icon:SetPoint("CENTER", btn, "CENTER", 0, 1)

local function reposition()
    local angle = math.rad((EHLFGDB and EHLFGDB.minimapAngle) or 215)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER",
        RADIUS * math.cos(angle), RADIUS * math.sin(angle))
end

local function angleFromCursor()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    return math.deg(math.atan2(cy - my, cx - mx))
end

btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
        EHLFGDB.minimapAngle = angleFromCursor()
        reposition()
    end)
end)
btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
end)

btn:SetScript("OnClick", function()
    EHLFG.ToggleBrowser()
end)

btn:SetScript("OnEnter", function(self)
    local L = EHLFG.L
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("EHLFG", 1, 0.82, 0)
    GameTooltip:AddLine(L["MINIMAP_CLICK"], 1, 1, 1)
    GameTooltip:AddLine(L["MINIMAP_DRAG"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

-- position once saved vars are ready
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_ENTERING_WORLD")
boot:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    reposition()
end)
reposition()
