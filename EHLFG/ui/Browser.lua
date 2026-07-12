-- EHLFG Browser: main window with two bottom tabs (Search / Create a group).
-- Search tab: filters + live listing list + category sub-box with top tabs
-- (Raid / Ash Board / Other) that also filter the list by content category.

local Ls = EHLFG.Listings

local MAX_ROWS = 8
local browser

local filters = { needT = true, needH = true, needD = true, minTier = 0, category = "RAID" }

local RAID_KEYS = { ICC = 1, RS = 1, TOC = 1, ULD = 1, NAXX = 1, VOA = 1, OS = 1, EOE = 1 }

local function categoryOf(l)
    if RAID_KEYS[l.content or ""] then
        return "RAID"
    end
    if (l.content or ""):sub(1, 3) == "OBJ" then
        return "BOARD"
    end
    return "OTHER"
end

------------------------------------------------------------------------
-- shared helpers
------------------------------------------------------------------------

local function listingLine(l)
    local tierTxt = (l.tier or 0) > 0 and (" |cffff6644HC" .. l.tier .. "|r") or ""
    local roles = {}
    if l.needT > 0 then roles[#roles + 1] = "|cff88aaff" .. l.needT .. "T|r" end
    if l.needH > 0 then roles[#roles + 1] = "|cff66ff88" .. l.needH .. "H|r" end
    if l.needD > 0 then roles[#roles + 1] = "|cffff8888" .. l.needD .. "D|r" end
    local req = (l.minHp or 0) > 0 and (math.floor(l.minHp / 1000) .. "k+HP") or ""
    local age = math.floor(GetTime() - (l.lastSeen or GetTime()))
    local via = l.via == "announce" and " |cff888888(ad)|r" or ""
    return string.format("%s %d %s%s  %s  %s  |cffaaaaaa%s %ds|r%s",
        l.content, l.size, l.mode or "?", tierTxt,
        table.concat(roles, " "), req, l.leader or "?", age, via)
end

local function passesFilters(l)
    if categoryOf(l) ~= filters.category then
        return false
    end
    if filters.minTier > 0 and (l.tier or 0) < filters.minTier then
        return false
    end
    local anyRole = (l.needT > 0 and filters.needT)
        or (l.needH > 0 and filters.needH)
        or (l.needD > 0 and filters.needD)
    local needsNobody = l.needT == 0 and l.needH == 0 and l.needD == 0
    return anyRole or needsNobody
end

local function sortedListings()
    local out = {}
    for _, l in pairs(Ls.remote) do
        if passesFilters(l) then
            out[#out + 1] = l
        end
    end
    table.sort(out, function(a, b)
        return (a.lastSeen or 0) > (b.lastSeen or 0)
    end)
    return out
end

local function cycleButton(parent, width, options, initialIndex, onChange)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetWidth(width)
    b:SetHeight(20)
    b.index = initialIndex or 1
    local function label()
        b:SetText(options[b.index].label)
    end
    b:SetScript("OnClick", function()
        b.index = b.index % #options + 1
        label()
        if onChange then
            onChange(options[b.index], b.index)
        end
    end)
    b.SetOptions = function(_, newOptions, idx)
        options = newOptions
        b.index = idx or 1
        label()
    end
    b.Current = function()
        return options[b.index]
    end
    label()
    return b
end

------------------------------------------------------------------------
-- Search tab panel
------------------------------------------------------------------------

local function buildSearchPanel(f)
    local L = EHLFG.L
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 12)

    -- filter row
    local fLabel = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fLabel:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -4)
    fLabel:SetText(L["FILTERS"])

    local function roleCheck(label, key, anchor, x)
        local cb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
        cb:SetWidth(20)
        cb:SetHeight(20)
        cb:SetPoint("LEFT", anchor, "RIGHT", x, 0)
        cb:SetChecked(filters[key])
        local txt = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", cb, "RIGHT", 0, 0)
        txt:SetText(label)
        cb:SetScript("OnClick", function(self)
            filters[key] = self:GetChecked() and true or false
            EHLFG.RefreshBrowser()
        end)
        return cb, txt
    end
    local _, txtT = roleCheck(L["FILTER_T"], "needT", fLabel, 8)
    local _, txtH = roleCheck(L["FILTER_H"], "needH", txtT, 8)
    local _, txtD = roleCheck(L["FILTER_D"], "needD", txtH, 8)

    local tierOptions = { { label = L["FILTER_TIER_ANY"], value = 0 } }
    for i = 1, 6 do
        tierOptions[#tierOptions + 1] = { label = "HC" .. i .. "+", value = i }
    end
    local tierBtn = cycleButton(p, 80, tierOptions, 1, function(opt)
        filters.minTier = opt.value
        EHLFG.RefreshBrowser()
    end)
    tierBtn:SetPoint("LEFT", txtD, "RIGHT", 14, 0)

    local refreshBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    refreshBtn:SetWidth(70)
    refreshBtn:SetHeight(20)
    refreshBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -2)
    refreshBtn:SetText(L["BTN_REFRESH"])
    refreshBtn:SetScript("OnClick", function()
        Ls.RequestAll()
        EHLFG.RefreshBrowser()
    end)

    -- listing rows
    p.rows = {}
    for i = 1, MAX_ROWS do
        local row = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -30 - (i - 1) * 16)
        row:SetJustifyH("LEFT")
        row:SetWidth(580)
        p.rows[i] = row
    end
    p.emptyText = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.emptyText:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -30)
    p.emptyText:SetText(L["NO_LISTINGS"])
    p.moreText = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.moreText:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -30 - MAX_ROWS * 16)

    -- category sub-box with top tabs (Raid / Ash Board / Other)
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 2, 4)
    box:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -2, 4)
    box:SetHeight(120)
    box:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    box:SetBackdropColor(0, 0, 0, 0.4)

    local subtabs = {}
    local bodies = {}
    local SUB = {
        { key = "RAID", label = L["SUBTAB_RAID"], body = L["SUBTAB_RAID_BODY"] },
        { key = "BOARD", label = L["SUBTAB_BOARD"], body = L["SUBTAB_BOARD_BODY"] },
        { key = "OTHER", label = L["SUBTAB_OTHER"], body = L["SUBTAB_OTHER_BODY"] },
    }
    local function selectCategory(key)
        filters.category = key
        for _, st in ipairs(subtabs) do
            if st.key == key then
                st.btn:LockHighlight()
                st.btn:GetFontString():SetTextColor(1, 0.82, 0)
            else
                st.btn:UnlockHighlight()
                st.btn:GetFontString():SetTextColor(1, 1, 1)
            end
        end
        for k, body in pairs(bodies) do
            body[k == key and "Show" or "Hide"](body)
        end
        EHLFG.RefreshBrowser()
    end

    local prev
    for i, def in ipairs(SUB) do
        local btn = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
        btn:SetWidth(90)
        btn:SetHeight(20)
        if prev then
            btn:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        else
            btn:SetPoint("TOPLEFT", box, "TOPLEFT", 10, 10) -- tabs sit on the box's top edge
        end
        btn:SetText(def.label)
        btn:SetScript("OnClick", function()
            selectCategory(def.key)
        end)
        subtabs[i] = { key = def.key, btn = btn }
        prev = btn

        local body = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -22)
        body:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -12, 8)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        body:SetText(def.body)
        body:Hide()
        bodies[def.key] = body
    end
    selectCategory(filters.category)

    return p
