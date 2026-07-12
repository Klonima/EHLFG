-- EHLFG WorldScan: watches the public world channel(s) for group-search chatter
-- (LFM/LFG/etc, the LFG-Bulletin-Board pattern): one entry per player (latest
-- message wins), aged out after a few minutes. Feeds the "World Chat" tab.

local W = {}
EHLFG.WorldScan = W

W.entries = {} -- [sender] = { msg = text, time = GetTime() }

local ENTRY_TTL = 600 -- seconds an entry stays on the board
local WORLD_CHANNELS = { world = true, global = true }

-- case-insensitive group-search patterns (checked against lowercased text);
-- %f frontiers avoid matching inside words
local PATTERNS = {
    "%f[%a]lf[mg]%f[%A]",   -- lfm / lfg
    "%f[%a]lf%d+m%f[%A]",   -- lf1m, lf2m...
    "looking for",
    "need tank",
    "need heal",            -- also matches "need healer"
    "need dps",
    "%f[%a]wtb group",
}

local function isGroupSearch(msg)
    local lower = msg:lower()
    for _, p in ipairs(PATTERNS) do
        if lower:find(p) then
            return true
        end
    end
    return false
end

local frame = CreateFrame("Frame", "EHLFGWorldScanFrame")
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:SetScript("OnEvent", function(self, event, ...)
    local msg, sender = ...
    local chanName = select(9, ...)
    if type(msg) ~= "string" or type(chanName) ~= "string" then
        return
    end
    if not WORLD_CHANNELS[chanName:lower()] then
        return
    end
    if sender == UnitName("player") then
        return
    end
    if not isGroupSearch(msg) then
        return
    end
    W.entries[sender] = { msg = msg, time = GetTime() }
    if EHLFG.OnWorldChatChanged then
        EHLFG.OnWorldChatChanged()
    end
end)

local acc = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    acc = acc + elapsed
    if acc < 5 then
        return
    end
    acc = 0
    local t = GetTime()
    local changed = false
    for sender, e in pairs(W.entries) do
        if t - e.time > ENTRY_TTL then
            W.entries[sender] = nil
            changed = true
        end
    end
    if changed and EHLFG.OnWorldChatChanged then
        EHLFG.OnWorldChatChanged()
    end
end)

function W.Sorted()
    local out = {}
    for sender, e in pairs(W.entries) do
        out[#out + 1] = { sender = sender, msg = e.msg, time = e.time }
    end
    table.sort(out, function(a, b)
        return a.time > b.time
    end)
    return out
end
