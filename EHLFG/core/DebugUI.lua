-- EHLFG Debug UI: small movable panel with live transport status and buttons,
-- so transport testing needs no typed commands. Toggle with /ehlfg.

local T = EHLFG.Transport

local frame -- built lazily

local function buildFrame()
    local L = EHLFG.L
    local f = CreateFrame("Frame", "EHLFGDebugFrame", UIParent)
    f:SetWidth(240)
    f:SetHeight(150)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        EHLFGDB.uiPos = { point = point, relPoint = relPoint, x = x, y = y }
    end)
    local pos = EHLFGDB.uiPos
    if pos then
        f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", f, "TOP", 0, -12)
    title:SetText(L["UI_TITLE"]:format(EHLFG.VERSION))

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    -- live status lines
    local lineChannel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lineChannel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -32)
    lineChannel:SetJustifyH("LEFT")
    local lineTraffic = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lineTraffic:SetPoint("TOPLEFT", lineChannel, "BOTTOMLEFT", 0, -4)
    lineTraffic:SetJustifyH("LEFT")
    local linePeers = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    linePeers:SetPoint("TOPLEFT", lineTraffic, "BOTTOMLEFT", 0, -4)
    linePeers:SetJustifyH("LEFT")

    local function refresh()
        local idx = T.ChannelIndex()
        if idx and idx > 0 then
            lineChannel:SetText(L["UI_CHANNEL_OK"]:format(EHLFGDB.channel, idx))
        else
            lineChannel:SetText(L["UI_CHANNEL_MISSING"]:format(EHLFGDB.channel))
        end
        local sent, recv = T.Stats()
        lineTraffic:SetText(L["UI_TRAFFIC"]:format(sent, recv))
        linePeers:SetText(L["UI_PEERS_QUEUE"]:format(T.PeerCount(), T.QueueSize()))
    end

    local acc = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        acc = acc + elapsed
        if acc >= 0.5 then
            acc = 0
            refresh()
        end
    end)
    f:SetScript("OnShow", refresh)

    -- buttons: Ping | Join | Debug
    local function makeButton(label, anchor, offsetX)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetWidth(66)
        b:SetHeight(22)
        if anchor then
            b:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
        else
            b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
        end
        b:SetText(label)
        return b
    end

    local btnPing = makeButton(L["BTN_PING"])
    btnPing:SetScript("OnClick", function()
        if T.Broadcast("PING", string.format("%.3f", GetTime())) then
            EHLFG.Print(L["PING_SENT"]:format(EHLFGDB.channel))
        else
            EHLFG.Print(L["PING_NO_CHANNEL"])
        end
    end)

    local btnJoin = makeButton(L["BTN_JOIN"], btnPing)
    btnJoin:SetScript("OnClick", function()
        T.EnsureChannel()
        EHLFG.Print(L["JOIN_FORCED"]:format(EHLFGDB.channel))
    end)

    local btnDebug = makeButton(L["BTN_DEBUG_OFF"], btnJoin)
    local function refreshDebugLabel()
        btnDebug:SetText(EHLFGDB.debug and L["BTN_DEBUG_ON"] or L["BTN_DEBUG_OFF"])
    end
    btnDebug:SetScript("OnClick", function()
        EHLFGDB.debug = not EHLFGDB.debug
        EHLFG.Print(EHLFGDB.debug and L["DEBUG_ON"] or L["DEBUG_OFF"])
        refreshDebugLabel()
    end)
    f:SetScript("OnShow", function()
        refresh()
        refreshDebugLabel()
    end)
    refreshDebugLabel()

    return f
end

function EHLFG.ToggleDebugUI()
    if not frame then
        frame = buildFrame()
        return
    end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

-- transport testing is done: the panel no longer auto-opens (use /ehlfg test);
-- set EHLFGDB.autoShowDebugUI = true to bring the auto-open behavior back
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_ENTERING_WORLD")
boot:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if EHLFGDB and EHLFGDB.autoShowDebugUI == true then
        EHLFG.ToggleDebugUI()
    end
end)