end

------------------------------------------------------------------------
-- Create tab panel
------------------------------------------------------------------------

local function buildCreatePanel(f)
    local L = EHLFG.L
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 12)

    local header = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -6)
    header:SetText(L["CREATE_HEADER"])

    -- row 1: content / size / mode / tier
    local rowLbl1 = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rowLbl1:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -34)
    rowLbl1:SetText(L["LBL_CONTENT"])

    local contentOptions = {}
    for i, c in ipairs(EHLFG.CONTENT) do
        contentOptions[i] = { label = c.key, value = c }
    end
    local sizeBtn -- fwd declaration
    local contentBtn = cycleButton(p, 74, contentOptions, 1, function(opt)
        local sizes = {}
        for i, s in ipairs(opt.value.sizes) do
            sizes[i] = { label = tostring(s), value = s }
        end
        sizeBtn:SetOptions(sizes, 1)
    end)
    contentBtn:SetPoint("LEFT", rowLbl1, "RIGHT", 8, 0)
    local sizes0 = {}
    for i, s in ipairs(EHLFG.CONTENT[1].sizes) do
        sizes0[i] = { label = tostring(s), value = s }
    end
    sizeBtn = cycleButton(p, 44, sizes0, 1)
    sizeBtn:SetPoint("LEFT", contentBtn, "RIGHT", 4, 0)
    local modeBtn = cycleButton(p, 48, { { label = "NM", value = "NM" }, { label = "HM", value = "HM" } }, 1)
    modeBtn:SetPoint("LEFT", sizeBtn, "RIGHT", 4, 0)
    local cTierOptions = { { label = L["TIER_NONE"], value = 0 } }
    for i = 1, 6 do
        cTierOptions[#cTierOptions + 1] = { label = "HC" .. i, value = i }
    end
    local cTierBtn = cycleButton(p, 64, cTierOptions, 1)
    cTierBtn:SetPoint("LEFT", modeBtn, "RIGHT", 4, 0)

    -- row 2: role steppers
    local rowLbl2 = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rowLbl2:SetPoint("TOPLEFT", rowLbl1, "BOTTOMLEFT", 0, -18)
    rowLbl2:SetText(L["LBL_NEED"])

    local function stepper(labelText, anchor, x)
        local lbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", anchor, "RIGHT", x, 0)
        lbl:SetText(labelText)
        local minus = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        minus:SetWidth(20); minus:SetHeight(20)
        minus:SetPoint("LEFT", lbl, "RIGHT", 4, 0)
        minus:SetText("-")
        local num = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        num:SetPoint("LEFT", minus, "RIGHT", 6, 0)
        num:SetText("0")
        local plus = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        plus:SetWidth(20); plus:SetHeight(20)
        plus:SetPoint("LEFT", num, "RIGHT", 6, 0)
        plus:SetText("+")
        local value = 0
        minus:SetScript("OnClick", function()
            value = math.max(0, value - 1); num:SetText(value)
        end)
        plus:SetScript("OnClick", function()
            value = math.min(39, value + 1); num:SetText(value)
        end)
        return {
            Get = function() return value end,
            Set = function(_, v) value = v or 0; num:SetText(value) end,
            last = plus,
        }
    end
    local stT = stepper(L["ROLE_T"], rowLbl2, 8)
    local stH = stepper(L["ROLE_H"], stT.last, 16)
    local stD = stepper(L["ROLE_D"], stH.last, 16)

    -- row 3: min HP + require tier
    local rowLbl3 = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rowLbl3:SetPoint("TOPLEFT", rowLbl2, "BOTTOMLEFT", 0, -18)
    rowLbl3:SetText(L["LBL_REQS"])

    local hpOptions = { { label = L["HP_NONE"], value = 0 } }
    for _, k in ipairs({ 50, 100, 150, 200, 300, 500 }) do
        hpOptions[#hpOptions + 1] = { label = k .. "k+", value = k * 1000 }
    end
    local hpBtn = cycleButton(p, 66, hpOptions, 1)
    hpBtn:SetPoint("LEFT", rowLbl3, "RIGHT", 8, 0)
    local hpLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hpLbl:SetPoint("LEFT", hpBtn, "RIGHT", 4, 0)
    hpLbl:SetText(L["HP_LABEL"])

    local reqTierCb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    reqTierCb:SetWidth(20); reqTierCb:SetHeight(20)
    reqTierCb:SetPoint("LEFT", hpLbl, "RIGHT", 16, 0)
    local reqTierTxt = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reqTierTxt:SetPoint("LEFT", reqTierCb, "RIGHT", 0, 0)
    reqTierTxt:SetText(L["REQ_TIER"])

    -- row 4: note
    local noteLbl = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteLbl:SetPoint("TOPLEFT", rowLbl3, "BOTTOMLEFT", 0, -20)
    noteLbl:SetText(L["NOTE_LABEL"])
    local note = CreateFrame("EditBox", "EHLFGNoteBox", p, "InputBoxTemplate")
    note:SetWidth(360)
    note:SetHeight(18)
    note:SetPoint("LEFT", noteLbl, "RIGHT", 10, 0)
    note:SetAutoFocus(false)
    note:SetMaxLetters(60)

    -- row 5: publish / close listing
    local publishBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    publishBtn:SetWidth(110)
    publishBtn:SetHeight(24)
    publishBtn:SetPoint("TOPLEFT", noteLbl, "BOTTOMLEFT", 0, -18)
    publishBtn:SetText(L["BTN_PUBLISH"])

    local closeBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    closeBtn:SetWidth(110)
    closeBtn:SetHeight(24)
    closeBtn:SetPoint("LEFT", publishBtn, "RIGHT", 8, 0)
    closeBtn:SetText(L["BTN_CLOSE_LISTING"])

    -- row 6: announce (channels + button with cooldown countdown)
    local annLbl = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    annLbl:SetPoint("TOPLEFT", publishBtn, "BOTTOMLEFT", 0, -16)
    annLbl:SetText(L["LBL_ANNOUNCE"])

    local worldCb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    worldCb:SetWidth(20); worldCb:SetHeight(20)
    worldCb:SetPoint("LEFT", annLbl, "RIGHT", 8, 0)
    worldCb:SetChecked(true)
    local worldTxt = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    worldTxt:SetPoint("LEFT", worldCb, "RIGHT", 0, 0)
    worldTxt:SetText(L["CH_WORLD"])
    local guildCb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    guildCb:SetWidth(20); guildCb:SetHeight(20)
    guildCb:SetPoint("LEFT", worldTxt, "RIGHT", 6, 0)
    local guildTxt = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    guildTxt:SetPoint("LEFT", guildCb, "RIGHT", 0, 0)
    guildTxt:SetText(L["CH_GUILD"])

    local announceBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    announceBtn:SetWidth(130)
    announceBtn:SetHeight(24)
    announceBtn:SetPoint("LEFT", guildTxt, "RIGHT", 14, 0)
    announceBtn:SetText(L["ANNOUNCE"])

    -- preview + status
    p.preview = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.preview:SetPoint("TOPLEFT", annLbl, "BOTTOMLEFT", 0, -16)
    p.preview:SetJustifyH("LEFT")
    p.preview:SetWidth(580)

    local function fieldsFromUI()
        return {
            content = contentBtn:Current().value.key,
            size = sizeBtn:Current().value,
            mode = modeBtn:Current().value,
            tier = cTierBtn:Current().value,
            needT = stT:Get(),
            needH = stH:Get(),
            needD = stD:Get(),
            minHp = hpBtn:Current().value,
            minLvl = 0,
            reqTier = reqTierCb:GetChecked() and true or false,
            note = note:GetText(),
        }
    end

    publishBtn:SetScript("OnClick", function()
        Ls.Publish(fieldsFromUI())
        EHLFG.Print(EHLFG.L["PUBLISHED"])
        EHLFG.RefreshBrowser()
    end)
    closeBtn:SetScript("OnClick", function()
        Ls.Close()
        EHLFG.Print(EHLFG.L["LISTING_CLOSED"])
        EHLFG.RefreshBrowser()
    end)
    announceBtn:SetScript("OnClick", function()
        Ls.Announce({
            world = worldCb:GetChecked() and true or false,
            guild = guildCb:GetChecked() and true or false,
        })
    end)

    -- live: announce cooldown countdown + preview line
    local acc = 0
    p:SetScript("OnUpdate", function(self, elapsed)
        acc = acc + elapsed
        if acc < 0.25 then
            return
        end
        acc = 0
        local remaining = EHLFG.AnnounceCooldownRemaining()
        local mine = Ls.Mine()
        if remaining > 0 then
            announceBtn:SetText(EHLFG.L["ANNOUNCE_CD"]:format(math.ceil(remaining)))
            announceBtn:Disable()
        else
            announceBtn:SetText(EHLFG.L["ANNOUNCE"])
            announceBtn[mine and "Enable" or "Disable"](announceBtn)
        end
        closeBtn[mine and "Enable" or "Disable"](closeBtn)
        publishBtn:SetText(mine and EHLFG.L["BTN_UPDATE"] or EHLFG.L["BTN_PUBLISH"])
        if mine then
            self.preview:SetText(EHLFG.L["MY_LISTING"]:format(Ls.ComposeAnnounce() or ""))
        else
            self.preview:SetText(EHLFG.L["NO_MY_LISTING"])
        end
    end)

    return p
end

------------------------------------------------------------------------
-- World Chat tab panel: group-search chatter from the world channel
-- (fed by core/WorldScan.lua), one line per player, click to whisper
------------------------------------------------------------------------

local WORLD_ROWS = 18

local function buildWorldPanel(f)
    local L = EHLFG.L
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 12)

    local hint = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -4)
    hint:SetText(L["WORLD_HINT"])

    p.rows = {}
    for i = 1, WORLD_ROWS do
        local btn = CreateFrame("Button", nil, p)
        btn:SetHeight(17)
        btn:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -26 - (i - 1) * 18)
        btn:SetPoint("RIGHT", p, "RIGHT", -6, 0)
        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetAllPoints(btn)
        fs:SetJustifyH("LEFT")
        btn.text = fs
        btn:SetScript("OnClick", function(self)
            if self.sender then
                ChatFrame_SendTell(self.sender)
            end
        end)
        btn:SetScript("OnEnter", function(self)
            if self.sender then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText(L["WORLD_CLICK"]:format(self.sender), 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        p.rows[i] = btn
    end

    p.emptyText = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.emptyText:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -26)
    p.emptyText:SetText(L["WORLD_EMPTY"])

    -- keep the age column ticking while visible
    local acc = 0
    p:SetScript("OnUpdate", function(self, elapsed)
        acc = acc + elapsed
        if acc >= 2 then
            acc = 0
            EHLFG.RefreshWorld()
        end
    end)

    return p
end

------------------------------------------------------------------------
-- main window with bottom tabs
------------------------------------------------------------------------

local function buildBrowser()
    local L = EHLFG.L
    local f = CreateFrame("Frame", "EHLFGBrowserFrame", UIParent)
    f:SetWidth(620)
    f:SetHeight(440)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetPoint("CENTER")
    tinsert(UISpecialFrames, "EHLFGBrowserFrame") -- ESC closes

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", f, "TOP", 0, -14)
    title:SetText(L["BROWSER_TITLE"])

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    -- community banner: hidden strip attached above the window; only shows
    -- when a message from the community author is active (core/Community.lua)
    local banner = CreateFrame("Frame", nil, f)
    banner:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 10, -6)
    banner:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -10, -6)
    banner:SetHeight(40)
    banner:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    banner:SetBackdropColor(0.25, 0.15, 0, 0.95)
    banner:SetBackdropBorderColor(1, 0.82, 0)
    banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    banner.text:SetPoint("TOPLEFT", banner, "TOPLEFT", 8, -6)
    banner.text:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -24, 6)
    banner.text:SetJustifyH("LEFT")
    banner.text:SetJustifyV("TOP")
    local bannerClose = CreateFrame("Button", nil, banner, "UIPanelCloseButton")
    bannerClose:SetWidth(24)
    bannerClose:SetHeight(24)
    bannerClose:SetPoint("TOPRIGHT", banner, "TOPRIGHT", -1, -1)
    bannerClose:SetScript("OnClick", function()
        EHLFG.Community.Dismiss()
    end)
    banner:Hide()
    f.communityBanner = banner

    f.searchPanel = buildSearchPanel(f)
    f.createPanel = buildCreatePanel(f)
    f.worldPanel = buildWorldPanel(f)

    -- bottom tabs (classic character-frame style)
    local function selectTab(i)
        PanelTemplates_SetTab(f, i)
        f.searchPanel[i == 1 and "Show" or "Hide"](f.searchPanel)
        f.createPanel[i == 2 and "Show" or "Hide"](f.createPanel)
        f.worldPanel[i == 3 and "Show" or "Hide"](f.worldPanel)
        if i == 1 then
            Ls.RequestAll()
            EHLFG.RefreshBrowser()
        elseif i == 3 then
            EHLFG.RefreshWorld()
        end
    end

    local tab1 = CreateFrame("Button", "EHLFGBrowserFrameTab1", f, "CharacterFrameTabButtonTemplate")
    tab1:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 16, 4)
    tab1:SetText(L["TAB_SEARCH"])
    tab1:SetID(1)
    tab1:SetScript("OnClick", function()
        if Ls.Mine() then
            return -- search is locked while hosting a listing (tooltip explains)
        end
        PlaySound("igCharacterInfoTab")
        selectTab(1)
    end)
    tab1:SetScript("OnEnter", function(self)
        if Ls.Mine() then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["SEARCH_LOCKED"], 1, 0.35, 0.35, 1, true)
            GameTooltip:Show()
        end
    end)
    tab1:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    f.tab1 = tab1

    local tab2 = CreateFrame("Button", "EHLFGBrowserFrameTab2", f, "CharacterFrameTabButtonTemplate")
    tab2:SetPoint("LEFT", tab1, "RIGHT", -14, 0)
    tab2:SetText(L["TAB_CREATE"])
    tab2:SetID(2)
    tab2:SetScript("OnClick", function()
        PlaySound("igCharacterInfoTab")
        selectTab(2)
    end)

    local tab3 = CreateFrame("Button", "EHLFGBrowserFrameTab3", f, "CharacterFrameTabButtonTemplate")
    tab3:SetPoint("LEFT", tab2, "RIGHT", -14, 0)
    tab3:SetText(L["TAB_WORLD"])
    tab3:SetID(3)
    tab3:SetScript("OnClick", function()
        PlaySound("igCharacterInfoTab")
        selectTab(3)
    end)

    PanelTemplates_SetNumTabs(f, 3)
    PanelTemplates_TabResize(tab1, 0)
    PanelTemplates_TabResize(tab2, 0)
    PanelTemplates_TabResize(tab3, 0)
    f.SelectTab = selectTab
    EHLFG.OnMyListingChanged(f)
    if Ls.Mine() then
        selectTab(2)
    else
        selectTab(1)
    end

    return f
