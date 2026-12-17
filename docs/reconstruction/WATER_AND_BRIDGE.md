# Yumori — Unified Water, Waterfall, Koi Pond & Bridge Engineering (`WATER_AND_BRIDGE.md`)

## 1. Single-Source Mountain River (`MasterRiver3D`)
Previously, the river was a flat neon-blue strip detached from banks, terrain, collision, and bridge orientations, and an overlapping transparent `RiverBankShoulder` caused alpha-sorting occlusion.

### Unified Spline Pipeline (`scripts/master_world/master_river_3d.gd`)
A single Catmull-Rom centerline (`river_waypoints`, 14 control points) and organic width profile (`get_width_at_fraction(t)` ranging `2.9m–4.1m`, wider at the North plunge basin and downstream outflow) drive ALL 5 river systems simultaneously:
1. **Flowing Water Surface (`RiverSurface`)**: Rendered at `y = 0.05` using `shaders/master_world/master_river_flow.gdshader` with a calm hand-painted mountain teal palette (`deep_color = (0.16, 0.48, 0.57)`, `shallow_color = (0.34, 0.67, 0.72)`), animated downstream ripples, shoreline foam, and zero neon saturation. No separate transparent bank quad competes in the alpha queue.
2. **Terrain Embankment (`master_terrain.gdshader`, Channel B)**: `MasterOnsenWorld._build_terrain_layout_mask()` samples the exact same `get_dense_river_samples(6)` spline (`hw + 1.25m`) to paint textured wet mossy earth and river pebbles directly onto the opaque valley terrain underneath the water.
3. **Shoreline Rock Clusters (`RiverShorelineRocks`)**: Places alternating hand-painted `bank.png` and `moss_rocks.png` sprites along both river shores strictly outside bridge clearance radii (`3.6m`).
4. **Non-Walkable River Physics (`RiverWaterCollision`)**: Aligned `BoxShape3D` colliders along every open river segment (omitted under the 3 bridges) blocking animals from walking into open water.
5. **NavMesh Water Exclusion (`get_water_exclusion_polygons`)**: Projected obstructions along the exact river width (`hw * 1.08`), leaving clean `3.6m` navigable openings strictly under the 3 bridges.

---

## 2. Connected North Waterfall & Cliff Headwaters
- **Cliffs**: Three layered hand-painted `cliff.png` walls (`Cliff_NorthLeft` `(-3.6, -18.2)`, `Cliff_NorthCenter` `(0.6, -19.2)`, `Cliff_NorthRight` `(4.0, -17.0)`) anchor the valley's elevated North ridge.
- **Multi-Tier Cascade**: `Waterfall_NorthUpper` (`waterfall.png`, `(0.4, 0.6, -17.2)`) feeds directly down into `Waterfall_NorthMid` (`falls.png`, `(1.6, 0.0, -13.6)`), both animated strictly inside blue water pixels via `living_water_25d.gdshader` (`waterfall_mode = true`).
- **Plunge Basin**: `MasterRiver3D` starts right beneath the upper/mid cascade (`(0.4, -17.2) -> (1.6, -13.6)`), widens naturally into the plunge pool (`basin_boost`), and emits soft rising splash foam via `WaterfallPlungeFoam` (`CPUParticles3D`).

---

## 3. Geometrically Unified Bridges (`MasterBridge3D`)
### Root Cause of Old Bridge Bugs
Previously, `MasterBridge3D` placed its Node3D at `rotation.y = 0°` (physics & NavMesh along world `+X`), while rotating `BridgeVisuals` to `Yaw = +45°` to face the orthographic camera. Consequently, the painted bridge deck ran diagonally `45°` away from the invisible physics deck, causing animals to appear to walk across thin air/water beside the planks!

### Unified Coordinate Fix (`scripts/master_world/master_bridge_3d.gd`)
- **Single Coordinate Frame**: All 3 bridges (`Bridge_North_Stone` at `(5.0, -9.2)`, `Bridge_Center` Wood at `(5.6, 4.6)`, `Bridge_SouthEast_Red` at `(8.2, 10.2)`) have their `Node3D` rotated directly to **`rotation_degrees.y = +45°`** with **`visuals_root.rotation_degrees = Vector3.ZERO`**.
- **Exact 90° River Perpendicularity**: At every bridge crossing, `MasterRiver3D`'s tangent runs strictly along `(+0.707, 0, +0.707)`, perpendicular to each bridge's local X walking span `(+0.707, 0, -0.707)`.
- **Aligned Layers (`Rear`, `Deck`, `Front`)**: Uses official `wood/red/stone_rail.png` and `wood/red/stone_deck.png` with `ALPHA_CUT_DISCARD` and `render_priority = 0` (hardware Z-buffer naturally places `Rear` behind crossing guests and `Front` in front of guests).
- **Single-Elevation Physics & NavMesh**:
  - 16-segment arched `ConcavePolygonShape3D` deck (`arch_height = 0.55m`, `span_length = 5.6m`, `deck_width = 2.6m`) + 16-segment sloped `Back` and `Front` guardrail colliders.
  - Flat `get_walkable_nav_faces()` corridor connecting West and East riverbanks (`half_l = span_length * 0.5 + 1.25`).
  - `AnimalBehaviorController3D._sample_walkable_elevation()` queries `MasterBridge3D.get_deck_elevation_at(world_pos)` **once** (exact piecewise-linear match to the 16-segment collider; zero double-elevation; raycast error `< 0.08m`).

---

## 4. Koi Pond Reconstruction (`KoiPond_SE`)
### Root Cause of Sliced / Flying Koi Bug
1. `res://yumori_expansion/art/koi.png` is a **single `418×418` image of one whole Koi fish**, NOT a 4-frame sprite sheet. Setting `hframes = 4` sliced the fish into 4 detached floating fragments.
2. Orbit radii were unrotated world-axis ellipses too large for the painted water basin, pushing fragments onto border rocks and outside the pond.

### Fix (`master_onsen_world.gd` + `koi_underwater.gdshader`)
- Switched `KoiPond_SE` (`(14.2, 0.0, 10.6)`, clear of the river's east bank) to clean `res://yumori_expansion/art/pond.png` (no static baked fish).
- Spawned `Koi0` and `Koi1` horizontally (`axis = AXIS_Y`, `y = 0.08`) with **`hframes = 1`, `vframes = 1`** (100% intact whole fish!).
- Applied `shaders/master_world/koi_underwater.gdshader` for subtle sinusoidal tail flex and cool underwater depth tinting.
- Constrained elliptical swimming trajectories (`radii_x = [0.82, 0.56]`, `radii_z = [0.46, 0.32]`) rotated `+45°` to match the isometric pond basin so both Koi remain strictly inside the emerald water (`max_r <= 0.82m`, never touching stones, flowers, or shore).
- Added `KoiWaterSurfaceGlint` (`y = 0.095`, translucent unshaded alpha `0.14`) above the fish so they visibly swim **underneath** the water surface.
