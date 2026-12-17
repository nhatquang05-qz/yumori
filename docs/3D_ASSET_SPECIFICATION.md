# Yumori — 3D Asset Specification (Blender → GLB → Godot 4.4)

Quy cách sản xuất tài nguyên 3D Stylized cho nhánh thử nghiệm **Hybrid 3D** (`experiment/hybrid-3d`), duy trì phong cách **Japanese Cozy Anime**, góc nhìn **Isometric Orthographic**, màn hình dọc **9:16** và hiệu năng **Android GL Compatibility**.

---

## 1. Cấu trúc thư mục Assets 3D

```text
assets/models/
├── terrain/        # Địa hình sân đá, bậc thang, vách núi, lòng suối (.glb)
├── buildings/      # 6 công trình chính & các mốc nâng cấp (.glb)
├── foliage/        # Cây anh đào, phong, bụi tre, hoa cẩm tú cầu (.glb)
└── props/          # Cầu gỗ, đèn đá, hàng rào, ghế ngồi, tượng Jizo (.glb)
```

- Toàn bộ nhân vật động vật 2D giữ nguyên trong `assets/characters/` và hiển thị bằng `AnimatedSprite3D` (`BILLBOARD_FIXED_Y`, `ALPHA_CUT_OPAQUE_PREPASS`).

---

## 2. Quy ước đơn vị, trục & Pivot

| Thuộc tính | Quy chuẩn |
| --- | --- |
| **Đơn vị kích thước** | `1 Blender unit = 1 Godot meter (1.0 m)` |
| **Chiều cao tham chiếu nhân vật** | ~`1.5 m – 1.9 m` (tương ứng `AnimatedSprite3D.pixel_size = 0.011`) |
| **Hệ trục** | **+Y Up**, **-Z Forward** (xuất glTF 2.0 bật `+Y Up` trong Blender) |
| **Góc camera chuẩn** | Isometric Orthographic: `Pitch = -35.264°`, `Yaw = +45°` |
| **Pivot / Origin** | **Bottom-Center `(0, 0, 0)`** ngay tại tâm tiếp đất; `Apply All Transforms (Scale = 1, Rotation = 0)` trước khi xuất |

---

## 3. Tiêu chuẩn Stylized Organic 3D & Polygon Budget (Android 60 FPS — GL Compatibility)

> **Quy chuẩn bắt buộc cho toàn bộ model môi trường Yumori (áp dụng từ mốc Sakura Organic v3):**
> - **Organic Geometry**: Thân, cành, rễ và các khối tự nhiên phải dùng spline/Bezier mượt + nối chuyển tiếp liền mạch (Voxel Remesh/Smooth hoặc topology quad chảy mượt), áp dụng `Shade Smooth` và xử lý normals cẩn thận — **không để lộ cạnh low-poly sắc** ở khoảng cách camera gameplay isometric.
> - **Blossom / Foliage Canopy**: Kết hợp **khối tạo thể tích điêu khắc hữu cơ** (multi-lobed organic volume, **tuyệt đối không dùng khối cầu trơn**) với **các flower/leaf card nhỏ, cong nhẹ (cupped/domed)** sắp xếp theo hướng phát triển của cành. Gán **Custom Split Normals hướng tâm + nâng sáng nhẹ lên trời** cho toàn bộ foliage cards để triệt tiêu đường cắt mặt phẳng và backface tối.
> - **Hand-Painted Materials**: Texture vẽ tay đa sắc độ ấm (kèm AO mềm và RGB alpha-bleed dilation chống viền đen khi mipmap), `Roughness 0.78–0.90`, `Specular` thấp để tránh cảm giác nhựa/nhợt nhạt.
> - **Visual QC bắt buộc**: So sánh trực tiếp với `artwork_3d/Yumori-3D-References/references/` (`master_artboard.png`) từ camera Isometric Orthographic chính thức (`Pitch = -35.264°`, `Yaw = +45°`) và nhiều góc phụ trước khi duyệt xuất.
> - **Animation & Optimization**: Giữ liên tục chuyển động gió (`WindSway` skeletal rig với `Root` khóa chặt gốc + vertex color `Col` kênh R cho shader gió), chỉ tối ưu mesh & sinh **LOD1** *sau khi* đạt chất lượng thẩm mỹ, không hy sinh hình ảnh chỉ để giảm polygon.