end

-- Called whenever the player's own listing is published or closed: locks the
-- Search tab while hosting (greyed text; tooltip explains how to unlock).
function EHLFG.OnMyListingChanged(frameArg)
    local f = frameArg or browser
    if not f then
        return
    end
    local locked = Ls.Mine() and true or false
    local fs = f.tab1 and f.tab1:GetFontString()
    if fs then
        if locked then
            fs:SetTextColor(0.5, 0.5, 0.5)
        else
            fs:SetTextColor(1, 0.82, 0)
        end
    end
    if locked and f.searchPanel and f.searchPanel:IsShown() and f.SelectTab then
        f.SelectTab(2)
    end
end

------------------------------------------------------------------------
-- public API
------------------------------------------------------------------------

function EHLFG.RefreshBrowser()
    if not (browser and browser:IsShown() and browser.searchPanel:IsShown()) then
        return
    end
    local p = browser.searchPanel
    local list = sortedListings()
    for i = 1, MAX_ROWS do
        local l = list[i]
        p.rows[i]:SetText(l and listingLine(l) or "")
    end
    p.emptyText[#list == 0 and "Show" or "Hide"](p.emptyText)
    if #list > MAX_ROWS then
        p.moreText:SetText(EHLFG.L["MORE_LISTINGS"]:format(#list - MAX_ROWS))
        p.moreText:Show()
    else
        p.moreText:Hide()
    end
end

function EHLFG.OnListingsChanged()
    EHLFG.RefreshBrowser()
end

function EHLFG.RefreshWorld()
    if not (browser and browser:IsShown() and browser.worldPanel and browser.worldPanel:IsShown()) then
        return
    end
    local p = browser.worldPanel
    local list = EHLFG.WorldScan.Sorted()
    for i = 1, WORLD_ROWS do
        local btn = p.rows[i]
        local e = list[i]
        if e then
            local age = math.floor(GetTime() - e.time)
            local ageTxt = age >= 60 and (math.floor(age / 60) .. "m") or (age .. "s")
            btn.sender = e.sender
            btn.text:SetText(string.format("|cffaaaaaa%s|r |cff88ccff%s|r: %s",
                ageTxt, e.sender, e.msg:sub(1, 120)))
            btn:Show()
        else
            btn.sender = nil
            btn:Hide()
        end
    end
    p.emptyText[#list == 0 and "Show" or "Hide"](p.emptyText)
end

function EHLFG.OnWorldChatChanged()
    EHLFG.RefreshWorld()
end

function EHLFG.RefreshCommunityBanner()
    if not browser then
        return
    end
    local b = browser.communityBanner
    local m = EHLFG.Community.Current()
    if m and not EHLFG.Community.IsDismissed() then
        b.text:SetText(EHLFG.L["COMMUNITY_LABEL"]:format(m.from) .. " " .. m.text)
        b:Show()
    else
        b:Hide()
    end
end

function EHLFG.ToggleBrowser()
    if not browser then
        browser = buildBrowser()
        Ls.RequestAll()
        EHLFG.RefreshBrowser()
        EHLFG.RefreshCommunityBanner()
        return
    end
    if browser:IsShown() then
        browser:Hide()
    else
        browser:Show()
        Ls.RequestAll()
        EHLFG.RefreshBrowser()
        EHLFG.RefreshCommunityBanner()
    end
end
