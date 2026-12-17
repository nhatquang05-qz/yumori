# Yumori — Reconstructed Master World Layout (`master_onsen_world.tscn`)

## 1. Architectural Direction
`scenes/master_world/master_onsen_world.tscn` is the single official gameplay scene (`SceneManager.MAIN_SCENE_PATH`). It preserves the **2D HD Hand-painted Living Artwork 2.5D** visual identity inside a true 3D isometric space (`HybridCamera3D`, orthographic pitch `-35.264°`, Yaw `+45°`, pan + pinch/wheel zoom bounded within `Rect2(-19, -19, 38, 38)` over an `88m × 88m` multi-surface terrain so sky/plane edges are never exposed).

All buildings, bridges, river splines, cliffs, waterfalls, vegetation, decorations, and `InterestPoint3D` anchors live as modular Editor-editable nodes in `master_onsen_world.tscn` (zero hardcoded layout spawning in GDScript).

---

## 2. Resort Valley Zone Map (6 Core Regions + 9 Unlockable Zones)

| Region | World Coordinates (XZ) | Key Nodes & Attractions | Status on New Save |
|---|---|---|---|
| **North — Mountain Source & Cliffs** | `(-3.6..8.2, -19.2..-13.6)` | `Cliff_NorthLeft`, `Cliff_NorthCenter`, `Cliff_NorthRight`, `Waterfall_NorthUpper`, `Waterfall_NorthMid`, `WaterfallPlungeFoam`, `Bamboo_North`, `Pine_North`, `Scenic_Waterfall` | Unlocked (`zone_north` scenic) |
| **Center — Grand Onsen & Reception Plaza** | `(-4.8..0.0, -9.8..4.4)` | `MainOnsenPool3D` (`(-0.8, -4.6)`, 8 bathing seats + `changing_main_onsen`), `Bathhouse_Back` (`(-1.8, -9.8)`), `ReceptionBooth3D` (`(-4.8, 1.8)`, Bear Clerk + single-file `queue_reception`), `Wander_CentralPlaza` | Unlocked (`zone_center`) |
| **West & Southwest — Sakura Garden & Culinary Lane** | `(-15.4..-4.4, -3.2..13.4)` | `FoodStall3D` (`(-11.4, 9.6)`, Shiba Chef + cedar terrace + stool/table), `SouvenirShop_SW` (`(-7.8, 10.6)`, Tanuki), `Picnic_West` (`(-11.4, 4.4)`), `Rest_SakuraPicnic`, `Sakura_WestGarden1/2`, `TeaTable_West` | Unlocked (`zone_west`, `zone_southwest`) |
| **Waterside & Southeast — Bridges, Tea Pavilion & Koi Pond** | `(5.0..17.8, -9.2..11.4)` | `Bridge_North_Stone` (`(5.0, -9.2)`), `Bridge_Center` (`(5.6, 4.6)`), `Bridge_SouthEast_Red` (`(8.2, 10.2)`), `TeaHouse3D` (`(12.2, 6.4)`, Cat Tea Master + cedar deck), `KoiPond_SE` (`(14.2, 10.6)`, `pond.png` + 2 intact swimming Koi), `WeepingSakura_SE`, `Scenic_KoiPond` | Unlocked (`zone_southeast`) |
| **Northwest — Bamboo Grove & Private Onsen** | `(-16.8..-10.8, -18.2..-9.2)` | `Watermill_NW` (`(-10.8, -13.6)`, spinning `Axle/Wheel` + Otter), `PrivateBath_NW` (`(-14.2, -10.8)`), `ChangingRoom_NW`, `Bamboo_NW1/2` | Zone unlock (`zone_northwest`, Lv 3) |
| **East & Northeast — Ryokan, Massage, Zen & Fox Shrine** | `(9.2..17.6, -14.8..6.2)` | `Ryokan_East` (`(14.2, -4.2)`), `InnInterior_East`, `MassageHouse_East`, `MassageInterior_East`, `ZenGarden_East`, `FoxShrine_NE` (with swaying `ShrineBell`), `Torii_NE`, `FoxStatue_NE`, `Maple_NE1/2` | Zone unlock (`zone_east` Lv 4, `zone_northeast` Lv 6) |
| **South — Welcome Gate** | `(-3.2..2.8, 14.8..16.8)` | `EntranceGate_South` (`(-0.2, 14.8)`), `Entrance_SouthGate` (`entrance_main`), `Exit_SouthGate` (`exit_main`), `Hydrangea_GateL/R` | Unlocked (`zone_south`) |

