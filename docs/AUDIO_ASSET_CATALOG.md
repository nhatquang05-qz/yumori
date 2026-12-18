# Yumori — Audio Asset Catalog (Phase 4.4)

`AudioManager` (`res://scripts/managers/audio_manager.gd`) loads all track & SFX definitions from `res://data/audio_catalog.json` and resolves `.ogg` or `.wav` automatically.

- **Audio Buses (`res://resources/default_bus_layout.tres`):** `Master`, `Music`, `Ambience`, `SFX`, `UI` (legacy `"BGM"` alias routes to `"Music"`).
- **Silent-Safe Mode:** Any missing file below is cached as missing once and skipped silently without error spam, placeholder beeps, or unlicensed audio.
- **Spatial Audio (`WorldSpatialAudio3D`):** Uses `AudioListener3D` on the isometric camera focal plane with `max_concurrent_sources = 4`, `1.0 m` hysteresis, `220 ms` voice fade (releasing evicted slots before activating new slots), and real A2 scene node anchors.

## Integrated Audio Assets (D2.6 — 34 / 34 Supplied & Verified)

All 11 Ogg Vorbis loops (`loop=true`) and 23 WAV PCM one-shots (`loop=false`) from `Yumori-D2-Audio` are SHA-256 verified and imported under `res://assets/audio/`:

### 1. Background Music (`assets/audio/music/`, Bus: `Music`, Loop: Yes)
- `res://assets/audio/music/bgm_onsen_day.ogg` (`day`) — Active daytime loop (`WorldSpatialAudio3D._sync_time_phase`)
- `res://assets/audio/music/bgm_onsen_night.ogg` (`night`) — Active `DUSK`/`NIGHT` loop (`1.5 s` crossfade)
- `res://assets/audio/music/bgm_menu_cozy.ogg` (`menu`) — Imported & cataloged; **currently unused** because F5 boots directly into `scenes/a2/concept_a_slice.tscn` with no separate title/menu screen.

### 2. Spatial Environment Ambience (`assets/audio/ambience/`, Bus: `Ambience`, Loop: Yes)
- `res://assets/audio/ambience/amb_stream_waterfall.ogg` (`amb_stream`) — Anchored at `Vegetation/WaterfallRocksCollision`
- `res://assets/audio/ambience/amb_onsen_water.ogg` (`amb_onsen`) — Anchored at `Buildings/MainOnsenPool3D`
- `res://assets/audio/ambience/amb_day_birds.ogg` (`amb_birds_day`, day-only) — Anchored at landmark vegetation
- `res://assets/audio/ambience/amb_night_crickets.ogg` (`amb_night_env`, night-only) — Anchored at `Buildings/KoiPond_A2`

### 3. Spatial Service Ambience (`assets/audio/services/`, Bus: `Ambience`, Loop: Yes)
- `res://assets/audio/services/svc_tea_kettle.ogg` (`svc_tea_house`) — Anchored at `Buildings/WalkableTeaPavilion3D`
- `res://assets/audio/services/svc_ramen_simmer.ogg` (`svc_food_stall`) — Anchored at `Buildings/WalkableRamenKitchen3D`
- `res://assets/audio/services/svc_watermill_wheel.ogg` (`svc_watermill`) — Anchored at `Buildings/Watermill_A1` (ambient only, no revenue)
- `res://assets/audio/services/svc_wind_chime.ogg` (`svc_chime`) — Anchored at `Buildings/ReceptionBooth3D`

### 4. UI SFX (`assets/audio/ui/`, Bus: `UI`, One-shot)
- `res://assets/audio/ui/ui_wood_click.wav` (`ui_click`) — Valid UI taps & throttled soft hold-upgrade tick (`-5 dB`, `<= 1 / 250 ms`)
- `res://assets/audio/ui/ui_panel_open.wav` (`ui_modal_open`) — Real modal / facility card open transitions
- `res://assets/audio/ui/ui_panel_close.wav` (`ui_modal_close`) — Real modal / facility card close transitions

### 5. Gameplay & Service SFX (`assets/audio/gameplay/`, Bus: `SFX`, One-shot)
- `res://assets/audio/gameplay/sfx_coins_earn.wav` (`sfx_coins_earn`) — Service revenue payout (`150 ms` burst coalescing)
- `res://assets/audio/gameplay/sfx_hearts_earn.wav` (`sfx_hearts_earn`) — Positive hearts payout on `service_paid_at` (staggered `~100 ms` after coins)
- `res://assets/audio/gameplay/sfx_building_upgrade.wav` (`sfx_upgrade`) — Single-tap confirmed building upgrade
- `res://assets/audio/gameplay/sfx_zone_unlock.wav` (`sfx_zone_unlock`) — Zone unlock confirmation
- `res://assets/audio/gameplay/sfx_quest_complete.wav` (`sfx_quest_complete`) — Quest/achievement completion
- `res://assets/audio/gameplay/sfx_animal_discover.wav` (`sfx_animal_discover`) — New guest species discovery
- `res://assets/audio/gameplay/sfx_decor_place.wav` (`sfx_decor_place`) — Confirmed decor placement (`DecorManager`)
- `res://assets/audio/gameplay/sfx_decor_recall.wav` (`sfx_decor_recall`) — Confirmed decor recall (`DecorManager`)
- `res://assets/audio/gameplay/sfx_tea_pour.wav` (`sfx_tea_pour`) — OFF→ON kettle pour transition (`WalkableTeaPavilion3D` & `tea_house_2`)
- `res://assets/audio/gameplay/sfx_bath_splash.wav` (`sfx_bath_splash`) — Guest water entry (`MainOnsenPool3D`, private tubs, `main_onsen_2`, deduped per visit)
- `res://assets/audio/gameplay/sfx_massage_cloth.wav` (`sfx_massage_cloth`) — Massage `towel` step start (`massage_house` 1–2, deduped per visit)

### 6. Surface Footsteps (`assets/audio/footsteps/`, Bus: `SFX`, One-shot, registered under `gameplay`)
- `step_wood_01..03` (`assets/audio/footsteps/step_wood_01..03.wav`) — Bridges & wooden verandas
- `step_stone_01..03` (`assets/audio/footsteps/step_stone_01..03.wav`) — Stone walkways & plazas
- `step_grass_01..03` (`assets/audio/footsteps/step_grass_01..03.wav`) — Playable meadow grass
- Triggered on walk ground-contact frames (`F0`/`F2`) strictly when XZ moved (`260 ms` per-actor, `85 ms` global cooldown, max 2 closest actors, non-repeating `01..03`).
