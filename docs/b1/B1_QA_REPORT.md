# YUMORI — PHASE B1 QA & INTEGRATION REPORT (Nhân viên Lễ tân & Khu tắm)

- **Nhánh / Mốc cơ sở:** `dev` — `HEAD = 055318248a255f8739db9f156369fe9537f0e5e4` (`feat(animation): integrate and validate all 20 guest species across resort services`, khớp `origin/dev`).
- **Engine & Renderer:** Godot `4.4.1.stable` (`49a5bc7b6`), OpenGL `3.3.0` Compatibility (`NVIDIA GeForce RTX 3050 Ti Laptop GPU`, Windows 11).
- **Trạng thái Git:** Giữ toàn bộ thay đổi ở working tree nhánh `dev` (chưa commit, chưa push; giữ nguyên `docs/a7/COVERAGE.csv.import`).

---

## 1. Đối chiếu F5 Boot, Tài nguyên & Báo cáo A7

- **Luồng F5 thực tế:** `project.godot` (`run/main_scene = res://scenes/boot/boot.tscn`) → `scripts/core/boot.gd` (`GameManager.initialize_app()`) → `SceneManager.MAIN_SCENE_PATH = res://scenes/a2/concept_a_slice.tscn`.
- **Bảo toàn nền tảng A1–A7:** Giữ nguyên toàn bộ `200` sheet khách (`800` frame), `data/guest_animation_manifest.json`, shared cache `GuestAnimationManifest`, save v3, kinh tế `BigNumber`, công thức vàng/tim, nâng cấp nhanh, và UI.
- **Đính chính đối chiếu 8 PNG ngoài manifest khách trong `assets/concept_a/animals/` tại mốc `0553182`:**
  - Báo cáo A7 cũ từng ghi nhầm tên là `chr_staff_bear_*`, `chr_staff_cat_*`, `chr_staff_otter_desk`.
  - Đối chiếu trực tiếp trên ổ đĩa tại mốc `0553182`, 8 PNG ngoài 200 sheet khách thực tế là: `chr_bear_pour.png`, `chr_bear_serve.png`, `chr_cat_prep.png`, `chr_cat_serve.png`, `chr_cat_work.png`, `chr_reception_bow.png`, `chr_reception_walk.png`, `chr_tanuki_soup.png`.
