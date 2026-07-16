<#
.SYNOPSIS
  EHLFG community-message (MOTD) signing tool. RSA-768 + SHA-256.

  The addon ships only the PUBLIC key (EHLFG/core/Crypto.lua) and verifies
  every community message before showing it. Messages are signed HERE, outside
  the game, with the private key. Anyone can rebroadcast a signed message from
  any character; nobody can forge one.

.DESCRIPTION
  Commands:
    keygen              generate keys\motd_private.json (once; -Force to replace)
                        and print the public modulus to embed in Crypto.lua
    sign "<text>"       sign a message (default validity: -Days 14)
    clear               sign an EMPTY message that clears the banner network-wide

  Output of sign/clear is a one-line in-game command:
    /ehlfg motd <issued>~<expiry>~<signatureB64>~<text>

  KEEP keys\motd_private.json PRIVATE AND BACKED UP. It is gitignored; if it
  leaks, anyone can sign messages; if it is lost, publishing requires shipping
  a new public key in an addon update.

.EXAMPLE
  .\motd-tool.ps1 keygen
  .\motd-tool.ps1 sign "Server event Saturday 20:00 - ICC HC5, sign up!"
  .\motd-tool.ps1 sign "Short notice" -Days 3
  .\motd-tool.ps1 clear
#>
param(
    [Parameter(Position = 0)][ValidateSet("keygen", "sign", "clear")][string]$Command = "",
    [Parameter(Position = 1)][string]$Text = "",
    [int]$Days = 14,
    [string]$KeyFile = "",
    [switch]$Force
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Numerics

$KEY_BITS = 768
$KEY_BYTES = $KEY_BITS / 8          # 96-byte signatures -> 128 chars base64
$MAX_TEXT_BYTES = 70                # keeps the whole broadcast under the 250-byte channel limit

if ($KeyFile -eq "") { $KeyFile = Join-Path (Split-Path $PSScriptRoot) "keys\motd_private.json" }

function Bytes-ToHex([byte[]]$b) { ($b | ForEach-Object { $_.ToString("x2") }) -join "" }

function Hex-ToBytes([string]$h) {
    $out = New-Object byte[] ($h.Length / 2)
    for ($i = 0; $i -lt $out.Length; $i++) { $out[$i] = [Convert]::ToByte($h.Substring($i * 2, 2), 16) }
    return ,$out
}

function BigInt-FromBE([byte[]]$be) {
    # BigInteger wants little-endian two's complement; append 0x00 to force positive
    $le = New-Object byte[] ($be.Length + 1)
    for ($i = 0; $i -lt $be.Length; $i++) { $le[$i] = $be[$be.Length - 1 - $i] }
    return New-Object System.Numerics.BigInteger(,$le)
}

function BigInt-ToBE([System.Numerics.BigInteger]$v, [int]$len) {
    $le = $v.ToByteArray()
    $n = $le.Length
    while ($n -gt 1 -and $le[$n - 1] -eq 0) { $n-- }   # drop sign byte
    if ($n -gt $len) { throw "value does not fit in $len bytes" }
    $be = New-Object byte[] $len
    for ($i = 0; $i -lt $n; $i++) { $be[$len - 1 - $i] = $le[$i] }
    return ,$be
}

if ($Command -eq "") {
    Write-Host "usage: motd-tool.ps1 keygen | sign `"<text>`" [-Days N] | clear [-Days N]"
    Write-Host "run:   Get-Help .\motd-tool.ps1 -Detailed"
    exit 1
}

if ($Command -eq "keygen") {
    if ((Test-Path $KeyFile) -and -not $Force) {
        throw "key file already exists: $KeyFile (use -Force to REPLACE it - old signatures stay valid only for clients still shipping the old public key)"
    }
    $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider($KEY_BITS)
    $p = $rsa.ExportParameters($true)
    $key = [ordered]@{
        comment = "EHLFG MOTD private key - NEVER commit, NEVER share. Backup safely."
        bits    = $KEY_BITS
        n       = Bytes-ToHex $p.Modulus
        e       = Bytes-ToHex $p.Exponent
        d       = Bytes-ToHex $p.D
    }
    New-Item -ItemType Directory -Force (Split-Path $KeyFile) | Out-Null
    ($key | ConvertTo-Json) | Set-Content -Encoding utf8 $KeyFile
    Write-Host "private key written to $KeyFile"
    Write-Host ""
    Write-Host "PUBLIC modulus - paste into PUB_N_HEX in EHLFG/core/Crypto.lua:"
    Write-Host $key.n
    exit 0
}

# ---- sign / clear ----------------------------------------------------------
if (-not (Test-Path $KeyFile)) { throw "no key file at $KeyFile - run: .\motd-tool.ps1 keygen" }
$key = Get-Content $KeyFile -Raw | ConvertFrom-Json

if ($Command -eq "clear") { $Text = "" }
$Text = ($Text -replace "[~|]", "").Trim()   # protocol delimiters are forbidden in text
$textBytes = [Text.Encoding]::UTF8.GetBytes($Text)
if ($textBytes.Length -gt $MAX_TEXT_BYTES) {
    throw "text is $($textBytes.Length) bytes; max is $MAX_TEXT_BYTES (channel messages cap at 250 bytes total)"
}
if ($Command -eq "sign" -and $Text -eq "") { throw "empty text - to clear the banner use: .\motd-tool.ps1 clear" }

$issued = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$expiry = $issued + [long]$Days * 86400

# EMSA-PKCS1-v1_5 style padding: 01 FF..FF 00 || SHA256("EHLFG-MOTD2|issued|expiry|text")
$msg = "EHLFG-MOTD2|$issued|$expiry|$Text"
$sha = [System.Security.Cryptography.SHA256]::Create()
$hash = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($msg))
$em = New-Object byte[] $KEY_BYTES
$em[0] = 0x01
for ($i = 1; $i -lt $KEY_BYTES - 33; $i++) { $em[$i] = 0xFF }
$em[$KEY_BYTES - 33] = 0x00
[Array]::Copy($hash, 0, $em, $KEY_BYTES - 32, 32)

$N = BigInt-FromBE (Hex-ToBytes $key.n)
$D = BigInt-FromBE (Hex-ToBytes $key.d)
$E = BigInt-FromBE (Hex-ToBytes $key.e)
$M = BigInt-FromBE $em
$S = [System.Numerics.BigInteger]::ModPow($M, $D, $N)

# self-verify with the public exponent before handing it out
$back = [System.Numerics.BigInteger]::ModPow($S, $E, $N)
if ($back -ne $M) { throw "internal self-verification failed - key file corrupt?" }

$sigB64 = [Convert]::ToBase64String((BigInt-ToBE $S $KEY_BYTES))
$blob = "$issued~$expiry~$sigB64~$Text"

# envelope estimate: "EHLFG1~MOTD2~<seq>~<version>~" = ~27 bytes with headroom
$wire = 27 + [Text.Encoding]::UTF8.GetBytes($blob).Length
if ($wire -gt 250) { throw "message would be $wire bytes on the wire (max 250) - shorten the text" }

$cmd = "/ehlfg motd $blob"
Write-Host ""
if ($Text -eq "") {
    Write-Host "signed CLEAR (empty message, valid $Days days). Paste in-game from ANY character:"
} else {
    Write-Host "signed OK (valid $Days days, wire size $wire bytes). Paste in-game from ANY character:"
}
Write-Host ""
Write-Host $cmd
try {
    Set-Clipboard -Value $cmd
    Write-Host ""
    Write-Host "(copied to clipboard)"
} catch {}
