# Yumori D5.7.8.2 — Asset Request List

Danh sách artwork còn thiếu phát hiện trong quá trình dựng lại hệ thống nội thất & chỗ ngồi 2D (D5.7.8.2). Tất cả asset bên dưới giữ nguyên phong cách **Cozy Japanese animal onsen resort** (minh họa vẽ tay, viền nâu ấm mềm, bảng màu pastel ấm).

---

## 1. Sprite khách ngồi / ăn / uống góc nhìn sau lưng (Back-3/4 View)

Hiện tại toàn bộ 20 loài trong `data/guest_animation_manifest.json` chỉ có góc nhìn 3/4 phía trước (trái/phải bằng `flip_h`). Khi ngồi tại 3 ghế đẩu mặt trước quầy mì (`food_stall`, `food_stall_2`), khách hướng về quầy bằng tư thế 3/4 trước để tránh quay lưng vô lý, nhưng chưa có sprite lưng quay về camera.

| Thuộc tính | Chi tiết |
| :--- | :--- |
| **Tên file** | `assets/concept_a/guests/chr_<species>_eat_back.png` và `chr_<species>_sit_back.png` (cho 20 loài: `shiba`, `capybara`, `rabbit`, `otter`, `tanuki`, `cat`, `bear`, `hamster`, `duck`, `squirrel`, `hedgehog`, `fox`, `red_panda`, `panda`, `koala`, `deer`, `penguin`, `arctic_fox`, `polar_bear`, `lop_rabbit`) |
| **Kích thước** | `1024 × 256 px` (spritesheet ngang 4 frame, mỗi frame `256 × 256 px`) |
| **Pivot** | Bottom-center (`x = 128 px`, `y = 241 px`, `foot_margin_px = 15`) |
| **Hướng nhìn** | 3/4 quay lưng lên trên (hướng mặt về phía quầy ăn ở phía Bắc/trên màn hình) |
| **Công dụng** | Tư thế ngồi ghế đẩu ăn mì đối diện quầy (`food_stall`, `food_stall_2`) để nhân vật hướng thẳng vào bếp mì một cách tự nhiên nhất |
| **Layer** | `WorldYSort` (trên ghế đẩu `foot_y_bias = -6`, trước quầy mì) |
| **Ảnh tham chiếu** | [06_ramen_3guests.png](06_ramen_3guests.png), [10_expanded_ramen.png](10_expanded_ramen.png) |
| **Nền trong suốt** | **Bắt buộc** PNG RGBA nền trong suốt hoàn toàn, không viền trắng/đen, không vẽ bóng nền cố định |

---

## 2. Quầy pha trà gỗ chữ nhật riêng (Tea Brew Counter)

Hiện tại `tea_house` và `tea_house_2` đã loại bỏ hoàn toàn `service_table.png` (vốn có sẵn tô mì + đũa vẽ cứng trên mặt bàn) và dùng bàn trà tròn `assets/master_world/dining/table.png` sạch sẽ. Bổ sung một quầy pha trà gỗ thấp hình chữ nhật riêng sẽ phân biệt rõ khu pha trà của nhân viên Gấu với bàn tròn chabudai của khách.

| Thuộc tính | Chi tiết |
| :--- | :--- |
| **Tên file** | `assets/concept_a/tea/tea_brew_counter.png` |
| **Kích thước** | `512 × 384 px` |
| **Pivot** | Bottom-center (`x = 256 px`, `y = 352 px`) |
| **Hướng nhìn** | Isometric 3/4 từ trên xuống (khớp góc camera `basis_y.y = 0.819`) |
| **Công dụng** | Quầy chuẩn bị trà phía sau bên trái trong `WalkableTeaPavilion3D` (`tea_house`) và `TeaGazebo2_A2` (`tea_house_2`), đặt ấm trà sắt, hộp matcha, chổi chasen và khay gỗ lên mặt bàn |
| **Layer** | `WorldYSort` (trước nhân viên Gấu `Staff2D_tea_house`, sau các prop ấm trà `foot_y_bias = +10`) |
| **Ảnh tham chiếu** | [01_tea_empty.png](01_tea_empty.png), [03_tea_2guests.png](03_tea_2guests.png) |
| **Nền trong suốt** | **Bắt buộc** PNG RGBA nền trong suốt hoàn toàn, mặt bàn trống sạch (không vẽ sẵn bát mì hoặc đồ ăn) |

---

## 3. Bộ tách trà & bánh wagashi nhỏ đặt bàn khi có khách (Optional Polish)

| Thuộc tính | Chi tiết |
| :--- | :--- |
| **Tên file** | `assets/concept_a/tea/prop_tea_set_served.png` |
| **Kích thước** | `256 × 256 px` |
| **Pivot** | Bottom-center (`x = 128 px`, `y = 224 px`) |
| **Hướng nhìn** | Isometric 3/4 |
| **Công dụng** | Hiển thị khay bánh wagashi + đĩa lót nhỏ trên bàn chabudai cho từng chỗ ngồi khi khách đang dùng dịch vụ (không lặp tách trà vì sprite `drink` của 20 loài đã cầm sẵn tách trên tay) |
| **Layer** | `WorldYSort` (`foot_y_bias = +10`, nằm trên bề mặt bàn trà) |
| **Ảnh tham chiếu** | [03_tea_2guests.png](03_tea_2guests.png), [debug_tea_anchors.png](debug_tea_anchors.png) |
| **Nền trong suốt** | **Bắt buộc** PNG RGBA nền trong suốt hoàn toàn |
