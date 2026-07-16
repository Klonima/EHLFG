-- EHLFG Crypto: RSA-SHA256 signature VERIFICATION for community messages.
-- Only the PUBLIC key lives here; signing happens outside the game with
-- tools/motd-tool.ps1 (private key never ships). A repackaged addon cannot
-- forge messages that genuine installs accept — it can only strip this check
-- from its own copies.
--
-- Pure Lua 5.1 with no WoW APIs so it runs under a standalone interpreter
-- (tests) and in the 3.3.5a client. Verification is ~17 modular
-- multiplications of 768-bit numbers: fast enough to run once per message,
-- and Community.lua caches the result per blob.

local Crypto = {}
EHLFG.Crypto = Crypto

-- 768-bit RSA public modulus, e = 65537. Regenerate with motd-tool.ps1 keygen.
local PUB_N_HEX = "bc34072e0799251cc9f45ba83b83bdcab9015be4a0192fc9e5b3d2bcdc970af8ba67e8c3bc188c2b094fef49a15040ba767c601c0b2cc490094b59c3f553855f2b1cb3bc0409f60e9f508f663977bbe342a37eaf87875db7f524a43b6c310701"
local KEY_BYTES = 96

local floor, char, byte, rep = math.floor, string.char, string.byte, string.rep

------------------------------------------------------------------------
-- 32-bit ops via 4-bit lookup tables (the 3.3.5 'bit' library returns
-- signed values; arithmetic tables avoid that whole class of bugs and
-- keep this file interpreter-independent)
------------------------------------------------------------------------

local xor4, and4 = {}, {}
for a = 0, 15 do
    xor4[a], and4[a] = {}, {}
    for b = 0, 15 do
        local x, n, p, va, vb = 0, 0, 1, a, b
        for _ = 1, 4 do
            local ba, bb = va % 2, vb % 2
            if ba ~= bb then x = x + p end
            if ba == 1 and bb == 1 then n = n + p end
            p = p * 2
            va = (va - ba) / 2
            vb = (vb - bb) / 2
        end
        xor4[a][b], and4[a][b] = x, n
    end
end

local function bxor32(a, b)
    local r, p = 0, 1
    for _ = 1, 8 do
        local na, nb = a % 16, b % 16
        r = r + xor4[na][nb] * p
        a = (a - na) / 16
        b = (b - nb) / 16
        p = p * 16
    end
    return r
end

local function band32(a, b)
    local r, p = 0, 1
    for _ = 1, 8 do
        local na, nb = a % 16, b % 16
        r = r + and4[na][nb] * p
        a = (a - na) / 16
        b = (b - nb) / 16
        p = p * 16
    end
    return r
end

local function bnot32(x)
    return 4294967295 - x
end

local function ror32(x, n)
    local m = 2 ^ n
    local lo = x % m
    return lo * 2 ^ (32 - n) + (x - lo) / m
end

local function shr32(x, n)
    return floor(x / 2 ^ n)
end

------------------------------------------------------------------------
-- SHA-256 (FIPS 180-4), returns the 32-byte raw digest
------------------------------------------------------------------------

