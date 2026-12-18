# YUMORI — PHASES B2–B6 STAFF INTEGRATION & QA REPORT

- **Nhánh / Mốc cơ sở:** `dev` (`HEAD = 055318248a255f8739db9f156369fe9537f0e5e4`, xây tiếp trên bản B1 đã nghiệm thu trong working tree; không tự commit/push; không đánh dấu B7, C hay D).
- **Engine & Renderer:** Godot `4.4.1.stable` (`49a5bc7b6`), OpenGL `3.3.0` Compatibility (`NVIDIA GeForce RTX 3050 Ti Laptop GPU`, Windows 11).
- **Bảng độ phủ đầy đủ:** [COVERAGE_B2_B6.csv](file:///d:/Project/yumori/docs/b2_b6/COVERAGE_B2_B6.csv)

---

## 1. Xác minh Tài nguyên (34 PNG mới + 6 dải tái dùng)

- **34 / 34 PNG mới (`Yumori-B2-B6/manifest.csv`):** Đã kiểm tra SHA-256 khớp 100%, kích thước chuẩn `1024×256` RGBA (`4 × 256×256`, `136` frame), `0` xung đột với 6 PNG B1. Chỉ chép từng file PNG vào `res://assets/concept_a/staff/` (tổng `40` PNG trong `staff/`: `6` B1 + `34` B2–B6), không import HTML/CSV/ART_PROMPTS vào `assets/`.
- **6 dải tái dùng + 1 tham khảo (`Yumori-B2-B6/REUSE.csv`):** Đã kiểm tra SHA-256 trong `res://assets/concept_a/animals/` khớp 7/7 (100%): `chr_cat_walk`, `chr_cat_prep`, `chr_cat_work`, `chr_cat_serve`, `chr_bear_walk`, `chr_bear_serve` (`reuse`), và `chr_bear_pour` (`reference_only` — không gán runtime cho `bear_tea.pour`).
- **Bảo toàn nền tảng:** Giữ nguyên toàn bộ `200` sheet khách & cache A7 (`GuestAnimationManifest`), toàn bộ hành động B1, save v3, kinh tế `BigNumber`, vàng/tim, thời lượng dịch vụ, nâng cấp và UI.

---

## 2. Kiến trúc & Tích hợp B2–B6

- **Registry dùng chung riêng cho nhân viên ([staff_animation_registry.gd](file:///d:/Project/yumori/scripts/systems/staff_animation_registry.gd)):** Quản lý 8 role (`cat_ramen`, `bear_tea`, `rabbit_spa`, `bear_spa`, `rabbit_inn`, `tanuki_shop`, `otter_shrine`, `otter_mill`), cắt `AtlasTexture` 4 ô `256×256` (`filter_clip = true`), neo `(128, 241)` (`foot_margin = 15 px`), cache đúng **8 `SpriteFrames` dùng chung** (`cached_textures = 40`, `cached_sprite_frames = 8`, `cache_builds = 8`), hỗ trợ đầy đủ 4 chế độ playback (`blink_once`, `once`, `pingpong_once` 7 khung `0-1-2-3-2-1-0`, `while_active`).
- **Nhân viên đi lại thật ([staff_actor_3d.gd](file:///d:/Project/yumori/scripts/master_world/staff_actor_3d.gd)):** Bổ sung `setup_staff_role()` nối thẳng vào `StaffAnimationRegistry` (giải quyết dứt điểm việc cache khách chỉ có 10 action không có `prep`/`work`/`serve`), hỗ trợ `blink_once` lệch nhịp, callback từng frame (`on_frame_cb`) và token hủy (`_work_token`).
- **Nhân viên cơ sở ([facility_staff_actor_3d.gd](file:///d:/Project/yumori/scripts/a2/facility_staff_actor_3d.gd)):** Thay thế toàn bộ sprite tĩnh cũ (`chr_<species>_idle` của khách) ở các công trình phụ & chuyên biệt, gắn chặt từng pha vào lượt khách thật (`visit_id`, `guest_id`, `slot_idx`) thay cho `busy_until`, đảm bảo mỗi vị trí chỉ có duy nhất 1 nhân viên.
- **Tích hợp theo từng đợt:**
  - **B2 (`food_stall`, `food_stall_2` — `cat_ramen`):** `walk` → `prep` → `work` → `serve` → `pass` (tô F0–2 trong tay, F3 đặt lên bàn, không nhân đôi tô) → khách `eat` → `clear` (F1 nhận tô rỗng ẩn tô bàn) → `wipe` (khăn xanh). Giữ nguyên lối hông, cửa trượt và va chạm bếp/quầy.
  - **B3 (`tea_house`, `tea_house_2` — `bear_tea`):** `walk` → `brew` → `serve` (khay+ấm+chén trong dải) → `pour` (tay trống gắn đúng 1 ấm rời `tea_kettle_hinged` theo bản lề + tia trà `water/tea_stream` vào chén, ẩn ấm bàn pha ở `tea_house_2`) → `give` (chén F0–2 trên tay ẩn chén bàn, F3 đặt chén đầy) → `bow` (`pingpong_once`) → `clear` (ẩn chén từ F0).
  - **B4 (`massage_house` `rabbit_spa`, `massage_house_2` `bear_spa`, `guest_house`/`guest_house_2` `rabbit_inn`):** Massage chỉ hoạt động khi có khách (`towel` → `massage` sát vai ghế thật → `clean` sau khách cuối, không massage khoảng trống); Ryokan trải `linen → bed → pillow` trên hiên thoáng cạnh bậc thang đối diện khách ngủ (không bị cầu thang che, không phủ chăn lên khách đang nằm).
  - **B5 (`souvenir_shop` `tanuki_shop`, `souvenir_shop_2` `otter_shrine`):** `wrap → give (F0–2 quà/bùa, F3 nhả) → bow` (`pingpong_once` cho Tanuki, `once` cho Rái cá vì F3 đã đứng lên). Dừng `receive` của khách trước `ticket_handover_frame` để khách không bao giờ hiện vé vàng lễ tân thay bùa/quà.
  - **B6 (`Buildings/Watermill_A1` — `otter_mill`):** Đứng tại bờ cỏ khô bên phải trước tường đá cối nước (`Vector3(0.72, 0.02, 0.56)`), hoàn toàn ngoài vùng cánh bánh xe quay và cao hơn lan can cầu; lịch cục bộ `idle → inspect → repair → oil → idle`; `WatermillWheelHinge` giữ nguyên quay liên tục; `0` giao dịch/hàng đợi/thu nhập.

---

## 3. Kết quả Kiểm thử (Phân tách rõ các tầng xác minh)

### 3.1. Kiểm thử tự động máy tính (Headless, Godot 4.4.1, `--fixed-fps 24`, cô lập `APPDATA` từng test)
- **Lệnh chạy chính:**
  `Godot.exe --headless --fixed-fps 24 --path D:\Project\yumori --script res://tests/<file>.gd`
- **Tổng kết toàn bộ `tests/*.gd`:** **`43 / 43` PASS (`FAIL = 0`)**:
  - [test_b2_b6_staff.gd](file:///d:/Project/yumori/tests/test_b2_b6_staff.gd): **`288` checks PASS, `10` payments, `cache = { cached_textures: 40, cached_sprite_frames: 8, cache_builds: 8, cache_hits: 30 }`, `0 B` stderr**.
  - [test_b1_staff.gd](file:///d:/Project/yumori/tests/test_b1_staff.gd): **`225` checks PASS, `13` payments, `0 B` stderr**.
  - [test_a7_guest_animation_qa.gd](file:///d:/Project/yumori/tests/test_a7_guest_animation_qa.gd): **`740 / 740` PASS, `0 B` stderr**.
  - [test_a1_slice_and_service.gd](file:///d:/Project/yumori/tests/test_a1_slice_and_service.gd): **PASS, `0 B` stderr** (`staff_walked=21.8m`, `bear_walked=6.1m`, `saw_stream=true`).
  - [test_quick_upgrade_and_completion.gd](file:///d:/Project/yumori/tests/test_quick_upgrade_and_completion.gd): **PASS (`departed=4, distinct=16, despawns=0`), `0 B` stderr**.
  - [test_guest_distribution_and_polish.gd](file:///d:/Project/yumori/tests/test_guest_distribution_and_polish.gd): **PASS (`visited=12/12`, `main=10, east=2`, `wip=0`), `0 B` stderr**.
  - [test_a2_production_world.gd](file:///d:/Project/yumori/tests/test_a2_production_world.gd): **PASS (`4/4` bridge, `0.0000` err), `0 B` stderr**.
  - [test_simulation_stress.gd](file:///d:/Project/yumori/tests/test_simulation_stress.gd): **PASS (`wip=0, stuck=0, despawns=0, bridge_main=2, bridge_east=5`), `0 B` stderr**.
  - [verify_a2_balance.gd](file:///d:/Project/yumori/tests/verify_a2_balance.gd) & [test_a2_concept.gd](file:///d:/Project/yumori/tests/test_a2_concept.gd) & 33 bài còn lại: **PASS** (chỉ có 2 cảnh báo có chủ đích ở `test_animal_system.gd` và `test_save_migration.gd`).

### 3.2. Quan sát GPU thực tế (OpenGL 3.3.0 Compatibility, `720×1280` & `720×1600`)
- **Boot F5 thật (`180` frame):** Cả `720×1280` và `720×1600` đạt **`EXIT = 0, 0 B` stderr**.
- **Chụp trực quan toàn bộ B2–B6 (`38` PNG/độ phân giải):** Lưu ngoài repo tại `%TEMP%\yumori_b2_b6\gpu1280\` và `%TEMP%\yumori_b2_b6\gpu1600\` (`checks=288, failures=[], 0 B stderr`).
- **Điểm phát hiện & đã sửa ngay nhờ soi ảnh GPU:**
  1. `rabbit_inn` ban đầu bị bậc thang đá Ryokan che thân → chuyển ra hiên thoáng cạnh bậc thang đối diện khách ngủ (đã xác nhận lộ toàn thân trong `b4_guest_house_bed.png`).
  2. `otter_mill` ban đầu bị lan can cầu che nhẹ chân → dịch lên bờ cỏ khô `Vector3(0.72, 0.02, 0.56)` trước nền đá cối nước (đã xác nhận lộ trọn đôi chân, búa và bình dầu trong `b6_watermill_repair.png` & `b6_watermill_oil.png`).
  3. `bear_spa` ở `massage_house_2` ban đầu hơi khuất sau mái `tea_house_2` → dịch sang cạnh vai phải khách (đã xác nhận lộ toàn thân trong `b4_massage_house_2_massage.png`).

### 3.3. Phần chưa kiểm chứng & Vấn đề còn lại
- **Thiết bị Android vật lý:** **CHƯA KIỂM CHỨNG** (không có máy Android kết nối; mới kiểm chứng `720×1280`, `720×1600` và GL Compatibility trên GPU desktop).
- **Asset thiếu:** `0` trong phạm vi B2–B6 (toàn bộ 34/34 sheet mới + 6/6 dải tái dùng đều hợp lệ).
- **Chưa đánh dấu xong B7, C hay D:** Theo đúng lộ trình, Phase B7 (đồng bộ tổng thể & kiểm thử toàn khu), C1–C6 và D chưa thực hiện.
- **Thư mục nguồn `Yumori-B2-B6/`:** Còn trong workspace (chưa xóa/di chuyển vì không xóa file người dùng; không đưa vào commit game).
