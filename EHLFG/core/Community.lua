-- EHLFG Community message ("MOTD"): a small author-to-everyone broadcast.
-- Hidden by default; a banner appears above the browser window only when a
-- message signed by the community author arrives. Sender names are stamped
-- by the server, so the author check cannot be spoofed on a single realm.

local T = EHLFG.Transport
local C = {}
EHLFG.Community = C

-- envelope overhead eats into the 255-byte channel limit
local MAX_LEN = 220

local function sanitize(text)
    return (tostring(text or ""):gsub("[~|]", ""):sub(1, MAX_LEN))
end

function C.IsAuthor()
    return EHLFG.COMMUNITY_AUTHORS[UnitName("player")] and true or false
end

--- the currently stored (non-dismissed check is the UI's job) message, or nil
function C.Current()
    local m = EHLFGDB and EHLFGDB.communityMsg
    if m and m.text and m.text ~= "" then
        return m
    end
end

function C.Dismiss()
    local m = C.Current()
    if m then
        EHLFGDB.communityDismissed = m.text
    end
    if EHLFG.RefreshCommunityBanner then
        EHLFG.RefreshCommunityBanner()
    end
end

function C.IsDismissed()
    local m = C.Current()
    return m and EHLFGDB.communityDismissed == m.text
end

--- author only: broadcast (empty text clears the message network-wide)
function C.Publish(text)
    if not C.IsAuthor() then
        return false
    end
    text = sanitize(text)
    EHLFGDB.myMotd = text ~= "" and text or nil
    if text ~= "" then
        -- the author sees their own banner too (own broadcasts are not re-received)
        EHLFGDB.communityMsg = { text = text, from = UnitName("player"), at = date("%Y-%m-%d %H:%M") }
        EHLFGDB.communityDismissed = nil
    else
        EHLFGDB.communityMsg = nil
    end
    T.Broadcast("MOTD", text)
    if EHLFG.RefreshCommunityBanner then
        EHLFG.RefreshCommunityBanner()
    end
    return true
end

------------------------------------------------------------------------
-- receive
------------------------------------------------------------------------

T.RegisterHandler("MOTD", function(body, sender)
    if not EHLFG.COMMUNITY_AUTHORS[sender] then
        return -- only the community author is trusted (server-stamped name)
    end
    body = sanitize(body)
    if body == "" then
        EHLFGDB.communityMsg = nil
    elseif not (EHLFGDB.communityMsg and EHLFGDB.communityMsg.text == body) then
        EHLFGDB.communityMsg = { text = body, from = sender, at = date("%Y-%m-%d %H:%M") }
        EHLFGDB.communityDismissed = nil
        EHLFG.Print(EHLFG.L["COMMUNITY_NEW"]:format(sender))
    end
    if EHLFG.RefreshCommunityBanner then
        EHLFG.RefreshCommunityBanner()
    end
end)

------------------------------------------------------------------------
-- while the author is online, late joiners get the message on their REQ
-- (same jitter pattern as listing re-broadcasts)
------------------------------------------------------------------------

local replyAt = nil

T.RegisterHandler("REQ", function()
    if C.IsAuthor() and EHLFGDB.myMotd then
        replyAt = GetTime() + math.random() * 3
    end
end)

local frame = CreateFrame("Frame", "EHLFGCommunityFrame")
local acc = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    acc = acc + elapsed
    if acc < 1 then
        return
    end
    acc = 0
    if replyAt and GetTime() >= replyAt then
        replyAt = nil
        if EHLFGDB.myMotd then
            T.Broadcast("MOTD", EHLFGDB.myMotd)
        end
    end
end)
