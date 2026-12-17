# Yumori — Asset Specification

Tài liệu quy cách kỹ thuật dành cho đội Artwork và đội Kỹ thuật khi sản xuất, nhập (import) và tích hợp asset vào dự án **Yumori** (Godot 4.4, Android-first, Portrait 9:16, Isometric 2.5D).

---

## 1. Cấu trúc thư mục Assets

Mọi file asset phải đặt đúng thư mục chức năng dưới `res://assets/`:

```text
assets/
├── branding/                  # App icon, splash artwork, logo
├── environment/
│   ├── background/            # Cảnh quan nền nhiều lớp (núi, mây, rừng xa)
│   ├── terrain/               # Mặt đất, đường đi, bậc đá
│   ├── water/                 # Mặt nước, hồ suối nước nóng
│   └── foreground/            # Tiền cảnh (cành cây, cổng, sương gần)
├── buildings/                 # Sprite công trình theo cấp độ (lv1, lv2, ...)
├── characters/                # Sprite sheet / frame animation nhân vật & động vật
├── decorations/               # Vật phẩm trang trí có Y-sorting
├── effects/                   # Hiệu ứng hơi nước, lá rơi, gợn nước
├── ui/                        # Khung panel (NinePatch), icon, nút bấm
├── fonts/                     # Font chữ (.ttf, .otf)
└── audio/                     # BGM (.ogg) và SFX (.wav / .ogg)
```

---

## 2. Định dạng File & Quy tắc chất lượng

| Loại asset | Định dạng cho phép | Lưu ý |
| --- | --- | --- |
| Artwork, Sprite, UI, Atlas | `.png` (khuyến nghị khi sản xuất), `.webp` (tối ưu dung lượng) | Bắt buộc **RGBA 8-bit**, nền trong suốt (transparent alpha), không dùng `.svg` cho artwork game |
| SpriteFrames / AtlasTexture | `.tres`, `.res` | Nếu đóng gói sẵn dạng Godot Resource |
| Font | `.ttf`, `.otf`, `.fnt` | Hỗ trợ đầy đủ bộ ký tự cần hiển thị |
| Audio | `.ogg` (BGM / ambient), `.wav` hoặc `.ogg` (SFX ngắn) | Stereo 44.1kHz |

- **Hệ màu**: `sRGB`.
- **Biên trong suốt**: Cắt gọn khoảng trắng thừa đồng đều, giữ alpha sạch (premultiplied/straight không viền trắng).
- **Không kéo giãn ảnh tĩnh**: Chuyển động nhân vật phải là frame thật (sprite sheet hoặc chuỗi frame).

---

## 3. Quy tắc đặt tên (Naming Convention)

Bắt buộc **chữ thường `snake_case`**, không dấu, không khoảng trắng, không ký tự đặc biệt:

- **Environment**: `env_<layer>_<name>.png`
  - Ví dụ: `env_bg_mountains.png`, `env_terrain_main_path.png`, `env_water_onsen_pool.png`, `env_fg_pine_branch.png`
- **Buildings (theo cấp độ)**: `bld_<building_id>_lv<level>.png`
  - Dùng đúng 6 `building_id` chuẩn: `hot_spring`, `reception`, `tea_house`, `guest_house`, `massage_house`, `souvenir_shop`.
  - Ví dụ: `bld_hot_spring_lv1.png`, `bld_tea_house_lv2.png`
- **Characters (theo trạng thái & hướng)**: `chr_<character_id>_<state>[_<direction>].png`
  - Ví dụ: `chr_capybara_idle_south.png`, `chr_capybara_walk_south_east.png`
- **Decorations**: `dec_<name>.png`
- **Effects**: `fx_<name>.png`
- **UI**: `ui_<component>_<variant>.png` (hoặc `ui_9p_<name>.png` cho NinePatch)
- **Atlas**: `atlas_<group_name>.png`

---

## 4. Điểm neo (Anchor) & Y-Sorting

- **Công trình (`buildings/`), Nhân vật (`characters/`), Trang trí (`decorations/`)**:
  - Điểm neo chuẩn là **Bottom-Center (chân tiếp đất)**: `anchor = { "x": 0.5, "y": 1.0 }`.
  - Nếu artwork có bóng đổ hoặc lề dưới chân, khai báo `foot_margin_px` (số pixel dịch lên từ mép dưới ảnh đến đúng tâm tiếp đất) để `AssetAnchorHelper` căn chuẩn Y-sorting trong `WorldRoot`.
- **Cảnh quan nhiều lớp (`environment/*`)**:
  - Điểm neo mặc định tâm ảnh `anchor = { "x": 0.5, "y": 0.5 }`, sắp xếp thứ tự lớp bằng `layer_order` (`z_index` cục bộ trong `WorldLayer`).

---

## 5. Chuẩn hóa Animation Nhân vật

Mọi nhân vật sử dụng bộ **7 trạng thái chuẩn** (`CharacterAnimationBuilder.STANDARD_STATES`):

1. `idle` — Đứng yên / thở nhẹ
2. `walk` — Di chuyển
3. `sit` — Ngồi nghỉ / thưởng trà
4. `bath` — Ngâm suối nước nóng
5. `eat` — Ăn uống
6. `sleep` — Ngủ / chợp mắt
7. `happy` — Vui vẻ / phản ứng tích cực

