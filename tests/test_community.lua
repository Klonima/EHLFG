-- Offline test for EHLFG/core/Community.lua message-acceptance logic,
-- with WoW APIs stubbed and the REAL Crypto.lua underneath.

-- ---- WoW stubs -------------------------------------------------------
time = os.time
date = os.date
GetTime = os.clock
function CreateFrame()
    return { SetScript = function() end, RegisterEvent = function() end }
end

EHLFG = {}
EHLFGDB = {}
local printed = {}
EHLFG.Print = function(t) printed[#printed + 1] = tostring(t) end
EHLFG.L = setmetatable({}, { __index = function(_, k) return k end })

local handlers, broadcasts = {}, {}
EHLFG.Transport = {
    RegisterHandler = function(msgType, fn) handlers[msgType] = fn end,
    Broadcast = function(msgType, body)
        broadcasts[#broadcasts + 1] = { msgType, body }
        return true
    end,
}

dofile("EHLFG\\core\\Crypto.lua")
dofile("EHLFG\\core\\Community.lua")
local C = EHLFG.Community

-- ---- genuine blobs signed with the production key ---------------------
local OLD = "1784174178~1786766178~fBvfeP0FsJXx4nTkZ87+MUhIqJqwVSLWCJqstIbxggmi5B1DjylExMakk46a9bfnLGn/aUotrmcYN6RCIyVwmSdF7TVaLTkfFOeUt9r6LjHzTjDiA1G5M76HNpfNKCgc~Bienvenidos a EHLFG! Evento ICC HC5 sabado 20:00"
local NEW = "1784174317~1786766317~XJ49sHYTJ+J+DGhdaAIjOktXSZQwXCRFvKB5wA4muQwn2Rv212uvyC9tyIxluTghJJLuYADl3ZVhVgV9ETEJ2KfHkBKLEwhoyM3EK/NOHH7vPJf2q6Vxy/CKO+Xg2IoB~Segundo mensaje mas nuevo"
local CLEAR = "1784174336~1786766336~slj6DrjCYvNNVoqFEcsHBPMTMyyOIBVHfaieUGsPfVQJzdbH1z3Kx91fYKfh8Wt87U/LzOEuNJC/pfFygiBMMfsgunBRs6oiwcRhTvPC5iY/Tp5Au83QMRgGxZOlLiL9~"
local EXPIRED = "1784174336~1784087936~O+0Fv2XyE5YjMfZfNbMyTxHxdb72ASR1A3sqpbbsSWpPgw1xgQMxatDVWbu6SuHgeCSN2L5i+9FjFyDNRAoVwtNdQ8rZ+OBb0pEaU+uKWfePh+/PrqSDCZLaifjvncaV~Mensaje ya caducado"
local TAMPERED = NEW:gsub("Segundo", "HACKEADO")

local fails = 0
local function check(name, cond)
    if cond then
        print("ok   " .. name)
    else
        fails = fails + 1
        print("FAIL " .. name)
    end
end

local motd2 = handlers["MOTD2"]
check("MOTD2 handler registered", type(motd2) == "function")
check("REQ handler registered", type(handlers["REQ"]) == "function")

-- receive path
motd2(OLD, "SomeAlt")
check("genuine accepted", EHLFGDB.communityMsg and EHLFGDB.communityMsg.text:find("Bienvenidos") ~= nil)
check("issued recorded", EHLFGDB.communityIssued == 1784174178)
check("new-message chat notice", #printed == 1)

motd2(OLD, "SomeAlt")
check("duplicate is silent", #printed == 1)

motd2(TAMPERED, "Attacker")
check("tampered rejected", EHLFGDB.communityMsg.text:find("HACKEADO") == nil)

motd2(EXPIRED, "Attacker")
check("expired rejected", EHLFGDB.communityMsg.text:find("caducado") == nil)

motd2(NEW, "AnotherAlt")
check("newer supersedes", EHLFGDB.communityMsg.text == "Segundo mensaje mas nuevo")

motd2(OLD, "Attacker")
check("replay of older rejected", EHLFGDB.communityMsg.text == "Segundo mensaje mas nuevo")

check("Current() returns msg", C.Current() ~= nil)
C.Dismiss()
check("dismiss works", C.IsDismissed() == true)

motd2(CLEAR, "AnyAlt")
check("signed clear empties banner", EHLFGDB.communityMsg == nil and C.Current() == nil)

motd2(NEW, "Attacker")
check("replay after clear rejected", EHLFGDB.communityMsg == nil)

-- publish path (any character, no name checks anywhere)
EHLFGDB.communityIssued = nil -- fresh network state
local ok, info = C.PublishSigned(NEW)
check("publish signed ok", ok == true and info == "Segundo mensaje mas nuevo")
check("publish broadcasts MOTD2", broadcasts[#broadcasts][1] == "MOTD2" and broadcasts[#broadcasts][2] == NEW)
check("publish stores myMotd for REQ replies", EHLFGDB.myMotd == NEW)

ok, info = C.PublishSigned(OLD)
check("publish of older blob refused", ok == false and info == "old")

ok, info = C.PublishSigned(CLEAR)
check("publish clear ok", ok == true and info == "")
check("clear wipes myMotd", EHLFGDB.myMotd == nil)

ok, info = C.PublishSigned(TAMPERED)
check("publish tampered refused", ok == false and info == "signature")

ok, info = C.PublishSigned(EXPIRED)
check("publish expired refused", ok == false and info == "expired")

ok, info = C.PublishSigned("not a blob at all")
check("publish garbage refused", ok == false and info == "format")

print(fails == 0 and "\nALL TESTS PASSED" or ("\n" .. fails .. " FAILURES"))
os.exit(fails == 0 and 0 or 1)

