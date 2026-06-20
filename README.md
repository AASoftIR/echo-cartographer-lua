# Echo Cartographer

A tiny but polished roguelite stealth maze game made with **Lua + LÖVE**.

You are a lost cartographer drone inside a living maze. The maze is dark, so you press **Space** to send echo waves that reveal walls, memory shards, exits, and enemies. The twist: every echo also attracts the hunters. Collect every shard, unlock the violet exit gate, and survive 3 layers.

## Why this project is useful

This is not just a toy. It is a compact learning project for real game-dev ideas:

- procedural maze generation
- collision detection
- entity AI
- fog of war / exploration
- particles
- generated sound effects
- game states: menu, play, pause, death, win
- UI bars and scoring
- no external assets or libraries

## Controls

| Key | Action |
|---|---|
| WASD / Arrow keys | Move |
| Space | Send echo wave |
| R | Rewind position when charged |
| M | Mute/unmute |
| Esc | Pause/resume |
| Enter | Start/restart |

## Windows setup

### 1. Install LÖVE

Download LÖVE from the official site:

https://love2d.org/

Use the 64-bit Windows installer.

### 2. Run the project

Option A, easiest:

1. Open this project folder.
2. Double-click `run.bat`.

Option B, terminal:

```powershell
cd path\to\echo-cartographer-lua
love .
```

If `love` is not recognized, use the full path, usually:

```powershell
"C:\Program Files\LOVE\love.exe" .
```

## Project structure

```text
echo-cartographer-lua/
  main.lua       # all game code
  conf.lua       # LÖVE window/settings
  run.bat        # Windows launcher
  .gitignore     # clean GitHub repo rules
  README.md      # setup + docs
  LICENSE        # MIT license
```

## Make a .love file

Inside the project folder, run this in PowerShell:

```powershell
Compress-Archive -Path main.lua,conf.lua,README.md,LICENSE -DestinationPath EchoCartographer.zip -Force
Rename-Item EchoCartographer.zip EchoCartographer.love -Force
```

Then run:

```powershell
"C:\Program Files\LOVE\love.exe" EchoCartographer.love
```

## Ideas to extend it

- Add new enemy types: blind hunter, wall-crawler, mimic shard.
- Add upgrades after each level: quiet echo, faster rewind, extra health.
- Add a level editor mode.
- Add a save/high-score file with `love.filesystem`.
- Add shader effects for the echo waves.
- Add a minimap that only shows discovered cells.

## License

MIT. Use it, remix it, publish it, and put it on GitHub.
