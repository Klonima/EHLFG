-- luacheck config for EHLFG (WoW 3.3.5a / Lua 5.1)
std = "lua51"
max_line_length = false
self = false

-- pragmatic noise reduction
ignore = {
    "212", -- unused argument (WoW handlers get args we often skip)
    "213", -- unused loop variable
    "542", -- empty if branch (used for documented no-ops)
}

globals = {
    -- ours (writable)
    "EHLFG",
    "EHLFGDB",
    "SLASH_EHLFG1",
    -- WoW tables addons legitimately write into (dotted = writable field)
    "SlashCmdList.EHLFG",
}

read_globals = {
    -- Lua additions provided by WoW
    "strtrim", "strsplit", "strjoin", "tinsert", "tremove", "format", "gsub",
    "wipe", "date", "time",

    -- WoW API used by EHLFG (extend as needed)
    "CreateFrame", "UIParent", "Minimap", "GameTooltip", "DEFAULT_CHAT_FRAME",
    "GetTime", "GetLocale", "GetRealmName", "UnitName", "UnitClass", "UnitLevel",
    "UnitHealthMax", "IsInGuild", "GetNumPartyMembers", "GetNumRaidMembers",
    "JoinChannelByName", "GetChannelList", "GetChannelName",
    "SendChatMessage", "SendAddonMessage",
    "ChatFrame_AddMessageEventFilter", "ChatFrame_RemoveChannel", "ChatFrame_SendTell",
    "NUM_CHAT_WINDOWS", "PlaySound", "GetCursorPosition",
    "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab", "PanelTemplates_TabResize",
    "UISpecialFrames", "SlashCmdList", "InviteUnit",
    "math", "string", "table",
}

files["EHLFG/locales/"] = {
    max_line_length = false,
}
