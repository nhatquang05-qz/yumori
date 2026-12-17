# Yumori

Android-first, offline-first, portrait 9:16 isometric 2.5D game built with **Godot 4** and **GDScript**.

## Tech Stack 

- **Engine**: Godot 4.4 (GL Compatibility Renderer)
- **Language**: GDScript (statically typed)
- **Target Platform**: Android-first (Portrait 9:16, base viewport `720×1280`, `canvas_items` + `expand`)
- **Perspective**: Isometric 2.5D
- **Persistence**: Offline-first local JSON storage in `user://` with versioned save migration

## Project Structure

```text
yumori/
├── assets/          # Art, fonts, audio, branding (populated in future phases)
├── scenes/          # Boot, World, Characters, Buildings, UI scenes
├── scripts/         # Core, Managers (Autoloads), Systems, Entities, Utils
├── resources/       # Shared Godot resources (AudioBusLayout, themes, etc.)
├── data/            # Static data definitions
├── shaders/         # Custom shaders
├── tests/           # Automated foundation & verification scripts
├── docs/            # Project context and progress tracking
└── project.godot
```

## Core Autoload Architecture

Registered in initialization order in `project.godot`:

1. `EventBus` (`scripts/core/event_bus.gd`) — Decoupled signal bus for infrastructure and lifecycle events.
2. `SaveManager` (`scripts/managers/save_manager.gd`) — Local `user://` persistence with atomic-style write, `.bak` fallback, and sequential save version migration.
3. `AudioManager` (`scripts/managers/audio_manager.gd`) — Master/BGM/SFX bus control with a pre-allocated SFX player pool.
4. `SceneManager` (`scripts/managers/scene_manager.gd`) — Centralized scene loading and transition guard.
5. `GameManager` (`scripts/managers/game_manager.gd`) — Application boot coordination, pause state, and Android lifecycle handling (`PAUSE`, `RESUME`, `FOCUS`, `GO_BACK`).

## Running the Project

1. Open `project.godot` in **Godot 4.4+**.
2. Press **F5** (or Play) — the project boots through `res://scenes/boot/boot.tscn`, initializes core managers, and transitions to `res://scenes/world/main.tscn`.

## Running Foundation Verification

```powershell
Godot_v4.4.1-stable_win64_console.exe --headless --path . --script res://tests/test_foundation.gd
```

## Documentation

- [Project Context](docs/PROJECT_CONTEXT.md)
- [Progress Log](docs/PROGRESS.md)
