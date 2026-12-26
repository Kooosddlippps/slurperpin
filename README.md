# Slurperpin

Slurperpin is a 2D-first pathfinding game prototype. Players study each maze, enter a route, then watch the plan play back on its own.

## Project layout

- `game/` — game code and scenes
- `assets/` — source art, audio, fonts, and other game assets
- `docs/` — design notes and development documentation
- `build/` — local packaged builds (ignored by Git)

The project uses Godot 4. Open this folder as a Godot project to run it. The first desktop export target is Windows; macOS and Linux can be added when needed.

## Starter build

The main menu contains Start Game, Continue when a campaign save exists, Settings, and Exit to Desktop. Arrow Up/Down and the bound Move Up/Down keys move menu focus; Enter or Space activates the focused option. Levels 1–5 are hand-made: Behind You, Toll Road, Two Keys, Leave It Alone, and No Going Back. They introduce permanent lettered gates, seesaw gates, and cracked floor; levels 6–50 retain their generated layouts. Their shortest routes are calculated across position and puzzle state, including Interact inputs, and their scores and ratings start fresh. Each level previews the pathfinding space, gives the player time to queue movement, then plays the plan back automatically. Failed plans are recorded and loop into another attempt. A completed level records planning time, input count, route efficiency, attempts, and a multiplicative score; the result screen includes local top-five scores and thumbs-up/down level feedback. The player can redo the level or continue. Escape opens an in-level menu with Continue, Settings, Exit to Main Menu, and Exit to Desktop and pauses the level. P freezes or resumes the level without showing a menu. Settings → Keybinds can rebind Pause, each movement direction, Run, and Interact; arrows remain available for movement.

## Windows build

Open the project in Godot and choose **Project → Export → Windows Desktop**. The export preset writes `build/Slurperpin.exe` with the game data embedded.

## Development

Keep source files and reusable assets in the folders above. Generated files and local builds should stay out of version control.
