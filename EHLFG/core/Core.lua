-- EHLFG Core: namespace, saved variables, logging, announce cooldown state.

EHLFG = EHLFG or {}
EHLFG.VERSION = "0.2.0"
EHLFG.PROTOCOL = 2
EHLFG.locales = {}

-- >>> EDIT ME: set your real GitHub repo before publishing <<<
EHLFG.UPDATE_URL = "https://github.com/YOURNAME/EHLFG/releases"

-- characters trusted to publish community messages (server-stamped sender
-- names cannot be spoofed on a single realm; add your alts here if needed)
EHLFG.COMMUNITY_AUTHORS = { Klonima = true }

local DEFAULTS = {
    channel = "ehlfg",
    debug = false,
    locale = nil, -- nil = auto (GetLocale)
}

function EHLFG.InitDB()
    EHLFGDB = EHLFGDB or {}
    for k, v in pairs(DEFAULTS) do
        if EHLFGDB[k] == nil then
            EHLFGDB[k] = v
        end
    end
    return EHLFGDB
end

function EHLFG.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99EHLFG:|r " .. tostring(text))
end

function EHLFG.Debug(text)
    if EHLFGDB and EHLFGDB.debug then
        DEFAULT_CHAT_FRAME:AddMessage("|cff888888EHLFG[d]:|r " .. tostring(text))
    end
end

------------------------------------------------------------------------
-- Version gossip: every protocol message carries the sender's version in
-- its envelope; seeing a newer semver triggers a once-per-session invite
-- to update from GitHub. Detection only — Lua cannot download files.
------------------------------------------------------------------------
local updateNotified = false

local function versionScore(v)
    local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.(%d+)")
    if not a then
        return nil
    end
    return tonumber(a) * 1000000 + tonumber(b) * 1000 + tonumber(c)
end

function EHLFG.CheckRemoteVersion(remote)
    if updateNotified or not remote or remote == "" then
        return
    end
    local r, mine = versionScore(remote), versionScore(EHLFG.VERSION)
    if r and mine and r > mine then
        updateNotified = true
        EHLFG.Print(EHLFG.L["UPDATE_AVAILABLE"]:format(remote, EHLFG.VERSION))
        EHLFG.Print("|cffffd700" .. EHLFG.UPDATE_URL .. "|r")
    end
end

------------------------------------------------------------------------
-- Announce cooldown (addon-wide, not per-frame). The public-channel
-- announce is ALWAYS user-initiated; this enforces the 60 s throttle and
-- feeds the button countdown ("Announce (42s)").
------------------------------------------------------------------------
local ANNOUNCE_COOLDOWN = 60
local lastAnnounce = -math.huge

function EHLFG.AnnounceCooldownRemaining()
    local remaining = ANNOUNCE_COOLDOWN - (GetTime() - lastAnnounce)
    return remaining > 0 and remaining or 0
end

function EHLFG.CanAnnounce()
    return EHLFG.AnnounceCooldownRemaining() == 0
end

function EHLFG.MarkAnnounced()
    lastAnnounce = GetTime()
end
