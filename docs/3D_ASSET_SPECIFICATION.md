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

## 3. Polygon Budget (Android 60 FPS — GL Compatibility)

| Nhóm Model | Ngân sách Triangle (Tris) | Ghi chú |
| --- | --- | --- |
| Địa hình (mỗi khu vực/module) | `2,000 – 6,000 tris` | Tối ưu lưới phẳng ở sân đi bộ, chi tiết ở bậc đá & bờ suối |
| Công trình chính (mỗi mốc cấp) | `1,500 – 4,000 tris` | Giữ mái ngói, khung gỗ và đèn lồng rõ nét ở góc isometric |
| Cây lớn (anh đào, phong, cụm tre) | `600 – 1,800 tris` | Dùng alpha card tán lá mượt + vertex color trọng số gió |
| Prop nhỏ (đèn đá, ghế, hàng rào, đá) | `150 – 600 tris` | Tái sử dụng cùng material/atlas khi có thể |
| Cầu gỗ | `600 – 1,200 tris` | Mặt cầu phẳng mịn cho `NavigationRegion3D` |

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
5. Nạp vào scene bằng `GLBAssetLoader.load_glb_scene()`.
