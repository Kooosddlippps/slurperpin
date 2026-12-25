# Slurperpin

Slurperpin is a one-level, 2D-first game prototype. The level runs and completes on its own; no player input is required.

## Project layout

- `game/` — game code and scenes
- `assets/` — source art, audio, fonts, and other game assets
- `docs/` — design notes and development documentation
- `build/` — local packaged builds (ignored by Git)

The project uses Godot 4. Open this folder as a Godot project to run it. The first desktop export target is Windows; macOS and Linux can be added when needed.

## Starter build

The level moves from start to finish automatically, then holds on a completion state. The menu can start a new run, resume saved progress, change fullscreen mode, or exit. Press Escape during the level to return to the menu.

## Windows build

Open the project in Godot and choose **Project → Export → Windows Desktop**. The export preset writes `build/Slurperpin.exe` with the game data embedded.

## Development

Keep source files and reusable assets in the folders above. Generated files and local builds should stay out of version control.
