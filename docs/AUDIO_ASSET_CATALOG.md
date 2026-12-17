# Yumori — Audio Asset Catalog (Phase 4.4)

`AudioManager` (`res://scripts/managers/audio_manager.gd`) loads all track & SFX definitions from `res://data/audio_catalog.json` and resolves `.ogg` or `.wav` automatically.

- **Audio Buses (`res://resources/default_bus_layout.tres`):** `Master`, `Music`, `Ambience`, `SFX`, `UI` (legacy `"BGM"` alias routes to `"Music"`).
- **Silent-Safe Mode:** Any missing file below is cached as missing once and skipped silently without error spam, placeholder beeps, or unlicensed audio.
- **Spatial Audio (`WorldSpatialAudio3D`):** Uses `AudioListener3D` on the isometric camera focal plane with `max_concurrent_sources = 4` and distance-based attenuation.

## Audio Files Pending Supply (Missing Assets)

Drop `.ogg` (preferred for Music/Ambience) or `.wav` (preferred for crisp UI/SFX) at the exact paths below — no code changes required:

### 1. Background Music (`assets/audio/music/`, Bus: `Music`, Loop: Yes)
- `res://assets/audio/music/bgm_onsen_day.ogg` (or `.wav`) — Warm daytime Japanese cozy acoustic/koto/flute loop
- `res://assets/audio/music/bgm_onsen_night.ogg` (or `.wav`) — Calm nighttime shamisen/music-box/soft pads loop
- `res://assets/audio/music/bgm_menu_cozy.ogg` (or `.wav`) — Gentle title/menu loop

### 2. Spatial Environment Ambience (`assets/audio/ambience/`, Bus: `Ambience`, Loop: Yes)
- `res://assets/audio/ambience/amb_stream_waterfall.ogg` — Flowing mountain river & waterfall
- `res://assets/audio/ambience/amb_onsen_water.ogg` — Soft hot spring water lapping & gentle steam
- `res://assets/audio/ambience/amb_day_birds.ogg` — Daytime mountain birdsong & soft breeze
- `res://assets/audio/ambience/amb_night_crickets.ogg` — Nighttime crickets & tranquil mountain air

### 3. Spatial Service Ambience (`assets/audio/services/`, Bus: `Ambience`, Loop: Yes)
- `res://assets/audio/services/svc_tea_kettle.ogg` — Soft tea kettle simmer & bamboo pour (Tea House)
- `res://assets/audio/services/svc_ramen_simmer.ogg` — Warm kitchen broth simmer (Food Stall)
- `res://assets/audio/services/svc_watermill_wheel.ogg` — Wooden waterwheel turning in water (Watermill NW)
- `res://assets/audio/services/svc_wind_chime.ogg` — Delicate glass Furin wind chime

### 4. UI SFX (`assets/audio/ui/`, Bus: `UI`, One-shot)
- `res://assets/audio/ui/ui_wood_click.wav` — Soft wooden button tap
- `res://assets/audio/ui/ui_panel_open.wav` — Gentle washi/wood modal open
- `res://assets/audio/ui/ui_panel_close.wav` — Gentle modal close

### 5. Gameplay SFX (`assets/audio/gameplay/`, Bus: `SFX`, One-shot)
- `res://assets/audio/gameplay/sfx_coins_earn.wav` — Pleasant coin chime on service completion
- `res://assets/audio/gameplay/sfx_building_upgrade.wav` — Cozy wooden construction/upgrade chime
- `res://assets/audio/gameplay/sfx_zone_unlock.wav` — Celebratory temple chime on zone unlock
- `res://assets/audio/gameplay/sfx_quest_complete.wav` — Cheerful bell on quest/achievement completion
- `res://assets/audio/gameplay/sfx_animal_discover.wav` — Warm discovery chime when a new species arrives
- `res://assets/audio/gameplay/sfx_decor_place.wav` — Soft placement thud/chime
- `res://assets/audio/gameplay/sfx_decor_recall.wav` — Soft recall swoosh
