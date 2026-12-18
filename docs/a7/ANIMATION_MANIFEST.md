# YUMORI — PHASE A7.4 UNIFIED GUEST ANIMATION MANIFEST

## 1. Architecture Overview

Phase A7.4 consolidates all 20 guest species × 10 required animations into a **single source of truth** with process-wide cached `Texture2D` and `SpriteFrames` resources:

- **Manifest Data:** [guest_animation_manifest.json](file:///d:/Project/yumori/data/guest_animation_manifest.json)
- **Runtime Loader & Shared Cache:** [guest_animation_manifest.gd](file:///d:/Project/yumori/scripts/systems/guest_animation_manifest.gd) (`class_name GuestAnimationManifest`)
- **Primary Consumers:**
  - [hybrid_animal_3d.gd](file:///d:/Project/yumori/scripts/hybrid_3d/hybrid_animal_3d.gd) — loads shared `SpriteFrames`, scale, pivot margin, baked-ripple/shadow flags, and ticket handover frame directly from `GuestAnimationManifest`.
  - [guest_spawner_3d.gd](file:///d:/Project/yumori/scripts/living_artwork/guest_spawner_3d.gd) — resolves the official 20-species roster from `GuestAnimationManifest.get_all_species_ids()`.
  - [concept_slice.gd](file:///d:/Project/yumori/scripts/a2/concept_slice.gd) — reads per-species Bamboo Tub anchor offsets via `GuestAnimationManifest.get_tub_offset(species_id)`.
  - [animation_inspector.gd](file:///d:/Project/yumori/tools/animation_inspector/animation_inspector.gd) — inspects all 20 species × 10 actions + live service alignment directly from `GuestAnimationManifest`.

## 2. Manifest Schema

```json
{
  "schema_version": "a7.1",
  "art_direction": "Concept A2 — Cozy Japanese Hand-painted Watercolor",
  "sheet_defaults": {
    "frame_width": 256,
    "frame_height": 256,
    "frame_count": 4,
    "foot_margin_px": 15,
    "pivot": [0.5, 0.9414]
  },
  "actions": {
    "idle":    { "fps": 4.0, "loop": true  },
    "walk":    { "fps": 6.5, "loop": true  },
    "sit":     { "fps": 3.5, "loop": true  },
    "bath":    { "fps": 4.0, "loop": true  },
    "eat":     { "fps": 4.5, "loop": true  },
    "drink":   { "fps": 4.0, "loop": true  },
    "sleep":   { "fps": 3.0, "loop": true  },
    "massage": { "fps": 4.0, "loop": true  },
    "receive": { "fps": 5.0, "loop": false, "ticket_handover_frame": 2 },
    "happy":   { "fps": 5.5, "loop": false }
  },
  "species_order": ["capybara", "... (20 total) ...", "lop_rabbit"],
  "species": {
    "<species_id>": {
      "species_id": "capybara",
      "species_label": "Capybara",
      "display_name": "Yumori-san",
      "rarity": "rare",
      "phase": "A1",
      "render_scale": 1.08,
      "facing_right": true,
      "foot_margin_px": 15,
      "has_baked_bath_ripple": false,
      "has_baked_happy_shadow": false,
      "service_anchors": {
        "bamboo_tub": [0.0, 0.80, 0.02],
        "main_onsen": [0.0, 0.0, 0.0],
        "ramen_seat": [0.0, 0.0, 0.0],
        "tea_seat":   [0.0, 0.095, 0.0],
        "ryokan_sleep": [0.0, 0.0, 0.0],
        "massage_mat":  [0.0, 0.0, 0.0],
        "reception_counter": [0.0, 0.0, 0.0],
        "souvenir_counter":  [0.0, 0.0, 0.0]
      },
      "animations": {
        "<action>": {
          "texture_path": "res://assets/concept_a/animals/chr_<species_id>_<action>.png",
          "frame_width": 256,
          "frame_height": 256,
          "frame_count": 4,
          "fps": 4.0,
          "loop": true,
          "foot_margin_px": 15,
          "pivot": [0.5, 0.9414],
          "events": { "ticket_handover_frame": 2 }
        }
      }
    }
  }
}
```

## 3. Shared Resource Cache Semantics

- `GuestAnimationManifest.get_or_build_sprite_frames(species_id)` builds a single `SpriteFrames` instance per `species_id` (slicing 4 `AtlasTexture` frames per action from cached `Texture2D` sheets) and returns the **exact same `SpriteFrames` reference** to every guest of that species.
- Verified in `test_a7_guest_animation_qa.gd`:
  - Two spawned `capybara` instances share `sp1.sprite_frames == sp2.sprite_frames` (strict object identity).
  - Across all 20 species + 30+ spawned guests in LOW/NORMAL/HIGH stress runs: `cached_sprite_frames = 20`, `cache_builds = 20`, `cache_hits = 76` (zero redundant builds).
- One-shot animations (`receive`, `happy`) use `loop = false`, explicit `ticket_handover_frame = 2` on `receive`, and guarded safety cleanup in `HybridAnimal3D._exit_tree()` (`cancel_one_shot()`).
