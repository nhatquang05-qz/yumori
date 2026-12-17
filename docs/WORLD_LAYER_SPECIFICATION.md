# Yumori — World Layer Specification

Tài liệu chuẩn hóa kiến trúc 13 lớp hiển thị (render layering), quy tắc cô lập hiệu ứng và quy trình thay thế nền bản đồ (terrain replacement) cho **Yumori** (Godot 4.4, Isometric 2.5D, GL Compatibility).

---

## 1. Kiến trúc 13 lớp chuẩn (`scenes/world/main.tscn`)

| Thứ tự | Lớp chuẩn | Node trong `Main` | Loại Node | `z_index` / `CanvasLayer` | Mục đích & Quy tắc |
| --- | --- | --- | --- | --- | --- |
| 1 | **Background** | `BackgroundLayer` | `WorldLayer` | `z_index = -50` | Cảnh quan xa (núi, mây, bầu trời) |
| 2 | **Terrain** | `TerrainLayer` | `WorldLayer` | `z_index = -40` | Nền địa hình chính của khu nghỉ dưỡng (có thể thay thế độc lập qua manifest) |
| 3 | **Water Base** | `WaterLayer` | `WorldLayer` | `z_index = -30` | Mặt nước tĩnh, suối, thác nước (`water_surface.gdshader` khóa viền alpha) |
| 4 | **Water Effects** | `WaterEffectsLayer` | `WorldLayer` | `z_index = -25` | Gợn sóng `fx_ripple` giới hạn chặt trong `water_regions` — luôn nằm dưới cầu, công trình và động vật |
| 5 | **Ground Details** | `GroundDetailsLayer` | `WorldLayer` | `z_index = -20` | Chi tiết phẳng trên mặt đất (đá bước dạo, cánh hoa rơi nằm trên nền) |
| 6 | **Shadows** | `ShadowsLayer` | `WorldLayer` | `z_index = -10` | Bóng đổ tiếp đất dưới công trình, cây cối và nhân vật |
| 7 | **Y-sorted World Entities** | `WorldRoot` (`BuildingSlots` + `Entities`) | `Node2D` (`y_sort_enabled = true`) | `z_index = 0` | Toàn bộ công trình, đồ trang trí và động vật căn theo điểm neo chân (`anchor = 0.5, 1.0`). **Cấm gán `z_index` tùy tiện lên entity con** để bảo toàn Y-sorting |
| 8 | **Local Effects** | `LocalEffectsLayer` | `WorldLayer` | `z_index = 10` | Hơi nước `fx_steam` gắn nguồn suối nước nóng và quầng sáng đèn lồng/cửa sổ cục bộ (`NightLights`) — nằm dưới tiền cảnh |
| 9 | **Foreground** | `ForegroundLayer` | `WorldLayer` | `z_index = 20` | Cành hoa anh đào, bụi tre tiền cảnh đóng khung màn hình |
| 10 | **World Lighting** | `WorldLightingLayer` | `Node2D` | `z_index = 30` | `CanvasModulate` điều phối ánh sáng chu kỳ Ngày/Đêm |
| 11 | **Ambient Particles** | `EffectsLayer` | `WorldLayer` | `z_index = 40` | Cánh hoa anh đào rơi (`fx_petal`) và đom đóm ban đêm (`fx_firefly`) mật độ dịu nhẹ |
| 12 | **UI** | `UILayer` | `CanvasLayer` | `layer = 10` | HUD, nút chức năng, bảng thông tin (không bao giờ bị hiệu ứng thế giới che khuất) |
| 13 | **Modal Overlay** | `ModalOverlayLayer` | `CanvasLayer` | `layer = 20` | Hộp thoại xác nhận, popup, màn hình chuyển cảnh trên cùng |

---

## 2. Quy tắc cô lập hiệu ứng (Effect Isolation)

1. **Hiệu ứng nước**:
   - Shader `water_surface.gdshader` chỉ biến dạng các pixel bên trong vùng alpha đục, giữ nguyên 100% đường viền bờ hồ và địa hình.
   - `fx_ripple` chỉ nằm trong `WaterEffectsLayer` (`z_index = -25`) và tự động kẹp tọa độ bên trong `water_regions` khai báo ở `data/environment_config.json`.
2. **Hơi nước suối nước nóng**:
   - Chỉ gắn với nguồn nước nóng (`source_building_id = "hot_spring"`), chỉ hiển thị khi `hot_spring` đã mở khóa, và nằm trong `LocalEffectsLayer` (`z_index = 10`).
3. **Ánh sáng đèn lồng & cửa sổ ban đêm**:
   - Bán kính cục bộ giới hạn chặt (`lantern <= 96px`, `building_window <= 120px`), nằm trong `LocalEffectsLayer/NightLights`, chỉ sáng lúc hoàng hôn/ban đêm và tắt hoàn toàn vào ban ngày.
4. **Chống trùng lặp & giảm mật độ gây rối**:
   - `EnvironmentManager` tự lọc trùng các điểm phát cùng loại theo `min_effect_spacing_px` (mặc định `96px`).
   - Giới hạn particle mức `HIGH`: `max_steam = 2`, `max_ripples = 2`, `max_petals = 5`, `max_fireflies = 4`.
   - `WorldVisualLoader` không tự tạo FX trùng với `EnvironmentManager`.

---

## 3. Quy trình thay thế nền bản đồ (Terrain Replacement)

Hệ thống tách hoàn toàn dữ liệu bản đồ khỏi gameplay qua [world_map_manifest.json](file:///d:/Project/yumori/data/world_map_manifest.json):

1. Xuất nền mới (chuẩn Onsen Nhật Bản / Master Artboard) vào `assets/environment/terrain/` (và nền xa vào `assets/environment/background/` nếu tách lớp).
2. Đăng ký asset mới trong `data/asset_registry.json` và chạy `tests/validate_assets.gd`.
3. Cập nhật (hoặc tạo bản sao) các file dữ liệu:
   - `world_props.json` (`background`, `terrain`, `water`, `ground_details`, `decorations`, `foreground`)
   - `building_slots.json` (tọa độ 6 công trình & vùng chạm)
   - `world_config.json` (`world_bounds`, `walkable_zones`, `blocked_zones`)
   - `environment_config.json` (`water_regions`, `steam_emitters`, `ripple_points`, `lantern_lights`)
4. Trỏ `active_map_id` trong `data/world_map_manifest.json` sang bản đồ mới — **không cần sửa code gameplay, camera, save hay Animal Entity**.
