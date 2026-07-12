-- EHLFG Transport: hidden custom chat channel for broadcast (proven pattern on
-- this server — see EbonBuilds) + SendAddonMessage WHISPER for direct traffic.
-- Rate-limited send queue, whisper chunking, dedupe, offline detection.
-- Delimiter is '~' (NEVER '|': SendChatMessage rejects UI escape codes);
-- user-provided fields must be sanitized of '~' before sending.

local T = {}
EHLFG.Transport = T

local PREFIX = "EHLFG"          -- SendAddonMessage prefix
local ENVELOPE = "EHLFG1"       -- channel message marker + protocol version
local SEND_DELAY = 0.15         -- seconds between outgoing messages (EbonBuilds-proven)
local CHUNK_SIZE = 180          -- whisper chunk slice size
local CHUNK_TTL = 15            -- seconds to keep incomplete reassembly buffers
local DEDUPE_TTL = 30           -- seconds to remember seen message keys
local OFFLINE_COOLDOWN = 60     -- seconds to blacklist offline whisper targets
local JOIN_RETRY_DELAY = 3      -- seconds between channel join attempts
local JOIN_MAX_TRIES = 25
local PEER_TTL = 600            -- "peers seen" window for /ehlfg status

local channelIndex = nil
local joinTries = 0
local nextJoinTime = 0
local joining = false

local sendQueue = {}            -- { kind="channel"|"whisper"|"guild", payload, target }
local nextSendTime = 0
local failedTargets = {}        -- [name] = blockedUntil
local seq = 0
local seen = {}                 -- dedupe: [key] = expireTime
local inflight = {}             -- chunk reassembly: [sender..mid] = {total, got, parts, expire}
local handlers = {}             -- [msgType] = { fn, fn, ... }
local peers = {}                -- [sender] = lastSeenTime
local sentCount, recvCount = 0, 0

local function now()
    return GetTime()
end

local function channelName()
    return (EHLFGDB and EHLFGDB.channel) or "ehlfg"
end

------------------------------------------------------------------------
-- Channel management
------------------------------------------------------------------------

local function findChannel()
    local all = { GetChannelList() }
    for i = 1, #all, 2 do
        local idx, name = tonumber(all[i]), all[i + 1]
        if idx and idx > 0 and type(name) == "string" and name:lower() == channelName():lower() then
            return idx
        end
    end
    return nil
end

local function hideChannelFromChat()
    for i = 1, NUM_CHAT_WINDOWS do
        local frame = _G["ChatFrame" .. i]
        if frame then
            ChatFrame_RemoveChannel(frame, channelName())
        end
    end
end

local function tryJoin()
    channelIndex = findChannel()
    if not channelIndex then
        JoinChannelByName(channelName())
        channelIndex = findChannel()
    end
    if channelIndex and channelIndex > 0 then
        hideChannelFromChat()
        joining = false
        EHLFG.Print(EHLFG.L["CHANNEL_JOINED"]:format(channelName(), channelIndex))
        return true
    end
    return false
end

function T.EnsureChannel()
    if channelIndex and channelIndex > 0 and findChannel() then
        return true
    end
    channelIndex = nil
    joining = true
    joinTries = 0
    nextJoinTime = 0 -- retry loop runs from OnUpdate
    return false
end

function T.ChannelIndex()
    return channelIndex
end

------------------------------------------------------------------------
-- Sending
------------------------------------------------------------------------

