-- EHLFG Community message ("MOTD"): a small authors-to-everyone broadcast.
-- Hidden by default; a banner appears above the browser window only when a
-- cryptographically signed message arrives. Authenticity comes from an
-- RSA-SHA256 signature (core/Crypto.lua) instead of the sender's character
-- name: signed messages can be published from ANY character, and a
-- repackaged/modified addon cannot forge messages that genuine installs
-- accept. Messages are signed outside the game with tools/motd-tool.ps1.
--
-- Wire body (MOTD2): issued~expiry~sigB64~text
--   issued  unix seconds at signing; replay ordering (newer supersedes older)
--   expiry  unix seconds; message auto-expires network-wide
--   sigB64  96-byte RSA-768 signature over "EHLFG-MOTD2|issued|expiry|text"
--   text    the message; empty text clears the banner
-- Replay window: an attacker can rebroadcast a genuine old blob, but clients
-- remember the newest 'issued' they accepted, and expiry bounds fresh installs.

local T = EHLFG.Transport
local C = {}
EHLFG.Community = C

local MAX_TEXT = 70 -- signature + envelope eat the rest of the 250-byte limit

local function parseBlob(blob)
    local issued, expiry, sig, text =
        tostring(blob or ""):match("^(%d+)~(%d+)~([A-Za-z0-9+/=]+)~(.*)$")
    if not issued or #text > MAX_TEXT or text:find("[~|]") then
        return nil
    end
    return issued, expiry, sig, text
end

-- signature checks cost ~50 ms: remember blobs that already passed
local verifiedBlobs = {}

--- nil+reason on failure; issued(number), expiry(number), text on success
local function verify(blob)
    local issued, expiry, sig, text = parseBlob(blob)
    if not issued then
        return nil, "format"
    end
    if time() > tonumber(expiry) then
        return nil, "expired"
    end
    if not verifiedBlobs[blob] then
        if not EHLFG.Crypto.VerifyMOTD(issued, expiry, text, sig) then
            return nil, "signature"
        end
        verifiedBlobs[blob] = true
    end
    return tonumber(issued), tonumber(expiry), text
end

--- store a verified blob; returns text, changed (nil if rejected)
local function accept(blob)
    local issued, expiry, text = verify(blob)
    if not issued then
        return nil
    end
    if issued < (EHLFGDB.communityIssued or 0) then
        return nil -- replay of something older than what we already saw
    end
    EHLFGDB.communityIssued = issued
    local changed = false
    if text == "" then
        changed = EHLFGDB.communityMsg ~= nil
        EHLFGDB.communityMsg = nil
    elseif not (EHLFGDB.communityMsg and EHLFGDB.communityMsg.text == text) then
        EHLFGDB.communityMsg = {
            text = text,
            at = date("%Y-%m-%d %H:%M"),
            expiry = expiry,
        }
        EHLFGDB.communityDismissed = nil
        changed = true
    end
    return text, changed
end

--- the currently stored, non-expired message (non-dismissed check is the UI's job)
function C.Current()
    local m = EHLFGDB and EHLFGDB.communityMsg
    if m and m.text and m.text ~= "" then
        if m.expiry and time() > m.expiry then
            return nil
        end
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

--- broadcast a signed blob produced by tools/motd-tool.ps1 (works from any
--- character; the blob authenticates itself). Empty signed text clears the
--- message network-wide. Returns ok, text-or-reason.
function C.PublishSigned(blob)
    blob = tostring(blob or ""):match("^%s*(.-)%s*$")
    local issued, reasonOrExpiry, text = verify(blob)
    if not issued then
        return false, reasonOrExpiry
    end
    if not accept(blob) then
        return false, "old" -- an even newer signed message was already seen
    end
    EHLFGDB.myMotd = text ~= "" and blob or nil
    if not T.Broadcast("MOTD2", blob) then
        return false, "channel"
    end
    if EHLFG.RefreshCommunityBanner then
        EHLFG.RefreshCommunityBanner()
    end
    return true, text
end

------------------------------------------------------------------------
-- receive
------------------------------------------------------------------------

T.RegisterHandler("MOTD2", function(body)
    local text, changed = accept(body)
    if text and changed and text ~= "" then
        EHLFG.Print(EHLFG.L["COMMUNITY_NEW"])
    end
    if text and EHLFG.RefreshCommunityBanner then
        EHLFG.RefreshCommunityBanner()
    end
end)

------------------------------------------------------------------------
-- while the publishing character is online, late joiners get the signed
-- blob on their REQ (same jitter pattern as listing re-broadcasts)
------------------------------------------------------------------------

local replyAt = nil

T.RegisterHandler("REQ", function()
    if EHLFGDB.myMotd then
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
            T.Broadcast("MOTD2", EHLFGDB.myMotd)
        end
    end
end)