---

## 3. Multi-Surface Hand-Painted Valley Terrain (`master_terrain.gdshader`)
Replaced the uniform flat grass plane with a unified single-source `256×256` RGBA `layout_mask` generated in `MasterOnsenWorld._build_terrain_layout_mask()` and blended smoothly with `woodland_floor.png` and `moss_ochre_ground.png`:

- **Base Valley Floor**: Rich woodland moss along outer hillsides blending organically into sun-dappled moss-ochre inside the central courtyard.
- **Channel R — Organic Japanese Stepping-Stone Walkways & Plazas**: Jittered Voronoi rounded flagstones (`sample_flagstone()`) in warm granite/sandstone tones with soft mossy-earth crevices and warm dirt edge halos connecting:
  - South Welcome Gate → Central Plaza → Reception Forecourt → Main Onsen Courtyard
  - Central Plaza → Southwest Food & Souvenir Lane (`FoodStall3D`, `SouvenirShop_SW`)
  - Reception → West Sakura Garden & Picnic
  - Central Plaza → West End of `Bridge_Center` → East End → `TeaHouse3D`, `ZenGarden_East`, `Ryokan_East`, `MassageHouse_East`
  - South Gate → `Bridge_SouthEast_Red` → `KoiPond_SE` & `TeaHouse3D`
  - Main Onsen → `Bridge_North_Stone` → `Torii_NE` & `FoxShrine_NE`
  - Main Onsen → Northwest Bamboo Grove, `PrivateBath_NW`, & `Watermill_NW`
- **Channel G — Warm Cedar Wooden Decks & Building Terraces**: Planked cedar wood foundations directly beneath `FoodStall3D` (covering counter + dining stool/table), `TeaHouse3D` (covering counter + tea cushion/table), `SouvenirShop_SW`, `Ryokan_East`, and `MassageHouse_East`.
- **Channel B — Riverbank Earth & Wet Pebbles**: Derived directly from `MasterRiver3D.get_dense_river_samples(6)` so visual riverbanks align identically with river collision and NavMesh exclusion.
- **Channel A — Grounding Contact AO**: Soft ambient occlusion halos painted beneath all buildings, cliffs, and major trees so zero structures appear to float.

---

## 4. Navigation & Obstacle Clearance Guarantees
- **NavigationMesh (`_bake_master_navigation_3d`)**: `agent_radius = 0.50m`, `cell_size = 0.25m`, built from walkable valley ground + 3 elevated `MasterBridge3D` deck corridors, carved cleanly by:
  - Non-walkable `MasterRiver3D` exclusion polygons (with `3.6m` openings strictly under the 3 bridges)
  - Real physical footprints for `MainOnsenPool3D` (`r = 3.13m`), `ReceptionBooth3D` (`r = 1.15m`), `DiningStall3D` (`r = 1.20m`), `LivingSakura25D` (`r = 0.85m`), `ExpansionStation3D`, `LivingArtworkProp3D`, and `DecorProp3D`.
- **Service Point Reachability**: Every station's `InterestPoint3D` stands strictly outside `nav_obstacle_radius + agent_radius` (`ReceptionBooth3D`: `1.95m > 1.65m`; `DiningStall3D`: `2.05m > 1.70m`; `MainOnsenPool3D`: `4.05m > 3.63m`; `ExpansionStation3D`: `>= nav_obstacle_radius + 0.72m`), guaranteeing immediate pathability even on Frame 0.
- **Phase 4.2 & 4.3 Preservation**: `BuildingMilestoneVisuals` hooks `BuildingManager.building_upgraded` with zero polling; `DecorManager.load_from_save()` validates saved decor against the reconstructed river, bridges, and footprints and safely returns any colliding legacy decor into `state.decor_inventory` instead of deleting it or placing it in water.
