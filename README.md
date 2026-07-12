# EHLFG — EbonHold Looking For Group

Community group finder for the [Project Ebonhold](https://project-ebonhold.com) private
server (WoW 3.3.5a): raids with Torment tiers ("ICC 25 NM HC5"), dungeons, Ash Board
missions and custom groups — content the built-in LFG tool can't handle.

## Features

- **Search tab**: live list of groups hosted by other EHLFG users, with role /
  tier filters and content categories (Raid / Ash Board / Other)
- **Create a group tab**: publish your group (content, size, mode, Torment tier,
  roles needed, minimum HP, note). Your listing is broadcast to other EHLFG users
  on a hidden sync channel — zero chat spam
- **Announce button**: ONE readable message to World/Guild, only when you click it,
  with a 60-second cooldown. Users without the addon can read it; users with the
  addon see your group in their browser automatically
- **World Chat tab**: group-search messages (LFM/LFG/...) from the world channel,
  one line per player, click to whisper
- **Minimap button**: click to open
- Update notice when a newer version is detected on the network

## Install

1. Download the latest release zip
2. Extract the `EHLFG` folder into `Interface\AddOns\`
3. Restart the game client (a running client does not detect new addons)

## Commands

`/ehlfg` opens the browser. Also: `test` (transport panel), `status`, `ping`,
`join`, `debug`, `locale <code>`.

## For developers

See [README-DEV.md](README-DEV.md). Protocol and roadmap: `EHLFG_PLAN.md` in the
author's workspace; the wire protocol is documented in `core/Transport.lua` and
`core/Listings.lua`.