- **Hướng hỗ trợ** (linh hoạt 1 / 2 / 4 / 8 hướng): `south`, `north`, `east`, `west`, `south_east`, `south_west`, `north_east`, `north_west`.
- **Tên animation trong `SpriteFrames`**: `<state>` (nếu không phân hướng) hoặc `<state>_<direction>` (ví dụ `walk_south_east`).
- **Cấu trúc Sprite Sheet**:
  - Xếp lưới đều từ **trái sang phải, trên xuống dưới** (`columns × rows`).
  - Mọi ô frame cùng kích thước cố định `frame_size` (`w × h`), không lệch tâm chân giữa các frame.
  - Khai báo rõ `fps`, `frame_count`, `columns`, `rows`, `frame_size`, `loop` trong metadata.

---

## 6. TextureAtlas & UI NinePatchRect

- **TextureAtlas**:
  - Gom các icon/decoration/effect nhỏ chung nhóm vào 1 sheet (tối đa `2048×2048` để tối ưu GPU Android phổ thông).
  - Khai báo `atlas_region: { "x", "y", "w", "h" }` trong `data/asset_registry.json`. `AssetRegistry` tự tạo `AtlasTexture` dùng chung texture gốc trong VRAM.
- **UI NinePatchRect**:
  - Dùng `type: "ui_ninepatch"` và khai báo `nine_patch_margins: { "left", "top", "right", "bottom" }`.
  - Đảm bảo `left + right < size.w` và `top + bottom < size.h`.
  - Tích hợp qua `UINinePatchHelper.configure_nine_patch()` để giữ góc bo sắc nét trên mọi tỷ lệ màn hình Android.

---

## 7. Quy tắc Import Texture trong Godot 4

- **Chất lượng HD & Filtering**:
  - `rendering/textures/canvas_textures/default_texture_filter = 1` (**Linear filtering**).
  - `process/size_limit = 0` — **Không bao giờ tự động resize** làm mất chi tiết artwork.
- **Tối ưu VRAM cho Android**:
  - `rendering/textures/vram_compression/import_etc2_astc = true`.
  - Background / Terrain / Building lớn: dùng `VRAM Compressed` (ETC2/ASTC) + bật `Mipmaps` khi camera zoom nhỏ để tránh răng cưa.
  - UI / NinePatch / Icon nhỏ: dùng `Lossless` (hoặc WebP lossless) và tắt `Mipmaps`.
  - `detect_3d/compress_to = 0` (vì dự án thuần 2D/2.5D).
- **Tải theo nhu cầu (Lazy Loading)**:
  - `AssetRegistry` chỉ tải resource khi được gọi (`ResourceLoader.load(..., CACHE_MODE_REUSE)` hoặc `request_threaded_load()`), **không load toàn bộ asset lúc khởi động**.

---

## 8. Metadata Schema (`data/asset_registry.json`)

Ví dụ khai báo các loại asset trong `data/asset_registry.json`:

```json
{
	"id": "bld_hot_spring_lv1",
	"type": "building",
	"path": "res://assets/buildings/bld_hot_spring_lv1.png",
	"building_id": "hot_spring",
	"level": 1,
	"size": { "w": 640, "h": 480 },
	"anchor": { "x": 0.5, "y": 1.0 },
	"foot_margin_px": 24.0,
	"scale": { "x": 1.0, "y": 1.0 }
}
```

Ví dụ sprite sheet nhân vật:

```json
{
	"id": "chr_capybara_walk_south_east",
	"type": "character",
	"path": "res://assets/characters/chr_capybara_walk_south_east.png",
	"size": { "w": 1024, "h": 256 },
	"anchor": { "x": 0.5, "y": 1.0 },
	"foot_margin_px": 12.0,
	"scale": { "x": 1.0, "y": 1.0 },
	"animation": {
		"state": "walk",
		"direction": "south_east",
		"columns": 4,
		"rows": 1,
		"frame_count": 4,
		"frame_size": { "w": 256, "h": 256 },
		"fps": 8.0,
		"loop": true
	}
}
```

Ví dụ UI NinePatch:

```json
{
	"id": "ui_9p_wood_panel",
	"type": "ui_ninepatch",
	"path": "res://assets/ui/ui_9p_wood_panel.png",
	"size": { "w": 128, "h": 128 },
	"anchor": { "x": 0.5, "y": 0.5 },
	"scale": { "x": 1.0, "y": 1.0 },
	"nine_patch_margins": { "left": 24, "top": 24, "right": 24, "bottom": 24 }
}
```

---

## 9. Quy trình tích hợp & kiểm tra Asset

1. Đội artwork xuất file đúng định dạng, kích thước và tên `snake_case` vào đúng thư mục trong `assets/`.
2. Mở project bằng Godot Editor để tạo `.import` theo đúng quy tắc mục 7.
3. Đăng ký metadata vào `data/asset_registry.json`.
4. Chạy công cụ kiểm tra asset trước khi commit:
   ```powershell
   Godot_v4.4.1-stable_win64_console.exe --headless --path . --script res://tests/validate_assets.gd
   ```
5. Sử dụng `AssetRegistry.apply_to_world_layer()`, `AssetRegistry.apply_to_building_slot()`, `CharacterAnimationBuilder`, và `UINinePatchHelper` để gắn vào scene mà không hardcode đường dẫn.
