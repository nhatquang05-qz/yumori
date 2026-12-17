# Yumori — Concept A2 Asset Integration Inventory

**Audit Date:** 2026-12-17  
**Branch:** `dev`  
**Authoritative Source Pack:** `Yumori_A2/Yumori_A2/assets/concept_a/` (`manifest.csv`: 132 PNGs)  
**Imported Godot Directory:** `res://assets/concept_a/` (132 / 132 PNGs present, 0 missing from pack)  
**Production World Scene:** `res://scenes/a2/concept_a_slice.tscn` (set as `SceneManager.MAIN_SCENE_PATH` for F5 boot)

## Integration Coverage Summary

| Category | Pack PNGs | Integrated in A2 World / HUD | Unused | Integration Details |
|---|---:|---:|---:|---|
| `animals/` | 20 | 20 | 0 | `HybridAnimal3D` (`concept_art = true`), `StaffActor3D`, `ReceptionBooth3D`, and `ConceptHUD` AtlasTexture portraits (`capybara`, `rabbit`, `cat`, `bear`, `shiba`, `otter`, `tanuki`, `reception`) |
| `bridge/` | 4 | 4 | 0 | `MasterBridge3D` (`bridge_wood_deck`, `bridge_rail_far`, `bridge_rail_near`, `bridge_abutments`) unified with 16-segment arched collider & NavMesh |
| `building/` | 14 | 14 | 0 | `PrivateBath_A2` (`private_tub`, `noren_onsen`, `basket`), `RyokanInn_A2` (`lantern_hanging`), `EntranceGate_A2` (`entry_frame`, `noren_sakura`, `noren_red`), `ReceptionBooth3D` (`reception_roof`, `reception_desk`), `WalkableRamenKitchen3D` (`building_sliding_door`, `lantern_hanging`), `WalkableTeaPavilion3D` (`shelves`), Autumn Maples (`maple_trunk`, `maple_canopy`), Sakura petal particles (`sakura_petal`) |
| `food/` | 9 | 9 | 0 | `WalkableRamenKitchen3D` (`food_ramen`, `food_vegetables`, `food_noodles_raw`, `food_ladle`, `food_tray`), `WalkableTeaPavilion3D` (`tea_tray`, `tea_kettle_hinged`, `tea_cup_empty`, `tea_cup_full`) |
| `garden/` | 16 | 16 | 0 | `KoiPond_A2` (2 smoothly swimming `koi`), `WalkableTeaPavilion3D` (swaying `wind_chime`, `cushion`), `WalkableRamenKitchen3D` (swaying `noren_flap_01..04`), `MainOnsenPool3D` & `PrivateBath_A2` & `Bathhouse_A1` (`yuzu`, `bucket`, `towel`, `bamboo_fence`), `RyokanInn_A2` & `FoxShrine_A2` (`stairs`), `EntranceGate_A2` plaza (`notice_board`, `stump`), valley perimeter (`pine`), falling leaves (`maple_leaf`) |
| `nature/` | 9 | 9 | 0 | Multi-layer Sakura trees (`sakura_trunk`, `sakura_branch`, wind-deformed `sakura_canopy_back/front`), Bamboo groves (`bamboo_stems`, wind-deformed `bamboo_leaves`), wind-bending `grass_tuft_01..03` |
| `onsen/` | 5 | 5 | 0 | `MainOnsenPool3D` (`bath_rim_back`, `bath_rim_front`, `bath_spout_bamboo`, `bath_surface`, `bath_surface_mask`) + `PrivateBath_A2` animated water surface |
| `ramen/` | 8 | 8 | 0 | `WalkableRamenKitchen3D` (`ramen_floor`, `ramen_back_wall_shelves`, `ramen_posts_roof`, `ramen_counter_front`, `ramen_prep_bench`, `ramen_stove_hearth`, `ramen_stool`) + `WalkableTeaPavilion3D` (`service_table`) |
| `terrain/` | 11 | 11 | 0 | `180m x 180m` mirrored watercolor meadow (`lawn`, `sand`), curved stream (`stream_bed`, `stream_glints`), scenic ground transitions (`grass_patch`, `path_patch`, `creek_patch`, `steps`, `moss_rock`, `azalea`), rising `steam` particles |
| `ui/` | 16 | 16 | 0 | `ConceptHUD` (`scripts/a2/concept_hud.gd`): `blank`, `build`, `close`, `coin`, `gem`, `gift`, `journal`, `leaf`, `map`, `paw`, `plus`, `portrait`, `scroll`, `settings`, `team`, `trophy` |
| `village/` | 12 | 12 | 0 | `RyokanInn_A2` (`ryokan`), `FoxShrine_A2` (`shrine`, `torii`, `stone_lantern`), `KoiPond_A2` (`koi_pond`, `bench`), `Bathhouse_A1` (`bathhouse`), `Watermill_A1` (`mill_house`, rotating `mill_wheel`), `WalkableTeaPavilion3D` (`tea_pavilion_floor`, `tea_pavilion_posts_roof`), `ConceptHUD` (`reception`) |
| `water/` | 8 | 8 | 0 | Waterfall (`falls_rocks_static`, continuous `falls_sheet`, `falls_spray`, rising `mist`), Watermill splash (`foam`), Stream banks (`bank_fern`), Onsen ripples (`ripple`), Tea pouring ribbon (`tea_stream`) |
| **TOTAL** | **132** | **132** | **0** | **100% of supplied Concept A2 PNGs integrated; 0 non-A2 textures leaked (`test_a2_concept.gd` verified)** |

## Known Remaining Art Pack Gaps (Not Supplied in A2 Pack)
- **Additional 13 animal species** from the 20-species `data/animals.json` catalog (`panda`, `fox`, `duck`, `penguin`, `koala`, `polar_bear`, `lop_rabbit`, `red_panda`, `squirrel`, `hedgehog`, `hamster`, `arctic_fox`, `deer`) do not yet have Concept A2 watercolor sprite sheets in `Yumori_A2`; in `ConceptHUD` Collection they cleanly display the A2 `ui/paw.png` silhouette badge without breaking visual consistency.
- **Dedicated building upgrade milestone canvases (Lv. 5 / 10 / 15 / 20)** and dedicated A2 **Massage House / Souvenir Shop** exterior art were not included in the supplied `Yumori_A2` package; upgrades adjust gameplay stats & show A2 building artwork cleanly.
- **Audio files** (`assets/audio/*`) remain awaiting licensed BGM/SFX delivery; `WorldSpatialAudio3D` and `AudioManager` operate cleanly in silent-safe mode with zero errors.