local function enqueue(entry)
    sendQueue[#sendQueue + 1] = entry
end

-- Broadcast on the hidden channel: EHLFG1~TYPE~seq~body   (single message;
-- must stay under 255 bytes — listings are designed to fit)
function T.Broadcast(msgType, body)
    if not (channelIndex and channelIndex > 0) then
        T.EnsureChannel()
        if not (channelIndex and channelIndex > 0) then
            return false
        end
    end
    seq = seq + 1
    local payload = ENVELOPE .. "~" .. msgType .. "~" .. seq .. "~" .. EHLFG.VERSION .. "~" .. (body or "")
    if #payload > 250 then
        EHLFG.Debug("broadcast too long (" .. #payload .. "b), dropped: " .. msgType)
        return false
    end
    enqueue({ kind = "channel", payload = payload })
    return true
end

-- Direct whisper via addon message; chunks transparently when needed.
-- Wire: TYPE~seq~body        (small)
--       #mid~i/n~slice       (chunked, reassembled to TYPE~seq~body)
function T.Whisper(target, msgType, body)
    if not target or target == "" then
        return false
    end
    seq = seq + 1
    local payload = msgType .. "~" .. seq .. "~" .. EHLFG.VERSION .. "~" .. (body or "")
    if #payload <= 240 then
        enqueue({ kind = "whisper", payload = payload, target = target })
    else
        seq = seq + 1
        local mid = string.format("%04x", seq % 0xFFFF)
        local total = math.ceil(#payload / CHUNK_SIZE)
        for i = 1, total do
            local slice = payload:sub((i - 1) * CHUNK_SIZE + 1, i * CHUNK_SIZE)
            enqueue({
                kind = "whisper",
                payload = "#" .. mid .. "~" .. i .. "/" .. total .. "~" .. slice,
                target = target,
            })
        end
    end
    return true
end

function T.Guild(msgType, body)
    if not IsInGuild() then
        return false
    end
    seq = seq + 1
    enqueue({ kind = "guild", payload = msgType .. "~" .. seq .. "~" .. EHLFG.VERSION .. "~" .. (body or "") })
    return true
end

function T.QueueSize()
    return #sendQueue
end

------------------------------------------------------------------------
-- Receiving / dispatch
------------------------------------------------------------------------

function T.RegisterHandler(msgType, fn)
    handlers[msgType] = handlers[msgType] or {}
    table.insert(handlers[msgType], fn)
end

local function dispatch(msgType, msgSeq, body, sender, via, ver)
    local me = UnitName("player")
    if sender == me then
        return
    end
    local key = sender .. "#" .. msgType .. "#" .. tostring(msgSeq)
    if seen[key] then
        return
    end
    seen[key] = now() + DEDUPE_TTL
    peers[sender] = now()
    recvCount = recvCount + 1
    EHLFG.Debug("recv " .. msgType .. " from " .. sender .. " via " .. via)
    local list = handlers[msgType]
    if list then
        for _, fn in ipairs(list) do
            local ok, err = pcall(fn, body, sender, via, ver)
            if not ok then
                EHLFG.Debug("handler error (" .. msgType .. "): " .. tostring(err))
            end
        end
    end
end

local function parseAndDispatch(text, sender, via)
    -- wire: TYPE~seq~version~body (version added in protocol 2)
    local msgType, msgSeq, ver, body = text:match("^([A-Z][A-Z0-9]*)~(%d+)~([%d%.]*)~(.*)$")
    if msgType then
        if EHLFG.CheckRemoteVersion then
            EHLFG.CheckRemoteVersion(ver)
        end
        dispatch(msgType, msgSeq, body, sender, via, ver)
    end
end

local function onChannelMessage(msg, sender, chanName)
    if type(chanName) ~= "string" or chanName:lower() ~= channelName():lower() then
        return
    end
    if msg:sub(1, #ENVELOPE + 1) ~= ENVELOPE .. "~" then
        return
    end
    parseAndDispatch(msg:sub(#ENVELOPE + 2), sender, "channel")
end

local function onAddonMessage(prefix, msg, dist, sender)
    if prefix ~= PREFIX then
        return
    end
    if msg:sub(1, 1) == "#" then
        -- chunk: #mid~i/n~slice
        local mid, i, n, slice = msg:match("^#(%x+)~(%d+)/(%d+)~(.*)$")
        if not mid then
            return
        end
        i, n = tonumber(i), tonumber(n)
        local key = sender .. "#" .. mid
        local buf = inflight[key]
        if not buf then
            buf = { total = n, got = 0, parts = {}, expire = now() + CHUNK_TTL }
            inflight[key] = buf
        end
        if not buf.parts[i] then
            buf.parts[i] = slice
            buf.got = buf.got + 1
        end
        if buf.got >= buf.total then
            inflight[key] = nil
            local full = table.concat(buf.parts)
            parseAndDispatch(full, sender, dist:lower())
        end
    else
        parseAndDispatch(msg, sender, dist:lower())
    end
end

local function onSystemMessage(msg)
    -- "No player named 'X' is currently playing." -> flush that target
    local who = msg:match("No player named '?([^']+)'?")
    if who then
        failedTargets[who] = now() + OFFLINE_COOLDOWN
        for i = #sendQueue, 1, -1 do
            if sendQueue[i].target == who then
                table.remove(sendQueue, i)
            end
        end
        EHLFG.Debug("target offline, queue flushed: " .. who)
    end
end

function T.Stats()
    return sentCount, recvCount
end

function T.PeerCount()
    local n, cutoff = 0, now() - PEER_TTL
    for _, t in pairs(peers) do
        if t > cutoff then
            n = n + 1
        end
    end
    return n
end

------------------------------------------------------------------------
-- Chat-frame hygiene: users should never see raw protocol traffic, and
-- join/leave notices for the hidden channel are suppressed.
------------------------------------------------------------------------

ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", function(_, _, msg, _, _, _, _, _, _, _, chanName)
    if type(chanName) == "string" and chanName:lower() == channelName():lower() then
        return true -- hide protocol traffic even if the user added the channel to a tab
    end
    if type(msg) == "string" and msg:sub(1, #ENVELOPE + 1) == ENVELOPE .. "~" then
        return true
    end
    return false
end)

ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", function(_, _, _, _, _, chanString, _, _, _, _, chanName)
    local n = type(chanName) == "string" and chanName or (type(chanString) == "string" and chanString) or ""
    if n:lower():find(channelName():lower(), 1, true) then
        return true
    end
    return false
end)

------------------------------------------------------------------------
-- Event pump + rate-limited sender + housekeeping
------------------------------------------------------------------------

local frame = CreateFrame("Frame", "EHLFGTransportFrame")
T.frame = frame
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "CHAT_MSG_CHANNEL" then
        local msg, sender = ...
        local chanName = select(9, ...)
        onChannelMessage(msg, sender, chanName)
    elseif event == "CHAT_MSG_ADDON" then
        onAddonMessage(...)
    elseif event == "CHAT_MSG_SYSTEM" then
        onSystemMessage(...)
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- custom channels are not joinable during the first seconds in world
        joining = true
        joinTries = 0
        nextJoinTime = now() + JOIN_RETRY_DELAY
    end
end)

local sweepAccum = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    local t = now()

    -- channel join retry loop
    if joining and t >= nextJoinTime then
        joinTries = joinTries + 1
        if tryJoin() then
            -- joined
        elseif joinTries >= JOIN_MAX_TRIES then
            joining = false
            EHLFG.Print(EHLFG.L["CHANNEL_FAILED"]:format(channelName(), channelName()))
        else
            nextJoinTime = t + JOIN_RETRY_DELAY
            if joinTries == 1 then
                EHLFG.Debug(EHLFG.L["CHANNEL_RETRYING"]:format(channelName()))
            end
        end
    end

    -- rate-limited send queue
    if #sendQueue > 0 and t >= nextSendTime then
        local entry = table.remove(sendQueue, 1)
        if entry.kind == "channel" then
            if channelIndex and channelIndex > 0 then
                local ok, err = pcall(SendChatMessage, entry.payload, "CHANNEL", nil, channelIndex)
                if ok then
                    sentCount = sentCount + 1
                    EHLFG.Debug("sent via channel idx " .. channelIndex .. ": " .. entry.payload:sub(1, 40))
                else
                    EHLFG.Debug("channel send by index failed (" .. tostring(err) .. "), retrying by name")
                    local ok2 = pcall(SendChatMessage, entry.payload, "CHANNEL", nil, channelName())
                    if ok2 then
                        sentCount = sentCount + 1
                    else
                        EHLFG.Debug("channel send by name ALSO failed")
                    end
                end
            else
                EHLFG.Debug("channel send dropped: not joined")
            end
        elseif entry.kind == "whisper" then
            local blocked = failedTargets[entry.target]
            if not (blocked and t < blocked) then
                failedTargets[entry.target] = nil
                SendAddonMessage(PREFIX, entry.payload, "WHISPER", entry.target)
                sentCount = sentCount + 1
                EHLFG.Debug("sent whisper to " .. entry.target .. ": " .. entry.payload:sub(1, 40))
            end
        elseif entry.kind == "guild" then
            SendAddonMessage(PREFIX, entry.payload, "GUILD")
            sentCount = sentCount + 1
        end
        nextSendTime = t + SEND_DELAY
    end

    -- periodic housekeeping (every ~5 s)
    sweepAccum = sweepAccum + elapsed
    if sweepAccum > 5 then
        sweepAccum = 0
        for k, expire in pairs(seen) do
            if t > expire then
                seen[k] = nil
            end
        end
        for k, buf in pairs(inflight) do
            if t > buf.expire then
                inflight[k] = nil
            end
        end
    end
end)
