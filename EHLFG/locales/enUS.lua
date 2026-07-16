-- EHLFG enUS locale — MASTER file. Every user-facing string lives here.
-- Other locales may translate any subset; missing keys fall back to enUS.

EHLFG.locales.enUS = {
    -- generic
    ["ADDON_LOADED"] = "loaded (v%s). Type /ehlfg for help.",
    ["HELP"] = "/ehlfg opens the group browser — commands: test | status | ping | join | debug | locale <code>",

    -- transport / status
    ["CHANNEL_JOINED"] = "sync channel '%s' joined (index %d).",
    ["CHANNEL_RETRYING"] = "sync channel '%s' not available yet, retrying...",
    ["CHANNEL_FAILED"] = "could not join sync channel '%s'. Try /join %s and /reload.",
    ["STATUS_HEADER"] = "status:",
    ["STATUS_CHANNEL_OK"] = "  channel: '%s' at index %d",
    ["STATUS_CHANNEL_MISSING"] = "  channel: NOT joined ('%s')",
    ["STATUS_QUEUE"] = "  send queue: %d message(s)",
    ["STATUS_PEERS"] = "  peers seen: %d (last 10 min)",
    ["STATUS_VERSION"] = "  version %s, protocol %d",
    ["STATUS_TRAFFIC"] = "  traffic: %d sent, %d received",
    ["JOIN_FORCED"] = "retrying channel '%s' join...",

    -- debug UI
    ["UI_TITLE"] = "EHLFG v%s — transport test",
    ["UI_CHANNEL_OK"] = "Channel: '%s' |cff00ff00joined|r (index %d)",
    ["UI_CHANNEL_MISSING"] = "Channel: '%s' |cffff4444NOT joined|r",
    ["UI_TRAFFIC"] = "Traffic: %d sent, %d received",
    ["UI_PEERS_QUEUE"] = "Peers: %d — queue: %d",
    ["BTN_PING"] = "Ping",
    ["BTN_JOIN"] = "Join",
    ["BTN_DEBUG_ON"] = "Debug: ON",
    ["BTN_DEBUG_OFF"] = "Debug: off",

    -- ping test
    ["PING_SENT"] = "PING broadcast on '%s' — peers with EHLFG will answer.",
    ["PONG_RECEIVED"] = "PONG from %s (%.1fs, v%s)",
    ["PING_NO_CHANNEL"] = "cannot ping: sync channel not joined yet.",

    -- community message (signature-verified, see core/Crypto.lua)
    ["COMMUNITY_NEW"] = "verified community message from the EHLFG authors - open the browser to read it.",
    ["COMMUNITY_LABEL"] = "|cffffd700Community message from the EHLFG authors:|r",
    ["MOTD_USAGE"] = "usage: /ehlfg motd <signed message from tools/motd-tool.ps1> - works from any character; only correctly signed messages are accepted.",
    ["MOTD_SENT"] = "signed community message broadcast (late joiners get it while this character is online).",
    ["MOTD_CLEARED"] = "community message cleared network-wide.",
    ["MOTD_INVALID"] = "message rejected (%s) - only messages signed with the EHLFG private key are accepted.",

    -- update notice
    ["UPDATE_AVAILABLE"] = "|cff00ff00a new version is out!|r v%s is available (you have v%s) — download it here:",

    -- debug / locale
    ["DEBUG_ON"] = "debug logging enabled.",
    ["DEBUG_OFF"] = "debug logging disabled.",
    ["LOCALE_SET"] = "locale set to %s (reload UI to apply).",
    ["LOCALE_UNKNOWN"] = "unknown locale '%s'. Available: %s",

    -- announce
    ["ANNOUNCE"] = "Announce",
    ["ANNOUNCE_CD"] = "Announce (%ds)",
    ["ANNOUNCE_THROTTLED"] = "announce is on cooldown (%ds left).",
    ["ANNOUNCE_SENT"] = "announcement sent.",
    ["ANNOUNCE_NO_WORLD"] = "world channel not found — join it with /join world.",

    -- browser
    ["BROWSER_TITLE"] = "EHLFG — EbonHold Looking For Group",
    ["TAB_SEARCH"] = "Search",
    ["TAB_CREATE"] = "Create a group",
    ["SEARCH_LOCKED"] = "Close your current listing to access Search.",
    ["TAB_WORLD"] = "World Chat",
    ["WORLD_HINT"] = "Group-search messages from the world channel (LFM / LFG / need ...). Click a line to whisper.",
    ["WORLD_EMPTY"] = "No group-search messages seen on the world channel yet.",
    ["WORLD_CLICK"] = "Whisper %s",
    ["MINIMAP_CLICK"] = "Click: open the group browser",
    ["MINIMAP_DRAG"] = "Drag: move this button around the minimap",
    ["SUBTAB_RAID"] = "Raid",
    ["SUBTAB_BOARD"] = "Ash Board",
    ["SUBTAB_OTHER"] = "Other",
    ["SUBTAB_RAID_BODY"] = "Raid groups (ICC, RS, ToC, Ulduar, Naxx, VoA, OS, EoE).\nMore raid options coming soon.",
    ["SUBTAB_BOARD_BODY"] = "Ash Board missions — objective-based groups.\nBoard integration coming soon.",
    ["SUBTAB_OTHER_BODY"] = "Dungeons, farming and custom groups.\nMore options coming soon.",
    ["LBL_CONTENT"] = "Content:",
    ["LBL_NEED"] = "Looking for:",
    ["LBL_REQS"] = "Requirements:",
    ["LBL_ANNOUNCE"] = "Announce to:",
    ["FILTERS"] = "Show groups needing:",
    ["FILTER_T"] = "Tank",
    ["FILTER_H"] = "Healer",
    ["FILTER_D"] = "DPS",
    ["FILTER_TIER_ANY"] = "Tier: any",
    ["BTN_REFRESH"] = "Refresh",
    ["NO_LISTINGS"] = "No groups listed right now. Create one below!",
    ["MORE_LISTINGS"] = "...and %d more (narrow your filters)",

    -- create panel
    ["CREATE_HEADER"] = "Create / manage your group",
    ["TIER_NONE"] = "No HC",
    ["ROLE_T"] = "T",
    ["ROLE_H"] = "H",
    ["ROLE_D"] = "D",
    ["HP_NONE"] = "any HP",
    ["HP_LABEL"] = "min HP",
    ["REQ_TIER"] = "require tier selected",
    ["NOTE_LABEL"] = "note:",
    ["BTN_PUBLISH"] = "Publish",
    ["BTN_UPDATE"] = "Update",
    ["BTN_CLOSE_LISTING"] = "Close listing",
    ["CH_WORLD"] = "World",
    ["CH_GUILD"] = "Guild",
    ["PUBLISHED"] = "listing published — broadcasting on the hidden channel every 60s.",
    ["LISTING_CLOSED"] = "listing closed.",
    ["MY_LISTING"] = "Your listing: %s",
    ["NO_MY_LISTING"] = "You have no active listing.",
}