local K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function sha256(msg)
    local len = #msg
    local bitlenLo = (len * 8) % 4294967296
    local bitlenHi = floor(len * 8 / 4294967296)
    msg = msg .. "\128" .. rep("\0", (55 - len) % 64)
        .. char(floor(bitlenHi / 16777216) % 256, floor(bitlenHi / 65536) % 256,
                floor(bitlenHi / 256) % 256, bitlenHi % 256)
        .. char(floor(bitlenLo / 16777216) % 256, floor(bitlenLo / 65536) % 256,
                floor(bitlenLo / 256) % 256, bitlenLo % 256)

    local h1, h2, h3, h4 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
    local h5, h6, h7, h8 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    local w = {}

    for blockStart = 1, #msg, 64 do
        for i = 1, 16 do
            local o = blockStart + (i - 1) * 4
            local b1v, b2v, b3v, b4v = byte(msg, o, o + 3)
            w[i] = b1v * 16777216 + b2v * 65536 + b3v * 256 + b4v
        end
        for i = 17, 64 do
            local x, y = w[i - 15], w[i - 2]
            local s0 = bxor32(bxor32(ror32(x, 7), ror32(x, 18)), shr32(x, 3))
            local s1 = bxor32(bxor32(ror32(y, 17), ror32(y, 19)), shr32(y, 10))
            w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
        end

        local a, b, c, d, e, f, g, h = h1, h2, h3, h4, h5, h6, h7, h8
        for i = 1, 64 do
            local S1 = bxor32(bxor32(ror32(e, 6), ror32(e, 11)), ror32(e, 25))
            local ch = bxor32(band32(e, f), band32(bnot32(e), g))
            local temp1 = (h + S1 + ch + K[i] + w[i]) % 4294967296
            local S0 = bxor32(bxor32(ror32(a, 2), ror32(a, 13)), ror32(a, 22))
            local maj = bxor32(bxor32(band32(a, b), band32(a, c)), band32(b, c))
            local temp2 = (S0 + maj) % 4294967296
            h, g, f, e = g, f, e, (d + temp1) % 4294967296
            d, c, b, a = c, b, a, (temp1 + temp2) % 4294967296
        end

        h1 = (h1 + a) % 4294967296
        h2 = (h2 + b) % 4294967296
        h3 = (h3 + c) % 4294967296
        h4 = (h4 + d) % 4294967296
        h5 = (h5 + e) % 4294967296
        h6 = (h6 + f) % 4294967296
        h7 = (h7 + g) % 4294967296
        h8 = (h8 + h) % 4294967296
    end

    local out = {}
    for _, v in ipairs({ h1, h2, h3, h4, h5, h6, h7, h8 }) do
        out[#out + 1] = char(floor(v / 16777216) % 256, floor(v / 65536) % 256,
                             floor(v / 256) % 256, v % 256)
    end
    return table.concat(out)
end

function Crypto.SHA256Hex(msg)
    return (sha256(msg):gsub(".", function(c)
        return string.format("%02x", byte(c))
    end))
end

------------------------------------------------------------------------
-- base64 decode (standard alphabet, '=' padding)
------------------------------------------------------------------------

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local b64val = {}
for i = 1, #B64 do
    b64val[B64:sub(i, i)] = i - 1
end

