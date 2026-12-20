# Yumori D5.5.6.1 — Animation toàn thân cho sáu khách VIP

Làm trên dev ở D:/Project/yumori. Mốc tham chiếu 128d99a. Đọc git status, HEAD mới nhất, AGENTS.md nếu có, docs/PROGRESS.md, data/vip_guests.json, data/guest_animation_manifest.json, scripts/managers/vip_visitors.gd và scripts/a2/concept_slice.gd. Tìm đường khởi tạo HybridAnimal3D, GuestAnimationManifest, cache SpriteFrames và mã xử lý bồn tắm thực tế trước khi sửa. Không reset, commit, push, phát hành, xóa dữ liệu hay ghi đè thay đổi đang có.

## Kiểm kê và chuẩn bị

Nhận một ZIP tổng hoặc sáu ZIP con. Nếu nhận 6 ZIP thì tự hợp nhất ở thư mục tạm ngoài repo. Giữ một bản prompt chung. Không cần người dùng tự tách ảnh. Các ZIP đã có sprite sheet hoàn chỉnh. Không dùng lại các atlas 4×5, gói handoff cũ hoặc bộ Hana đã tải riêng trước đây.

Đối chiếu 6 data/vip_<tên>_animation.json và 60 PNG theo texture_path. Chỉ nhập assets/vip/<tên>/ và sáu JSON, không đưa ZIP, preview, hướng dẫn vào game. Kiểm tra alpha và 1024×256, 4 ô 256×256 trên 1 hàng, đọc từ trái sang phải, hướng phải mặc định, pivot (128,241). Import lossless theo thỏ A2 và giữ viền sạch. Thiếu file thì báo đúng ID/action. Không ghi đè ảnh gốc của loài, chân dung VIP hay charm.

| VIP | Loài gốc | Thư mục |
|---|---|---|
| vip_hana | rabbit | hana |
| vip_mugi | cat | mugi |
| vip_kaede | shiba | kaede |
| vip_akari | fox | akari |
| vip_yuzu | capybara | yuzu |
| vip_nagi | penguin | nagi |

## Tích hợp

1. Chỉ đổi ngoại hình của đúng guest đã được _vip.consider chọn, tại _mark_vip hoặc điểm tương đương sau khi tạo actor. Giữ species_id cho logic game. Dùng khóa cache variant riêng theo VIP, lazy-load và chia sẻ SpriteFrames bất biến, không sửa resource chung của khách thường. Không cấp phát lại từng frame. Preflight tên action, kích thước và metadata trước khi swap. Fallback bộ gốc an toàn và log một lần nếu thiếu. Không để trạng thái nửa gốc nửa VIP.
2. Hỗ trợ idle, walk, sit, happy, receive, drink, eat, bath, massage, sleep theo FPS/loop/event của JSON. Giữ animation, index, frame_progress, playing, speed_scale, flip_h, pixel_size, offset, layer, transform, shader, mặt nạ nước và callback. Không gọi lại logic hoàn tất dịch vụ khi đổi hình. happy/receive chạy một lần. Mốc ticket_handover_frame = 2 đếm từ 0. Giữ quy tắc receive → happy của souvenir để tránh hiện vé lễ tân nhầm. Kiểm tra trùng chén, bánh, gối, vé và props môi trường.
3. Giữ tạo hình tới khi VIP rời world, kể cả khi marker ẩn hoặc đã được trả thưởng. Khôi phục sprite trước khi actor được tái sử dụng. Cleanup khi despawn, load, teardown, không giữ reference đã giải phóng. Không thay đổi RNG, lịch spawn, điều hướng, tốc độ, hàng chờ, cầu, vị trí ghế, save, giao dịch, điểm thưởng, xác suất hoặc sổ 20 loài.
4. Kiểm tra riêng căn chân khi đi trái/phải, độ cao của charm khi zoom, bóng, bồn công cộng và private bath vì silhouette thay đổi. Nếu cần chỉnh offset hiển thị, chỉ áp dụng cho VIP/action tương ứng. Không thay va chạm, kéo giãn sprite hay bẻ hình để giả lập chuyển động.

## Kiểm thử gọn

Kiểm tra tự động 6×10 sheet, 240 frame có alpha và nội dung, đối chiếu metadata với loài nền. Test cùng lúc một khách thường và VIP cùng loài, đổi hành vi không mất nhịp, cache không lẫn, fallback, reload world hai lần. Chạy qua 10 động tác từng VIP trong inspector và một lượt thực có qua cầu, trả tiền đúng một lần, marker, nhận quà. Dùng save test cô lập. Kiểm tra dáng đi, tay cầm vé, tai, cánh, đuôi, khăn, quả yuzu và đường nước. Báo chính xác action/frame nếu còn rung hoặc lệch. Không chạy full regression, không export APK. Tách lỗi freed-lambda-capture và cảnh báo tài nguyên đã có ở baseline khỏi lỗi phát sinh, không tắt log. Không tự di chuyển thư mục gói cũ scripts/master_world/Yumori-D5.5.6-VIP/.
Cập nhật docs/PROGRESS.md, liệt kê file đổi, PASS/FAIL/NOT TESTED, nêu rõ chưa test Android thật nếu chưa chạy. Không tự commit.

Commit đề xuất
feat(guests): animate all six VIP visitors with dedicated A2 sprite sets