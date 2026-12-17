# Yumori — Project Context

## Technical Pillars

| Dimension | Decision |
| --- | --- |
| Engine | Godot 4.4 |
| Language | GDScript (typed) |
| Renderer | `gl_compatibility` (Desktop & Mobile) |
| Platform Priority | Android-first |
| Orientation | Portrait (`window/handheld/orientation=1`) |
| Base Resolution | `720×1280` (9:16), preview window `360×640` |
| Stretch Policy | `mode="canvas_items"`, `aspect="expand"` (adapts cleanly across 9:16, 19.5:9, 20:9, and wider/taller Android screens without distortion) |
| Perspective | Isometric 2.5D (`WorldRoot` uses `y_sort_enabled = true`) |
| Connectivity | Offline-first (`user://saves/save_data.json`) |
| Texture Compression | `import_etc2_astc=true` for Android VRAM efficiency |

## Boot & Scene Flow

```text
project.godot (run/main_scene)
  └─> res://scenes/boot/boot.tscn (Boot)
        ├─> GameManager.initialize_app()
        │     ├─> SaveManager.load_game() (with version migration & backup recovery)
        │     └─> AudioManager.apply_settings(audio_settings)
        └─> SceneManager.change_scene_deferred("res://scenes/world/main.tscn")
              └─> Main (Node2D)
                    ├─ WorldRoot (Node2D, y_sort_enabled = true)
                    ├─ CameraRig (Node2D) -> Camera2D
                    └─ UILayer (CanvasLayer)
```

## Save System & Versioning Strategy

- **Primary path**: `user://saves/save_data.json`
- **Backup path**: `user://saves/save_data.bak`
- **Temp write path**: `user://saves/save_data.tmp`
- **Write safety**: Data is written to `.tmp`, flushed, the previous save is rotated to `.bak`, and `.tmp` is renamed into place. If the primary save is corrupted, `SaveManager` automatically falls back to `.bak`.
- **Schema (`CURRENT_SAVE_VERSION = 1`)**:
  - `meta`: `save_version`, `created_at_unix`, `updated_at_unix`, `app_version`
  - `settings.audio`: bus volumes and mute states
  - `state`: empty dictionary container reserved for future gameplay phases
- **Migration**: `SaveManager.migrate_save_data()` upgrades older versions sequentially (`v0 -> v1 -> ... -> CURRENT_SAVE_VERSION`) via `_migrate_step()` and emits `EventBus.save_migrated(from_version, to_version)`. Future versions newer than the client are preserved without destructive downgrade.

## Engineering Guardrails

- Modular, decoupled architecture via `EventBus` and dedicated managers.
- Mobile performance first: pre-allocated SFX pool, Compatibility renderer, no unnecessary dependencies or plugins.
- Strict phase discipline: no unapproved gameplay parameters, no placeholder artwork/SVGs, and no premature UI implementation.
