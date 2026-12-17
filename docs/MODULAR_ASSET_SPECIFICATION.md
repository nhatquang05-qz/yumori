# Yumori — Modular Asset Specification (Phase 2.5.2 Ready)

Quy cách sản xuất bộ **Modular Terrain & Environment Artwork** cho đội nghệ thuật chuẩn bị cho Phase 2.5.2, duy trì phong cách **Japanese Cozy Anime, 2D HD Hand-painted, Isometric 2.5D**.

---

## 1. Nguyên tắc thiết kế Modular không lộ lưới vuông

- **Không giới hạn vào tile vuông cứng**: Kết hợp **TileSet seamless** (viền hữu cơ, chuyển tiếp cỏ ↔ đá ↔ bờ suối mềm mại) với các **module artwork kích thước tự do** (bụi hoa, tảng đá lớn, bậc thang, cây anh đào, cụm tre, vách đá).
- **Tách riêng 6 nhóm lớp địa hình**:
  1. `terrain_module` — Mảng đất cỏ, sân đá lát, nền rêu (seamless hoặc cụm hữu cơ).
  2. `path` — Đường đá lát, bậc thang, cầu gỗ (`GroundDetailsLayer`, nằm dưới chân động vật).
  3. `stream_bank` — Bờ đá suối, viền rêu ven nước (che mép tiếp giáp nước ↔ đất tự nhiên).
  4. `water_body` — Mặt nước suối, thác, hồ (chỉ dùng cho shader chuyển động liên tục, alpha viền sạch).
  5. `cliff` — Vách núi, tầng đá nền tạo độ cao Isometric 2.5D.
  6. `foliage` & `prop` — Cây anh đào, phong, tre, hoa cẩm tú cầu, đèn đá, hàng rào (`WorldRoot` Y-sorted).

---

## 2. Định dạng & Quy tắc điểm neo

- **Định dạng**: `.png` hoặc `.webp` (RGBA 8-bit, `sRGB`, không dùng SVG, không auto-resize khi import).
- **Foot Anchor chuẩn**: Mọi vật thể đứng (`foliage`, `prop`, `building`, `cliff`) đặt điểm tiếp đất ở **Bottom-Center `(0.5, 1.0)`**, khai báo `foot_margin_px` nếu có rìa bóng/cỏ dưới chân.
- **Vật thể chịu gió (`foliage`)**: Gốc cây/thân dưới nằm sát mép dưới `UV.y = 1.0` để `foliage_sway.gdshader` khóa chặt chân cây khi tán lá lay động.

---

## 3. Quy cách chuyển động liên tục (Continuous Animation)

- **Cây, bụi tre, hoa**: Xuất ảnh tĩnh HD tách sạch tán + thân (hoặc tách nhiều lớp cành nếu dùng `Skeleton2D`/`AnimationPlayer`), dùng `WindManager` + `foliage_sway.gdshader` — **không xuất sprite sheet nhiều frame cho cây**.
- **Mặt nước & suối**: Xuất texture mặt nước HD trong suốt biên sạch để `WaterManager` chạy shader liên tục — **không dùng frame-flip cho toàn bộ mặt nước**.
- **Nhân vật & động vật**: Giữ nguyên quy chuẩn 7 trạng thái sprite sheet trong `docs/ASSET_SPECIFICATION.md`.

---

## 4. Schema khai báo trong `data/world_objects.json`

Mỗi đối tượng modular khai báo đầy đủ dữ liệu thế giới (collision, navigation, occluder, gió, điểm tương tác):

```json
{
	"id": "mod_sakura_tree_large",
	"category": "foliage",
	"asset_id": "dec_sakura",
	"visual_type": "sprite2d",
	"y_sorted": true,
	"foot_anchored": true,
	"foot_margin_px": 12.0,
	"display_width": 440.0,
	"collision_polygon": [[-45, -25], [45, -25], [45, 15], [-45, 15]],
	"navigation_obstacle": [[-55, -35], [55, -35], [55, 25], [-55, 25]],
	"light_occluder_polygon": [[-35, -20], [35, -20], [35, 10], [-35, 10]],
	"shadow_config": {"enabled": true, "offset_x": 8.0, "offset_y": 10.0, "opacity": 0.28},
	"wind_influence": {"enabled": true, "strength": 4.2, "frequency": 1.3, "stiffness": 1.0},
	"interaction_points": [
		{"id": "shade_spot", "x": 0.0, "y": 48.0, "facing": "south", "radius": 32.0}
	]
}
```

---

## 5. Ngân sách hiệu năng Android (GL Compatibility)

- Kích thước texture đơn lẻ tối đa `2048×2048` (nén VRAM ETC2/ASTC).
- `LightOccluder2D` dùng polygon đơn giản (`4–8` đỉnh) ở vùng chân vật thể để bóng đổ mượt ở 60 FPS (tự tắt ở mức `LOW` qua `GraphicsQualityManager`).
- Tránh đặt nhiều vật thể trong suốt lớn chồng lớp dày đặc trên cùng 1 vùng màn hình (giảm overdraw GPU mobile).
