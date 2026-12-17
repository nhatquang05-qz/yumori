# Yumori — Dynamic World Architecture (Phase 2.5.1)

Tài liệu kiến trúc **Modular Dynamic 2D World** cho **Yumori** (Godot 4.4, GDScript, Android-first, GL Compatibility, Isometric 2.5D, Japanese Cozy Anime HD Hand-painted).

---

## 1. Mục tiêu chuyển đổi kiến trúc

Thay vì phụ thuộc vào một ảnh phong cảnh tổng cố định và căn tọa độ thủ công trên ảnh nền, Yumori chuyển sang kiến trúc thế giới **Modular Dynamic 2D**:

- Địa hình, đường đi, bờ suối, mặt nước, vách đá và vật thể môi trường được tách thành các **module độc lập**.
- Collision và Navigation (`NavigationRegion2D`) được sinh trực tiếp từ dữ liệu `WorldObject` và `TileMapLayer` (không phụ thuộc ảnh nền tĩnh).
- Chuyển động môi trường (cây, bụi tre, mặt nước, ánh sáng) sử dụng **chuyển động liên tục** (`ShaderMaterial`, `MeshInstance2D`, `Skeleton2D`, `AnimationPlayer`, particle) thay vì lật frame rời.
- **Giữ nguyên hoàn toàn** hệ thống animation nhân vật (`AnimalEntity`, `CharacterAnimationBuilder`) và toàn bộ 220 asset chính thức đã duyệt.

---

## 2. 10 Hệ thống lõi (Core Systems)

Toàn bộ các manager được tổ chức dưới `Main/DynamicWorldSystems`:

| Hệ thống | File | Trách nhiệm chính |
| --- | --- | --- |
| `TerrainManager` | `scripts/systems/terrain_manager.gd` | Quản lý `TileMapLayer` (`Ground`, `Path`, `StreamBank`, `Cliff`) kết hợp `WorldObject` đặt tự do; hỗ trợ 3 chế độ chuyển đổi `LEGACY_FALLBACK`, `MODULAR_DYNAMIC`, `HYBRID` |
| `WorldObject` & `WorldObjectData` | `scripts/entities/world_object.gd`, `world_object_data.gd` | Đối tượng môi trường modular hỗ trợ visual, foot anchor, collision polygon, navigation obstacle, Y-sorting, `LightOccluder2D`, shadow config, animation params, wind influence và interaction points |
| `WorldObjectRegistry` | `scripts/systems/world_object_registry.gd` | Đăng ký blueprint `WorldObjectData` từ `data/world_objects.json` và khởi tạo `WorldObject` lazy qua `AssetRegistry` |
| `CollisionManager` | `scripts/systems/collision_manager.gd` | Đăng ký `StaticBody2D` + `CollisionPolygon2D` theo đối tượng và cung cấp truy vấn không gian `is_point_blocked()` |
| `WorldNavigationManager` | `scripts/systems/world_navigation_manager.gd` | Gom obstacle từ `WorldObject` vào `WorldNavigation` (`NavigationRegion2D`) và gom lô rebake `NavigationPolygon` (tối đa 1 lần/frame khi dirty) |
| `WindManager` | `scripts/systems/wind_manager.gd` | Mô phỏng gió toàn cục (cường độ nền + cơn gió thoảng) điều khiển liên tục `foliage_sway.gdshader` trên mọi `WorldObject` chịu ảnh hưởng gió |
| `WaterManager` | `scripts/systems/water_manager.gd` | Quản lý các mặt nước modular với shader liên tục (`water_surface.gdshader` / `stream.gdshader`) |
| `LightingManager` | `scripts/systems/lighting_manager.gd` | Quản lý `DirectionalLight2D` (mặt trời/mặt trăng, `range_layer_max = 0`, `light_mask = 1`), `LightOccluder2D` trên `WorldObject` và đồng bộ cùng `PointLight2D` của `EnvironmentManager` |
| `EnvironmentAnimationManager` | `scripts/systems/environment_animation_manager.gd` | Điều phối tập trung `WindManager`, `WaterManager`, `LightingManager`, `EnvironmentManager` và các `AnimationPlayer` môi trường |
| `GraphicsQualityManager` | `scripts/systems/graphics_quality_manager.gd` | Quản lý hồ sơ đồ họa Android (`LOW`, `MEDIUM`, `HIGH`) và chế độ khung hình (`FPS_60`, `POWER_SAVER_30`) phát đồng bộ tới mọi manager |

---

## 3. Lộ trình Migration an toàn (Phase 2.5.1 → 2.5.2)

1. **Phase 2.5.1 (Hiện tại)**: `TerrainManager.terrain_mode = LEGACY_FALLBACK` — giữ nguyên `OnsenMap` (`res://onsen_242/onsen.tscn`) hoạt động bình thường với toàn bộ Animal AI, Lighting và 10/10 regression tests.
2. **Phase 2.5.2 (Khi nhận bộ Modular Terrain Artwork)**:
   - Nạp TileSet HD vào 4 `TileMapLayer` (`Ground`, `Path`, `StreamBank`, `Cliff`) và khai báo các `WorldObject` vào `data/world_objects.json`.
   - Chuyển `TerrainManager.terrain_mode = MODULAR_DYNAMIC` (hoặc `HYBRID` trong lúc chuyển giao) — không cần sửa gameplay, Animal AI, SaveManager hay Camera.
