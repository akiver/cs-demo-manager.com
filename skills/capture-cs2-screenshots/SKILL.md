---
name: capture-cs2-screenshots
description: Captures screenshots of the panels the CS:DM plugin draws in CS2 (playback bar, pressed keys, speed, voice indicator) for the documentation, by driving a demo playback from the CLI and reading the game window. Use this when a docs page needs a new or updated image of the CS2 demo playback UI, for example after a panel or a convar was added or changed in the plugin. Windows only.
---

## Goal

Produce cropped PNGs of the in-game panels under `static/img/documentation/`, taken from a real demo playback, without
clicking or typing in the game.

## How it works

- The `watch` command of the CS:DM CLI starts CS2 on a demo and runs console commands at given ticks (`--exec`). The
  commands spectate a player, then show, move and resize the panels.
- An `echo capture_<name>` command does nothing in the game, but the plugin logs `Executed: echo capture_<name>` in
  `csdm.log` when the playback reaches its tick.
- [`scripts/capture-on-markers.ps1`](scripts/capture-on-markers.ps1) watches that log and saves the game window as
  `<name>.png` when a marker shows up. It reads the window with `PrintWindow`, so the panels are in the picture even
  when another window covers the game.
- [`scripts/crop.ps1`](scripts/crop.ps1) cuts the panel out of the capture.

## Requirements

- Windows, with Steam running and CS2 installed.
- A checkout of [akiver/cs-demo-manager](https://github.com/akiver/cs-demo-manager), usually next to this repository.
  Read the "Testing a change" section of its `cs2-server-plugin/AGENTS.md` first, it documents `watch` and `--exec`.
- The CLI built in that checkout: `vp run dev:cli` writes `out/cli.js`.
- The plugin build to document in `static/cs2/` of that checkout.
- A CS2 demo, a file that starts with `PBDEMS2`. The kills on the timelines and on the speed graph only show for a
  demo analyzed in the app. Ask the user for one, or ask before analyzing one with `csdm analyze`, since that adds
  the match to their database.

## Steps

### 1. Prepare

- Run `tasklist | grep -i cs2.exe`. When CS2 is already running, ask the user before going on: `watch` sends the demo
  into the running game and the `quit` at the end closes it.
- Copy `game/csgo/cfg/csdm_settings.json` of the CS2 folder somewhere safe. The plugin saves every convar change to
  that file, so the run overwrites the panel positions and visibility the user had.
- Check which plugin the game will load. The server daemon installs the binaries of the checkout it was started from
  (`~/.csdm-dev/daemon.json` has its PID), and a locally built `server.dll` is gone if someone discarded it with git.
  An older plugin runs convars it doesn't know without any error, and the captures then show the old panels.

### 2. Plan the commands

The convars are listed in [`docs/02-guides/cs2-console-commands.md`](../../docs/02-guides/cs2-console-commands.md).
Put each command on its own tick, in this order:

1. Start a few ticks before the scene with `--tick`.
2. Set `csdm_overlay_scale` to 1080 divided by the height of the game window, 1.4 for a 1024x768 window. The panels
   are sized for 1080p, and this draws them at the size they have in the other images of the docs.
3. Spectate a player with `csdm_lock_player <SteamID64>`.
4. Hide the panels that aren't the subject, then move the one that is with its `csdm_*_pos` convar and show it. Keep
   it away from the screen edges, the radar (top left), the scoreboard (top center), the kill feed (top right) and the
   weapon (bottom right), and capture one panel at a time so they don't overlap.
5. Add an `echo capture_<name>` marker. The capture lands a few ticks after the marker, so leave at least 30 ticks
   before the next command that changes what is on screen. A few markers a second apart give several frames to choose
   from.
6. End with `quit`. The convars you changed go back to their values when the settings file is restored in the last
   step.

A command only runs while the demo plays, so a tick past the end of the demo never runs and the game stays open.

### 3. Run

Start the capture script in the background first, then the playback, from the app checkout:

```sh
powershell -NoProfile -ExecutionPolicy Bypass -File <this repository>/skills/capture-cs2-screenshots/scripts/capture-on-markers.ps1 \
  -LogPath "<CS2 folder>/game/bin/win64/csdm.log" -OutputFolder "<temporary folder>" keys speed graph
```

```sh
node out/cli.js watch "<demo.dem>" --tick 20100 \
  --exec "20106:csdm_overlay_scale 1.4" \
  --exec "20108:csdm_speed_overlay 0" \
  --exec "20120:csdm_lock_player 76561198000000000" \
  --exec "20130:csdm_buttons_overlay_pos 0.68 0.25" \
  --exec "20132:csdm_buttons_overlay 1" \
  --exec "20200:echo capture_keys" \
  --exec "20240:csdm_buttons_overlay 0" \
  --exec "20242:csdm_speed_overlay_pos 0.42 0.36" \
  --exec "20244:csdm_speed_overlay 1" \
  --exec "20300:echo capture_speed" \
  --exec "20340:csdm_speed_overlay_graph 1" \
  --exec "20560:echo capture_graph" \
  --exec "20600:csdm_info" \
  --exec "20640:quit"
```

`watch` returns when the game closes. Keep the captures in a temporary folder outside this repository, they are full
screenshots of the game.

### 4. Check

- Read `csdm.log`. Every command has an `Executing:` line, and `csdm_info` prints the state of each panel. A panel
  missing from that output means the game loaded another plugin build.
- Look at every capture. Run again with other ticks or positions when a panel is cut, overlapped or shows nothing of
  interest.

### 5. Crop

```sh
powershell -NoProfile -ExecutionPolicy Bypass -File skills/capture-cs2-screenshots/scripts/crop.ps1 \
  -Source "<temporary folder>/keys.png" -Destination static/img/documentation/guides/cs2-demo-playback-ui/buttons-overlay.png \
  -X 254 -Y 67 -Width 500 -Height 250
```

Leave 40 to 50 pixels of the game around the panel, like the other images of the page, and look at the result. Name
the file in kebab case after what it shows and reference it from the page as
`/img/documentation/guides/<page>/<name>.png`.

### 6. Clean up

- Copy the saved `csdm_settings.json` back once the game is closed, the plugin writes it one last time on exit.
- If you built the plugin for the run, put the binaries of the app checkout back as you found them.
- Delete the full captures.

## What this can't capture

The menus that open with a click (settings, players, voices, cameras, go to) have no console command, so ask the user
for those images. The capture script uses Win32, so it doesn't run on Linux or macOS.