| Nhóm Model | Ngân sách Triangle (LOD0) | LOD1 (tùy chọn) | Ghi chú |
| --- | --- | --- | --- |
| Địa hình (mỗi khu vực/module) | `2,500 – 8,000 tris` | `1,200 – 3,500 tris` | Lưới mượt ở bậc đá, bờ suối, không lộ góc cạnh |
| Công trình chính (mỗi mốc cấp) | `2,000 – 5,500 tris` | `1,000 – 2,500 tris` | Giữ mái ngói, khung gỗ và đèn lồng rõ nét ở góc isometric |
| Cây lớn Hero (anh đào, phong) | `6,000 – 12,000 tris` | `3,500 – 6,000 tris` | Thân/rễ/cành mượt liền mạch + khối thể tích hữu cơ + curved flower cards (Custom Radial Normals) + rig gió |
| Bụi cây / cụm tre | `1,500 – 4,500 tris` | `800 – 2,000 tris` | Curved leaf cards + vertex wind weights |
| Prop nhỏ (đèn đá, ghế, hàng rào, đá) | `300 – 1,200 tris` | `150 – 500 tris` | Bevel mềm, Shade Smooth, tái sử dụng atlas khi có thể |
| Cầu gỗ | `800 – 2,000 tris` | `400 – 900 tris` | Vòm cong mượt, mặt cầu chuẩn cho `NavigationRegion3D` |

---

## 4. Texture & Material Budget (PBR Stylized)

- **Định dạng**: Đóng gói **`.glb`** (nhúng texture `.png` hoặc `.webp` lossless/high-quality), tối đa **2048×2048** cho công trình/địa hình lớn, **1024×1024** cho cây/prop, **512×512** cho vật thể nhỏ.
- **Vật liệu chuẩn**: `StandardMaterial3D` (Principled BSDF trong Blender):
  - **Albedo (Base Color)**: Vẽ tay phong cách Japanese Cozy Anime (đã có sắc độ ấm và ambient occlusion nhẹ).
  - **Roughness**: `0.70 – 0.92` cho gỗ/đá/lá; `0.15 – 0.25` cho mặt nước.
  - **Normal Map**: Tùy chọn (nhẹ, không làm vỡ nét vẽ tay).
  - **Emissive Material** (đèn lồng, cửa sổ shoji ban đêm): Đặt tên material chứa `emissive` (ví dụ `mat_lantern_emissive`, `mat_window_emissive`) và bật `Emission` trong Blender — `GLBAssetLoader` tự động đăng ký với `HybridEnvironment3D` để phát sáng mượt khi trời tối!
- **Nén VRAM Android**: Bật ETC2/ASTC, không auto-resize làm mất chi tiết.

---

## 5. Collision, Wind Weight & Animation từ Blender

1. **Collision tự động khi import Godot**:
   - Đặt hậu tố `-col` cho mesh va chạm đơn giản (tạo `StaticBody3D` + `ConcavePolygonShape3D`), hoặc `-convcol` cho hình lồi đơn giản, hoặc `-colonly` cho collider ẩn không render.
2. **Vertex Color Wind Weight (Cây & Tre)**:
   - Tô Vertex Color kênh **Red (`COLOR.r`)**: `0.0` ở gốc/thân cây (cố định tuyệt đối) → `1.0` ở đầu cành/tán lá.
   - Khi load bằng `GLBAssetLoader.load_glb_scene(..., enable_wind = true)`, shader `shaders/hybrid_3d/foliage_wind_3d.gdshader` sẽ tự biến dạng tán lá theo gió liên tục mà không cần sprite frame.
3. **Animation bộ phận công trình**:
   - Xuất kèm NLA/Action animation trong `.glb` (ví dụ bánh xe nước quay, ống tre shishi-odoshi, rèm noren đung đưa) — `GLBAssetLoader` tự đăng ký `AnimationPlayer` vào `HybridEnvironment3D`.

---

## 6. Quy trình xuất chuẩn từ Blender

