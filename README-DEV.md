# EHLFG — Entorno de desarrollo

## Estructura

```
D:\code\EHLFG\           <- repo git
  EHLFG\                 <- el addon (esta carpeta va en el zip de release)
    EHLFG.toc
    core\  locales\  ui\
  .luacheckrc  .vscode\  tools\
```

El juego carga el addon vía **junction**:
`D:\EbonHoldWow\Game\Interface\AddOns\EHLFG -> D:\code\EHLFG\EHLFG`
(editas en el repo, el juego lo ve al instante; recrear con:
`New-Item -ItemType Junction -Path <AddOns>\EHLFG -Target D:\code\EHLFG\EHLFG`)

## Ciclo de iteración

1. Edita en VS Code (abre la carpeta `D:\code\EHLFG`)
2. En el juego: `/reload` (crea un macro con `/reload` y ponlo en la barra, o
   keybind). Juego en modo ventana, editor al lado.
3. Errores Lua: `/console scriptErrors 1` (+ BugSack si está instalado)

## Herramientas in-game

| Comando | Qué hace |
|---------|----------|
| `/framestack` | inspector de frames bajo el cursor (nombres + niveles) |
| `/script EHLFGBrowserFrame:SetWidth(700)` | ajuste de layout EN VIVO sin reload — tunea y luego codifica el valor |
| `/ehlfg test` | panel de transporte (canal/tráfico/ping) |
| `/ehlfg debug` | log verboso de cada mensaje enviado/recibido |
| WowLua (addon) | consola/editor Lua in-game para probar snippets de UI en vivo |

## Lint

```
tools\luacheck.exe EHLFG --config .luacheckrc
```
Cero warnings antes de commitear. Si usas una API de WoW nueva, agrégala a
`read_globals` en `.luacheckrc` (y a `.vscode/settings.json`).

## Convenciones

- Lua 5.1 estricto (nada de goto, //, etc.)
- TODA cadena visible pasa por `EHLFG.L["KEY"]` (master: `locales/enUS.lua`)
- Textos que viajan por red: SIEMPRE en inglés
- Delimitador del protocolo: `~` — NUNCA `|` (SendChatMessage lo rechaza);
  sanitizar todo texto de usuario antes de serializar
- Versionado: subir `EHLFG.VERSION` (Core.lua) **y** `## Version` (toc) juntos;
  el envelope difunde la versión (aviso de update automático en la red)

## Mensaje de comunidad firmado (MOTD)

El banner de comunidad se autentica con **firma RSA-768 + SHA-256**, no con el
nombre del personaje: el addon solo lleva la llave PÚBLICA
(`EHLFG/core/Crypto.lua`) y verifica cada mensaje antes de mostrarlo. Un addon
reempaquetado no puede falsificar mensajes que acepten las instalaciones
legítimas. Se puede publicar desde CUALQUIER personaje.

Flujo (fuera del juego, PowerShell):

```
tools\motd-tool.ps1 sign "Texto de hasta 70 bytes"   # -Days N (default 14)
tools\motd-tool.ps1 clear                            # borra el banner en la red
```

Pega el comando `/ehlfg motd <blob>` que imprime (queda en el portapapeles).

- La llave privada vive en `keys\motd_private.json` — **gitignorada, NUNCA
  commitear, hacer backup**. Si se pierde hay que regenerar (`keygen -Force`) y
  publicar update del addon con la nueva llave pública.
- Anti-replay: cada mensaje lleva `issued` (los clientes ignoran mensajes más
  viejos que el último aceptado) y `expiry` (caducidad automática; limita el
  replay contra instalaciones nuevas).
- Formato de red (`MOTD2`): `issued~expiry~firmaB64~texto`; la firma cubre
  `EHLFG-MOTD2|issued|expiry|texto`.
- Tests offline (Lua 5.1 standalone + stubs de WoW), desde la raíz del repo:
  `tools\lua\lua5.1.exe tests\test_crypto.lua` y `...\test_community.lua`

## Release (GitHub)

1. Sube versión en Core.lua + toc, commit
2. Zip con la carpeta `EHLFG/` en la RAÍZ del zip (requisito de WowUp):
   `Compress-Archive -Path EHLFG -DestinationPath EHLFG-vX.Y.Z.zip`
3. Tag + release en GitHub con el zip adjunto
4. Actualiza `EHLFG.UPDATE_URL` en Core.lua si cambia el repo

## Referencia API 3.3.5

- FrameXML real del cliente: extraído de patch-I (workspace del autor)
- https://github.com/Gethe/wow-ui-source (tag 3.3.5)
- Wowpedia archivada para firmas de la época — la doc moderna de retail MIENTE
  para 3.3.5 (no C_*, UnitAura por índice, etc.)