function Crypto.B64Decode(s)
    s = tostring(s or ""):gsub("=+$", "")
    local out, acc, nbits = {}, 0, 0
    for c in s:gmatch(".") do
        local v = b64val[c]
        if not v then
            return nil
        end
        acc = acc * 64 + v
        nbits = nbits + 6
        if nbits >= 8 then
            nbits = nbits - 8
            local m = 2 ^ nbits
            local b = floor(acc / m)
            out[#out + 1] = char(b)
            acc = acc % m
        end
    end
    return table.concat(out)
end

------------------------------------------------------------------------
-- minimal bignum: little-endian arrays of 24-bit limbs (products fit
-- exactly in Lua doubles). Just enough for s^65537 mod n.
------------------------------------------------------------------------

local BASE = 16777216 -- 2^24

local function bnTrim(a)
    while #a > 0 and a[#a] == 0 do
        a[#a] = nil
    end
    return a
end

local function bnFromBytes(s) -- big-endian byte string
    local n, limb, mult, cnt = {}, 0, 1, 0
    for i = #s, 1, -1 do
        limb = limb + byte(s, i) * mult
        mult = mult * 256
        cnt = cnt + 1
        if cnt == 3 then
            n[#n + 1] = limb
            limb, mult, cnt = 0, 1, 0
        end
    end
    if cnt > 0 then
        n[#n + 1] = limb
    end
    return bnTrim(n)
end

local function bnFromHex(hx)
    if #hx % 2 == 1 then
        hx = "0" .. hx
    end
    local bytes = hx:gsub("%x%x", function(cc)
        return char(tonumber(cc, 16))
    end)
    return bnFromBytes(bytes)
end

local function bnCmp(a, b)
    if #a ~= #b then
        return #a > #b and 1 or -1
    end
    for i = #a, 1, -1 do
        if a[i] ~= b[i] then
            return a[i] > b[i] and 1 or -1
        end
    end
    return 0
end

local function bnSub(a, b) -- requires a >= b
    local r, borrow = {}, 0
    for i = 1, #a do
        local v = a[i] - (b[i] or 0) - borrow
        if v < 0 then
            v, borrow = v + BASE, 1
        else
            borrow = 0
        end
        r[i] = v
    end
    return bnTrim(r)
end

local function bnMul(a, b)
    local r = {}
    for i = 1, #a + #b do
        r[i] = 0
    end
    for i = 1, #a do
        local ai = a[i]
        if ai ~= 0 then
            local carry = 0
            for j = 1, #b do
                local k = i + j - 1
                local t = r[k] + ai * b[j] + carry
                local lo = t % BASE
                r[k] = lo
                carry = (t - lo) / BASE
            end
            local k = i + #b
            while carry > 0 do
                local t = r[k] + carry
                local lo = t % BASE
                r[k] = lo
                carry = (t - lo) / BASE
                k = k + 1
            end
        end
    end
    return bnTrim(r)
end

local function bnBitLen(a)
    if #a == 0 then
        return 0
    end
    local top, bits = a[#a], 0
    while top > 0 do
        bits = bits + 1
        top = floor(top / 2)
    end
    return (#a - 1) * 24 + bits
end

local function bnShl(a, k)
    local limbShift = floor(k / 24)
    local m = 2 ^ (k % 24)
    local r = {}
    for i = 1, limbShift do
        r[i] = 0
    end
    local carry = 0
    for i = 1, #a do
        local t = a[i] * m + carry
        local lo = t % BASE
        r[limbShift + i] = lo
        carry = (t - lo) / BASE
    end
    if carry > 0 then
        r[limbShift + #a + 1] = carry
    end
    return bnTrim(r)
end

-- binary reduction: subtract shifted copies of n until x < n
local function bnMod(x, n)
    local nbits = bnBitLen(n)
    while bnCmp(x, n) >= 0 do
        local d = bnBitLen(x) - nbits
        local t = bnShl(n, d)
        if bnCmp(t, x) > 0 then
            t = bnShl(n, d - 1)
        end
        x = bnSub(x, t)
    end
    return x
end

local function bnPowE65537(s, n)
    local x = bnMod(s, n)
    local base = x
    for _ = 1, 16 do
        x = bnMod(bnMul(x, x), n)
    end
    return bnMod(bnMul(x, base), n)
end

------------------------------------------------------------------------
-- signature verification
------------------------------------------------------------------------

local PUB_N = bnFromHex(PUB_N_HEX)

--- Verify a community-message signature.
--- issued/expiry must be the EXACT decimal strings from the wire (the hash
--- covers them verbatim); sigB64 is the 96-byte signature in base64.
function Crypto.VerifyMOTD(issued, expiry, text, sigB64)
    if Crypto.broken then
        return false
    end
    local sig = Crypto.B64Decode(sigB64)
    if not sig or #sig ~= KEY_BYTES then
        return false
    end
    local s = bnFromBytes(sig)
    if bnCmp(s, PUB_N) >= 0 then
        return false
    end
    local m = bnPowE65537(s, PUB_N)
    local h = sha256("EHLFG-MOTD2|" .. issued .. "|" .. expiry .. "|" .. (text or ""))
    local em = "\1" .. rep("\255", KEY_BYTES - 34) .. "\0" .. h
    return bnCmp(m, bnFromBytes(em)) == 0
end

------------------------------------------------------------------------
-- self-test: one known SHA-256 vector at load; a broken digest must fail
-- CLOSED (reject everything), never open
------------------------------------------------------------------------

if Crypto.SHA256Hex("abc") ~= "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" then
    Crypto.broken = true
    if EHLFG.Print then
        EHLFG.Print("Crypto self-test FAILED - community message verification disabled.")
    end
end
