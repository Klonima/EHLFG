-- EHLFG Listings: the group-listing data layer and its protocol.
--   ADV  (channel)  full listing, re-broadcast every 60 s, receiver TTL 150 s
--   CXL  (channel)  listing closed
--   REQ  (channel)  "who is hosting?" -> leaders re-ADV after 0-3 s jitter
-- The public-channel Announce is user-initiated only (60 s cooldown in Core).

local T = EHLFG.Transport
local Ls = {}
EHLFG.Listings = Ls

local ADV_INTERVAL = 60
local LISTING_TTL = 150

-- static content catalog (board missions arrive in a later phase)
EHLFG.CONTENT = {
    { key = "ICC",  name = "Icecrown Citadel",       sizes = { 10, 25 } },
    { key = "RS",   name = "Ruby Sanctum",           sizes = { 10, 25 } },
    { key = "TOC",  name = "Trial of the Crusader",  sizes = { 10, 25 } },
    { key = "ULD",  name = "Ulduar",                 sizes = { 10, 25 } },
    { key = "NAXX", name = "Naxxramas",              sizes = { 10, 25 } },
    { key = "VOA",  name = "Vault of Archavon",      sizes = { 10, 25 } },
    { key = "OS",   name = "Obsidian Sanctum",       sizes = { 10, 25 } },
    { key = "EOE",  name = "Eye of Eternity",        sizes = { 10, 25 } },
    { key = "DNG",  name = "Dungeon (5-man)",        sizes = { 5 } },
    { key = "MISC", name = "Other / Custom",         sizes = { 5, 10, 25, 40 } },
}

function EHLFG.ContentName(key)
    for _, c in ipairs(EHLFG.CONTENT) do
        if c.key == key then
            return c.name
        end
    end
    return key
end

-- remote listings: [leader] = listing table (one active listing per leader)
Ls.remote = {}

local function sanitize(text)
    return (tostring(text or ""):gsub("[~|]", ""):sub(1, 60))
end

------------------------------------------------------------------------
-- Serialization (body fields joined by '~'; note is sanitized, last field)
------------------------------------------------------------------------

local function serialize(l)
    return table.concat({
        l.id, l.content, l.size, l.mode, l.tier,
        l.needT, l.needH, l.needD,
        l.minHp, l.minLvl, l.reqTier and 1 or 0,
        l.curT, l.curH, l.curD,
        sanitize(l.note),
    }, "~")
end

