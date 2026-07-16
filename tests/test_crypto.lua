-- Offline test harness for EHLFG/core/Crypto.lua (plain Lua 5.1)

EHLFG = {}
dofile("EHLFG\\core\\Crypto.lua")
local C = EHLFG.Crypto

local fails = 0
local function check(name, cond)
    if cond then
        print("ok   " .. name)
    else
        fails = fails + 1
        print("FAIL " .. name)
    end
end

-- SHA-256 vectors (FIPS + .NET cross-checks around block boundaries)
check("sha empty", C.SHA256Hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
check("sha abc", C.SHA256Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
check("sha 2-block", C.SHA256Hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
    == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
check("sha fox", C.SHA256Hex("The quick brown fox jumps over the lazy dog")
    == "d7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592")
check("sha len200", C.SHA256Hex(string.rep("a", 200)) == "c2a908d98f5df987ade41b5fce213067efbcc21ef2240212a41e54b5e7c28ae5")
check("sha len55", C.SHA256Hex(string.rep("x", 55)) == "d5e285683cd4efc02d021a5c62014694958901005d6f71e89e0989fac77e4072")
check("sha len56", C.SHA256Hex(string.rep("y", 56)) == "4877e564e5e36e367c7c8d59670774becd3350610b6df4c399c9fa9b66da5813")
check("sha len64", C.SHA256Hex(string.rep("z", 64)) == "72996563049cc84daa2c3f31fd5c3d10770e69d6ebbb8da5b6d76db303dbae43")

-- base64
check("b64 Man", C.B64Decode("TWFu") == "Man")
check("b64 Ma", C.B64Decode("TWE=") == "Ma")
check("b64 M", C.B64Decode("TQ==") == "M")
check("b64 bad char", C.B64Decode("T~==") == nil)
check("b64 binary", C.B64Decode("AAEC/w==") == "\0\1\2\255")

-- real blob signed by tools/motd-tool.ps1 with the production key
local issued = "1784174178"
local expiry = "1786766178"
local sig = "fBvfeP0FsJXx4nTkZ87+MUhIqJqwVSLWCJqstIbxggmi5B1DjylExMakk46a9bfnLGn/aUotrmcYN6RCIyVwmSdF7TVaLTkfFOeUt9r6LjHzTjDiA1G5M76HNpfNKCgc"
local text = "Bienvenidos a EHLFG! Evento ICC HC5 sabado 20:00"

local t0 = os.clock()
check("verify genuine", C.VerifyMOTD(issued, expiry, text, sig) == true)
local dt = os.clock() - t0
print(string.format("     (one verification took %.0f ms)", dt * 1000))

check("reject tampered text", C.VerifyMOTD(issued, expiry, text .. "!", sig) == false)
check("reject tampered issued", C.VerifyMOTD("1784174179", expiry, text, sig) == false)
check("reject tampered expiry", C.VerifyMOTD(issued, "1886766178", text, sig) == false)
check("reject tampered sig", C.VerifyMOTD(issued, expiry, text, "A" .. sig:sub(2)) == false)
check("reject short sig", C.VerifyMOTD(issued, expiry, text, "AAAA") == false)
check("reject garbage sig", C.VerifyMOTD(issued, expiry, text, string.rep("~", 128)) == false)
check("reject empty sig", C.VerifyMOTD(issued, expiry, text, "") == false)
check("reject nil-ish sig", C.VerifyMOTD(issued, expiry, text, nil) == false)

-- all-FF signature >= N must be rejected before any math
check("reject sig >= N", C.VerifyMOTD(issued, expiry, text, string.rep("/", 128)) == false)

print(fails == 0 and "\nALL TESTS PASSED" or ("\n" .. fails .. " FAILURES"))
os.exit(fails == 0 and 0 or 1)