1. Đặt Origin tại đáy giữa `(0, 0, 0)`, `Ctrl+A → All Transforms`.
2. Kiểm tra UV không chồng lỗi, kiểm tra hướng pháp tuyến (`Face Orientation`).
3. Đặt tên rõ ràng `snake_case` (`mdl_hot_spring_lv1.glb`, `mdl_sakura_tree.glb`) vào đúng thư mục trong `assets/models/`.
4. Export **glTF 2.0 (`.glb`)**: bật `+Y Up`, bật `Apply Modifiers`, bật `Vertex Colors` (nếu có wind weight), bật `Animations` (nếu có).
## 7. Chuẩn kỹ thuật & thẩm mỹ thực vật 3D (Mẫu tham chiếu: `SakuraTree3D`)

Toàn bộ model cây/thực vật 3D tiếp theo (`Maple`, `Bamboo`, `Hydrangea`, bụi cây) phải tuân thủ kiến trúc mẫu của **`scenes/hybrid_3d/sakura_tree_3d.tscn`** & **`scripts/hybrid_3d/sakura_tree_3d.gd`**:

1. **Xuất GLB sạch**: Chỉ chọn `Rig` + mesh sản xuất khi xuất `.glb` (`sakura.glb` LOD0 & `sakura_lod1.glb` LOD1); **không xuất** `Ref_Master_Plane`, `Ref_*`, camera hay đèn (chỉ giữ trong `.blend`).
2. **Skeletal WindSway + `WindManager`**:
   - Khóa chặt gốc `Root` tại `(0, 0, 0)`, phát lặp mượt `Animation.LOOP_LINEAR` cho track `WindSway`.
   - Ngẫu nhiên hóa pha bắt đầu (`start_phase_sec`) giữa các cây theo seed vị trí + instance ID để tránh đung đưa đồng bộ máy móc.
   - Tự đăng ký vào `WindManager` (`group: "wind_manager"`) để điều chỉnh tập trung **tốc độ (`set_wind_speed`)**, **cường độ (`set_wind_strength`)**, và **hướng gió 3D (`set_wind_direction_3d`)**.
3. **Material tán lá (GL Compatibility / Android)**:
   - Mặc định dùng **`TRANSPARENCY_ALPHA_SCISSOR`** (`alpha_scissor_threshold = 0.45`, `cull_mode = CULL_DISABLED`, `depth_draw_mode = DEPTH_DRAW_OPAQUE_ONLY`) để đổ bóng đúng hình cánh hoa, không lỗi depth-sorting và tối ưu nhất trên Android GL Compatibility.
   - Hỗ trợ chuyển sang **`TRANSPARENCY_ALPHA_HASH`** khi cần kiểm thử; tắt `emission_enabled` trên vật liệu hoa để tránh cháy sáng dưới ánh sáng ngày GL Compatibility.
4. **Hiệu ứng hạt (`GPUParticles3D`)**: Dùng chung 1 `QuadMesh` + `StandardMaterial3D` + texture cánh hoa tĩnh (`static`) cho toàn bộ instance để tiết kiệm VRAM/draw-call; tự giảm số hạt khi chuyển sang `LOD1` và đổi hướng rơi theo `WindManager`.
5. **Bóng đổ, Va chạm & Điều hướng**:
   - Bật `SHADOW_CASTING_SETTING_ON` cho toàn bộ mesh thân/cành/tán.
   - Gắn `TrunkCollision` (`StaticBody3D` + `CylinderShape3D`) và `NavObstacle` (`NavigationObstacle3D`, `affect_navigation_mesh = true`, `carve_navigation_mesh = true`, `avoidance_enabled = true`) tại gốc thân.
6. **LOD tối ưu Android**: Luôn cung cấp song song `LOD0` và `LOD1`, chuyển tự động theo kích thước camera Orthographic (`lod1_ortho_size_threshold`) và **tắt `AnimationPlayer.active = false` ở LOD đang ẩn** để không tốn CPU cập nhật 2 skeleton.
7. **Kiểm định hiệu năng bắt buộc**: Chạy `tests/test_sakura_3d.gd` xác nhận 10 / 20 / 30 cây đồng thời đạt ổn định > 60 FPS trên OpenGL Compatibility.