local function deserialize(body, leader)
    local f = {}
    for field in (body .. "~"):gmatch("([^~]*)~") do
        f[#f + 1] = field
    end
    if #f < 15 then
        return nil
    end
    return {
        id = tonumber(f[1]) or 0,
        leader = leader,
        content = f[2],
        size = tonumber(f[3]) or 0,
        mode = f[4],
        tier = tonumber(f[5]) or 0,
        needT = tonumber(f[6]) or 0,
        needH = tonumber(f[7]) or 0,
        needD = tonumber(f[8]) or 0,
        minHp = tonumber(f[9]) or 0,
        minLvl = tonumber(f[10]) or 0,
        reqTier = f[11] == "1",
        curT = tonumber(f[12]) or 0,
        curH = tonumber(f[13]) or 0,
        curD = tonumber(f[14]) or 0,
        note = f[15] or "",
        lastSeen = GetTime(),
        via = "channel",
    }
end

------------------------------------------------------------------------
-- My listing
------------------------------------------------------------------------

function Ls.Mine()
    return EHLFGDB.myListing
end

--- fields: content, size, mode, tier, needT/H/D, minHp, minLvl, reqTier, note
function Ls.Publish(fields)
    local mine = EHLFGDB.myListing or { id = math.floor(GetTime()) }
    for k, v in pairs(fields) do
        mine[k] = v
    end
    mine.note = sanitize(mine.note)
    mine.curT, mine.curH, mine.curD = Ls.CountGroupRoles()
    EHLFGDB.myListing = mine
    Ls.BroadcastMine()
    if EHLFG.OnMyListingChanged then
        EHLFG.OnMyListingChanged()
    end
    return mine
end

function Ls.Close()
    local mine = EHLFGDB.myListing
    if mine then
        T.Broadcast("CXL", tostring(mine.id))
        EHLFGDB.myListing = nil
    end
    if EHLFG.OnMyListingChanged then
        EHLFG.OnMyListingChanged()
    end
end

function Ls.BroadcastMine()
    local mine = EHLFGDB.myListing
    if mine and T.Broadcast("ADV", serialize(mine)) then
        Ls.lastAdv = GetTime()
    end
end

-- crude current-group role count: leader counts as 1 dps unless we know better
-- (refined in phase 3 with real role data); party size still gives useful info
function Ls.CountGroupRoles()
    local n = GetNumPartyMembers and GetNumPartyMembers() or 0
    if GetNumRaidMembers and GetNumRaidMembers() > 0 then
        n = GetNumRaidMembers() - 1
    end
    return 0, 0, n + 1
end

------------------------------------------------------------------------
-- Protocol handlers
------------------------------------------------------------------------

T.RegisterHandler("ADV", function(body, sender, via)
    local l = deserialize(body, sender)
    if l then
        l.via = via
        Ls.remote[sender] = l
        if EHLFG.OnListingsChanged then
            EHLFG.OnListingsChanged()
        end
    end
end)

T.RegisterHandler("CXL", function(body, sender)
    if Ls.remote[sender] then
        Ls.remote[sender] = nil
        if EHLFG.OnListingsChanged then
            EHLFG.OnListingsChanged()
        end
    end
end)

local reqReplyAt = nil
T.RegisterHandler("REQ", function(_, sender)
    if EHLFGDB.myListing then
        -- jitter so many leaders don't answer in the same instant
        reqReplyAt = GetTime() + math.random() * 3
    end
end)

function Ls.RequestAll()
    T.Broadcast("REQ", "")
end

------------------------------------------------------------------------
-- Announce (public channels) — user-initiated ONLY, cooldown lives in Core
------------------------------------------------------------------------

-- The announce line doubles as brand + machine-readable fallback. Format is
-- intentionally centralized here for readability iteration:
--   EHLFG: LFM ICC:25:NM:HC5 — need 1T 2H 5D, 100k+ HP. note
function Ls.ComposeAnnounce()
    local mine = EHLFGDB.myListing
    if not mine then
        return nil
    end
    local token = mine.content .. ":" .. mine.size .. ":" .. mine.mode
    if (mine.tier or 0) > 0 then
        token = token .. ":HC" .. mine.tier
    end
    local msg = "EHLFG: LFM " .. token
    local roles = {}
    if mine.needT > 0 then roles[#roles + 1] = mine.needT .. "T" end
    if mine.needH > 0 then roles[#roles + 1] = mine.needH .. "H" end
    if mine.needD > 0 then roles[#roles + 1] = mine.needD .. "D" end
    if #roles > 0 then
        msg = msg .. " - need " .. table.concat(roles, " ")
    end
    if (mine.minHp or 0) > 0 then
        msg = msg .. ", " .. math.floor(mine.minHp / 1000) .. "k+ HP"
    end
    if mine.note and mine.note ~= "" then
        msg = msg .. ". " .. mine.note
    end
    return msg:sub(1, 250)
end

local function findPublicChannel(name)
    local all = { GetChannelList() }
    for i = 1, #all, 2 do
        local idx, n = tonumber(all[i]), all[i + 1]
        if idx and type(n) == "string" and n:lower() == name then
            return idx
        end
    end
    return nil
end

--- targets = { world = bool, guild = bool, say = bool }
function Ls.Announce(targets)
    local L = EHLFG.L
    if not EHLFG.CanAnnounce() then
        EHLFG.Print(L["ANNOUNCE_THROTTLED"]:format(math.ceil(EHLFG.AnnounceCooldownRemaining())))
        return false
    end
    local msg = Ls.ComposeAnnounce()
    if not msg then
        return false
    end
    local sentAny = false
    if targets.world then
        local idx = findPublicChannel("world")
        if idx then
            pcall(SendChatMessage, msg, "CHANNEL", nil, idx)
            sentAny = true
        else
            EHLFG.Print(L["ANNOUNCE_NO_WORLD"])
        end
    end
    if targets.guild and IsInGuild() then
        pcall(SendChatMessage, msg, "GUILD")
        sentAny = true
    end
    if targets.say then
        pcall(SendChatMessage, msg, "SAY")
        sentAny = true
    end
    if sentAny then
        EHLFG.MarkAnnounced()
        EHLFG.Print(L["ANNOUNCE_SENT"])
    end
    return sentAny
end

------------------------------------------------------------------------
-- Announce parser: discovery fallback from public channels. Anyone posting
-- "EHLFG: LFM ..." shows up in the browser even outside the hidden channel.
------------------------------------------------------------------------

local function parseAnnounce(msg, sender)
    local token, rest = msg:match("^EHLFG: LFM (%S+)(.*)$")
    if not token then
        return
    end
    local content, size, mode, tier = token:match("^([A-Z]+):(%d+):([A-Z]+):?H?C?(%d*)$")
    if not content then
        return
    end
    local l = Ls.remote[sender]
    if l and l.via == "channel" then
        return -- full ADV data already known; don't downgrade it
    end
    local needT = tonumber(rest:match("(%d+)T")) or 0
    local needH = tonumber(rest:match("(%d+)H")) or 0
    local needD = tonumber(rest:match("(%d+)D")) or 0
    local minHp = (tonumber(rest:match("(%d+)k%+ HP")) or 0) * 1000
    Ls.remote[sender] = {
        id = 0,
        leader = sender,
        content = content,
        size = tonumber(size) or 0,
        mode = mode,
        tier = tonumber(tier) or 0,
        needT = needT, needH = needH, needD = needD,
        minHp = minHp, minLvl = 0, reqTier = false,
        curT = 0, curH = 0, curD = 0,
        note = rest:match("%. (.+)$") or "",
        lastSeen = GetTime(),
        via = "announce",
    }
    if EHLFG.OnListingsChanged then
        EHLFG.OnListingsChanged()
    end
end

------------------------------------------------------------------------
-- Housekeeping: TTL sweep, periodic re-broadcast, REQ jitter reply
------------------------------------------------------------------------

local frame = CreateFrame("Frame", "EHLFGListingsFrame")
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:RegisterEvent("CHAT_MSG_GUILD")
frame:SetScript("OnEvent", function(self, event, msg, sender)
    if type(msg) == "string" and UnitName("player") ~= sender then
        parseAnnounce(msg, sender)
    end
end)

local acc = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    acc = acc + elapsed
    if acc < 1 then
        return
    end
    acc = 0
    local t = GetTime()
    -- re-broadcast my listing
    if EHLFGDB and EHLFGDB.myListing and (not Ls.lastAdv or t - Ls.lastAdv >= ADV_INTERVAL) then
        Ls.BroadcastMine()
    end
    -- REQ jitter reply
    if reqReplyAt and t >= reqReplyAt then
        reqReplyAt = nil
        Ls.BroadcastMine()
    end
    -- expire remote listings
    local changed = false
    for leader, l in pairs(Ls.remote) do
        if t - l.lastSeen > LISTING_TTL then
            Ls.remote[leader] = nil
            changed = true
        end
    end
    if changed and EHLFG.OnListingsChanged then
        EHLFG.OnListingsChanged()
    end
end)
