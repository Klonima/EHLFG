-- EHLFG Main: boot, slash commands, and the PING/PONG transport self-test
-- used to validate the sync layer between two clients.

local T = EHLFG.Transport

------------------------------------------------------------------------
-- Transport self-test: /ehlfg ping broadcasts on the hidden channel; every
-- peer answers with a direct whisper (exercises BOTH transport paths).
------------------------------------------------------------------------

T.RegisterHandler("PING", function(body, sender)
    -- body = sender's GetTime; echo it back so they can compute RTT
    -- (versions travel in the message envelope since protocol 2)
    T.Whisper(sender, "PONG", body)
end)

T.RegisterHandler("PONG", function(body, sender, via, ver)
    local rtt = tonumber(body) and (GetTime() - tonumber(body)) or 0
    EHLFG.Print(EHLFG.L["PONG_RECEIVED"]:format(sender, rtt, ver ~= "" and ver or "?"))
end)

------------------------------------------------------------------------
-- Boot
------------------------------------------------------------------------

local boot = CreateFrame("Frame", "EHLFGBootFrame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, name)
    if name ~= "EHLFG" then
        return
    end
    EHLFG.InitDB()
    EHLFG.SetLocale(EHLFGDB.locale or GetLocale())
    EHLFG.Print(EHLFG.L["ADDON_LOADED"]:format(EHLFG.VERSION))
    self:UnregisterEvent("ADDON_LOADED")
end)

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------

SLASH_EHLFG1 = "/ehlfg"
SlashCmdList["EHLFG"] = function(input)
    local L = EHLFG.L
    input = (input or ""):match("^%s*(.-)%s*$")
    local cmd, rest = input:match("^(%S*)%s*(.*)$")
    cmd = cmd:lower()

    if cmd == "status" then
        EHLFG.Print(L["STATUS_HEADER"])
        local idx = T.ChannelIndex()
        if idx and idx > 0 then
            EHLFG.Print(L["STATUS_CHANNEL_OK"]:format(EHLFGDB.channel, idx))
        else
            EHLFG.Print(L["STATUS_CHANNEL_MISSING"]:format(EHLFGDB.channel))
            T.EnsureChannel()
        end
        EHLFG.Print(L["STATUS_QUEUE"]:format(T.QueueSize()))
        EHLFG.Print(L["STATUS_PEERS"]:format(T.PeerCount()))
        local sent, recv = T.Stats()
        EHLFG.Print(L["STATUS_TRAFFIC"]:format(sent, recv))
        EHLFG.Print(L["STATUS_VERSION"]:format(EHLFG.VERSION, EHLFG.PROTOCOL))
    elseif cmd == "join" then
        T.EnsureChannel()
        EHLFG.Print(L["JOIN_FORCED"]:format(EHLFGDB.channel))
    elseif cmd == "ping" then
        if T.Broadcast("PING", string.format("%.3f", GetTime())) then
            EHLFG.Print(L["PING_SENT"]:format(EHLFGDB.channel))
        else
            EHLFG.Print(L["PING_NO_CHANNEL"])
        end
    elseif cmd == "debug" then
        EHLFGDB.debug = not EHLFGDB.debug
        EHLFG.Print(EHLFGDB.debug and L["DEBUG_ON"] or L["DEBUG_OFF"])
    elseif cmd == "locale" then
        if rest ~= "" then
            if EHLFG.locales[rest] or rest == "enUS" then
                EHLFGDB.locale = rest
                EHLFG.SetLocale(rest)
                EHLFG.Print(L["LOCALE_SET"]:format(rest))
            else
                local names = {}
                for k in pairs(EHLFG.locales) do
                    names[#names + 1] = k
                end
                EHLFG.Print(L["LOCALE_UNKNOWN"]:format(rest, table.concat(names, ", ")))
            end
        end
    elseif cmd == "motd" then
        if rest == "" then
            EHLFG.Print(L["MOTD_USAGE"])
        else
            local ok, info = EHLFG.Community.PublishSigned(rest)
            if not ok then
                EHLFG.Print(L["MOTD_INVALID"]:format(tostring(info)))
            elseif info == "" then
                EHLFG.Print(L["MOTD_CLEARED"])
            else
                EHLFG.Print(L["MOTD_SENT"])
            end
        end
    elseif cmd == "test" then
        EHLFG.ToggleDebugUI()
    elseif cmd == "" then
        EHLFG.ToggleBrowser()
    else
        EHLFG.Print(L["HELP"])
    end
end