- **Xác minh 6 PNG nhân viên B1 (`assets/concept_a/staff/`) đối chiếu SHA-256 với [manifest.csv](file:///d:/Project/yumori/docs/b1/manifest.csv):** **6 / 6 khớp 100%** và đã kiểm tra trực quan toàn bộ 4 frame mỗi sheet:
  - `chr_staff_otter_idle.png` (`ea77a007...`), `chr_staff_otter_handover.png` (`a8f1c069...`) — rái cá kimono hồng hoa đào khớp tuyệt đối với `chr_reception_bow.png`.
  - `chr_staff_rabbit_idle.png` (`f1420e75...`), `chr_staff_rabbit_prepare.png` (`d6df9276...`), `chr_staff_rabbit_care.png` (`ef1c254b...`), `chr_staff_rabbit_clean.png` (`6d3bf060...`) — thỏ kimono xanh ngọc, tạp dề kem, băng đô trắng.

---

## 2. Hoàn thiện Lễ tân (2 quầy) & Khu tắm (2 hồ chung + 3 bồn tre)

### 2.1. Lễ tân (`reception`, `reception_2`)
- **Dữ liệu kinh tế giữ nguyên:** `staff_id = "staff_bear_reception"` trong `data/buildings.json` không bị thay đổi.
- **Hiển thị & nhịp chớp mắt:** Cả 2 quầy dùng rái cá kimono hồng (`chr_reception_bow.png` + `chr_staff_otter_idle.png` + `chr_staff_otter_handover.png`), lệch cả pha ban đầu (`_idle_time`) lẫn chu kỳ chớp mắt (`_idle_period` theo vị trí quầy, `5.4–6.7 s`) nên hai quầy không bao giờ chớp mắt trùng nhịp.
- **Trao vé đồng bộ & chỉ có đúng 1 vé:**
  - Khách đứng đối diện nhân viên (`flip_h = true`), đọc đúng `ticket_handover_frame` từ manifest (`shiba = 1`, `bear = 1`, 18 loài còn lại `= 2`).
  - **Sửa chiều sâu chuyển vé (`scripts/master_world/reception_booth_3d.gd`):** Qua kiểm tra ảnh GPU bản nháp (`final1280/reception_capybara_transfer.png`), phát hiện ở loài `ticket_handover_frame = 2` (18/20 loài), vé rời từng có `z ≈ 0.43 < desk.z (0.60)` nên bị mặt gỗ quầy che khuất đầu pha chuyển vé. Đã chiếu điểm cầm vé (`grip`) dọc tia nhìn trực giao `-35°` ra `z = 0.66 > 0.60` (`y = 1.48`) với vòng cung nhẹ `+0.14` theo `z` → vé hiện rõ 100% suốt đoạn `offer → transfer` cho mọi loài và ẩn đúng khung hình `ticket_handover_frame` khi vé trên tay khách xuất hiện.
  - **An toàn kinh tế & callback:** Thưởng được trả duy nhất tại tín hiệu `ticket_issued` (không dùng `animation_finished`). Callback ẩn vé kiểm tra `r_booth.current_visit_id == visit_id` nên callback cũ không bao giờ làm mất vé lượt mới.

### 2.2. Khu tắm (`main_onsen`, `main_onsen_2`, `private_bath`, `private_bath_2`, `private_bath_3`)
- `staff_id` trong `data/buildings.json` giữ nguyên rỗng; 5 nhân viên thỏ áo xanh (`scripts/a2/bath_attendant.gd`) là lớp hiển thị cục bộ gắn dưới `built_vis` (chỉ hiện khi công trình mở khóa, không phát sinh chi phí thuê), lệch pha/chu kỳ chớp mắt giữa 5 điểm.
- Trạng thái theo ghế thực tế (`welcome` / `depart` từ occupancy, không lấy từ hàng chờ):
  - Mời khăn (`prepare → care`) lần lượt cho từng khách trong hồ đầy (tự tăng nhịp `rush = 1.65` để phục vụ kịp 4/4 khách ở `main_onsen`).
  - Chỉ lau bồn (`clean`) sau khi khách cuối rời đi (hoặc hủy khi đang ngâm), và **ngắt `clean` sang `prepare` ngay lập tức** khi đón khách mới.
- **Vị trí & độ ngập nước:**
  - Giữ nguyên hàng rào tre lùi (`left_z = -1.57` ở `private_bath_2`), xô/rổ tránh chân thỏ và giữ nguyên offset tắm từng loài ở 3 bồn tre.
  - Hai khách tại `main_onsen_2` đứng tại 2 vị trí tách biệt (`side = ±0.75`, khoảng cách thực `>= 1.0 m`).
  - **Sửa mực nước `main_onsen_2` (`scripts/a2/concept_slice.gd`):** Bản nháp đặt `soak_world.y = +0.14` cao hơn mặt nước (`y = 0.06`) khiến loài không vẽ sẵn gợn nước như Capybara ngồi nổi cả thân dưới trên mặt nước. Đã hạ `soak_world.y = -0.26` + bật `set_waterline_submersion(true, 0.29)` (tắt lại khi rời/hủy), đồng nhất với `main_onsen` (`seat_y = -0.30` dưới mặt nước `y = 0.08`).

### 2.3. Kiểm soát slot lễ tân, hủy lượt, despawn & `destination_commanded`
- Quầy lễ tân phụ `reception_2` thống nhất `1` service slot (giống `reception`, 1 nhân viên tiếp 1 khách, khách sau vào hàng chờ `QUEUE`).
- Người được promote đến khi quầy còn đang `busy` sẽ chờ `ready_for_next_guest` thay vì trượt xuống timer thường hoặc cắt ngang khách trước.
- **Sửa rò rỉ one-shot sau phát vé (`scripts/a2/concept_slice.gd`):** Khi khách bị đổi mục tiêu (`destination_commanded`) hoặc rời cảnh **sau** lúc `ticket_issued` (trong pha one-shot `receive` / `happy` khi `_guest_active_plan` đã xóa), `_cancel_post_service_handover()` hủy ngay `animal.cancel_one_shot()` và ẩn vé rời nếu vẫn khớp `visit_id`, tránh callback cũ cướp điều khiển khách hoặc treo vé thừa. Đã thêm guard `desk != null` trong `_begin_facility_service()`.

---

## 3. Điều tra Regression `test_guest_distribution_and_polish.gd` (A/B với `dev` gốc `0553182`)

Thực hiện chạy đối chiếu lặp cùng điều kiện (`--headless --fixed-fps 24`, cô lập `APPDATA` từng lượt, KHÔNG hạ ngưỡng test, KHÔNG ép tuyến, KHÔNG đổi cân bằng) giữa working tree B1 hiện tại và worktree sạch tại `0553182`:

| Nhóm kiểm chứng | Số lượt | Kết quả | Thống kê `east` crossing (75s) | Ghi chú |
|---|---:|---|---:|---|
| B1 hiện tại — `test_guest_distribution_and_polish.gd` (đợt 1 + đợt A/B + full 42) | **16** | **16 / 16 PASS (`FAIL = 0`)** | Trung bình **5.13** (`min=2, max=9`) | `visited = 12/12` cả 16/16 lượt, `wip = 0`, `bridge_q = 0`, `despawns = 0` |
| `dev` gốc `0553182` — `test_guest_distribution_and_polish.gd` | **10** | **9 / 10 PASS, 1 / 10 FAIL** | Trung bình **3.30** (`min=1, max=6`) | Lượt `[7]` thất bại đúng cùng lỗi `crossings={ "main": 10, "east": 1 }`, `visited=12/12` |
| B1 hiện tại — `test_a2_production_world.gd` | **6** | **6 / 6 PASS (`FAIL = 0`)** | — | 4-way bridge stress `4/4`, `max_elev_err = 0.0000`, `max_rail_err = 0.0000` |
| B1 hiện tại — `test_simulation_stress.gd` | **4** | **4 / 4 PASS (`FAIL = 0`)** | — | `walk_in_place = 0 (0.00%)`, `stuck_recoveries = 0`, `unexpected_despawns = 0` |

**Kết luận nguyên nhân:** Lỗi `east = 1` ở lần chạy cuối của bản nháp không phải regression do B1 gây ra, mà là phương sai đuôi RNG tự nhiên (~5–10%) đã tồn tại sẵn từ `dev` gốc `0553182` (trong 12 công trình mở khóa của bài test chỉ có `massage_house` ở bờ Đông Bắc qua `Bridge_East_Wood`, còn `FacilityRegistry3D` và `scenic_pool` dùng `randomize()`). B1 thực tế còn tăng nhẹ lưu lượng trung bình qua cầu Đông (`5.13` vs `3.30`).

---

## 4. Kết quả Kiểm thử Mới Nhất (Phân tách rõ các tầng xác minh)

| Tầng xác minh | Trạng thái | Chi tiết thực tế |
|---|---|---|
| **1. Kết quả bản nháp trước đó (lịch sử)** | Đối chiếu xong | Bản nháp Codex đạt `41/42`, `test_b1_staff.gd = 202` checks, `test_guest_distribution_and_polish.gd` bị `east = 1`; ảnh `final1280` từng bị trùng khung hình ở `private_bath_2/3`, bị che vé Capybara ở pha `transfer`, và Capybara nổi trên mặt nước ở `main_onsen_2`. |
| **2. Test Headless mới (42/42, cô lập `APPDATA`, `--fixed-fps 24`)** | **42 / 42 PASS (`FAIL = 0`)** | `test_b1_staff.gd`: **225 kiểm tra PASS, 13 thanh toán, 0 lỗi, `0 B` stderr** (đã thêm kiểm tra lệch nhịp chớp mắt, tách 2 vị trí `main_onsen_2`, ngắt `clean` khi có khách mới, redirect sau phát vé). `test_a7_guest_animation_qa.gd`: **740/740 PASS, `0 B` stderr**. `40/42` bài `0 B` stderr (2 bài còn lại là cảnh báo có chủ đích của `test_animal_system.gd` và `test_save_migration.gd`). |
| **3. GPU Desktop OpenGL 3.3 Compatibility (720×1280 & 720×1600)** | **PASS (`EXIT=0, 0B stderr`)** | Boot F5 thật `180` frame ở cả `720×1280` và `720×1600` đạt `EXIT=0, 0B stderr`. Chạy `test_b1_staff.gd` trên GPU chụp đủ **35 PNG/độ phân giải** tại `%TEMP%\yumori_b1\verify1280` và `%TEMP%\yumori_b1\verify1600` (`checks=219, payments=13, failures=[], 0B stderr`). Đã mở kiểm tra trực quan toàn bộ 7 điểm (trống, đông, chuyển vé Capybara/Shiba/Bear, mời khăn, lau bồn, ngập mực nước `main_onsen_2`). |
| **4. Thiết bị Android vật lý** | **CHƯA KIỂM CHỨNG** | Chưa kết nối thiết bị Android thật trên máy desktop Windows này; mới xác minh tỷ lệ `9:16` (`720×1280`), `20:9` (`720×1600`) và GL Compatibility trên GPU máy tính. |

---

## 5. Hạn chế & Ghi nhận còn lại

1. **Thiết bị Android thật:** Chưa chạy kiểm thử cảm ứng/hiệu năng trên máy Android vật lý.
2. **Độ ổn định RNG của `test_guest_distribution_and_polish.gd`:** Do bản thân test dùng seed ngẫu nhiên `randomize()` và chỉ có 1 công trình ở phía Đông Bắc, vẫn tồn tại xác suất đuôi nhỏ (~5–10%, đã chứng minh trên `dev` gốc `0553182`) rơi vào `east = 1` nếu chạy hàng chục lượt — chưa sửa bài test theo đúng quy định không hạ ngưỡng hay ép tuyến.
3. **Âm thanh có bản quyền & các đợt nhân viên B2–B6:** Nằm ngoài phạm vi B1, chưa triển khai.
