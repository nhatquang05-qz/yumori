# Yumori D5.5.3 · Sổ dấu suối nóng

Anti, triển khai điểm danh tích lũy trên dev, Godot 4.4.1, D:/Project/yumori. Mốc GitHub đã review bc2598e, D5.5.2 có trên máy lúc chuẩn bị prompt. Đọc git status, HEAD, AGENTS.md nếu có, docs/PROGRESS.md và source mới nhất. Giữ toàn bộ công việc local, nhất là staff mastery, HUD và export presets. Không commit, push, reset, xóa dữ liệu hoặc dùng save thật để test.

## 1. Gói tài nguyên và phạm vi

Giải nén ngoài project. Đối chiếu trước khi chép assets/attendance/ vào res://assets/attendance/ và attendance_rewards.json vào res://data/attendance_rewards.json. Không đưa ZIP, preview hoặc prompt vào APK. Nếu đã giải nén trong repo, loại bản sao khỏi import và export. Dùng PNG alpha gốc giữ tỷ lệ, lọc tuyến tính. Kiểm tra asset paths trong JSON. Ba icon thường reward_gold, reward_hearts, reward_gems dùng ShopAssetRegistry hiện có. Không dùng emoji, artwork thay thế hay ảnh preview làm UI. Không thêm SDK hoặc quảng cáo.

Đọc scripts/managers/{shop_manager,economy_manager,save_manager,game_manager,tutorial_manager}.gd, scripts/systems/{shop_view_model,ui_integration_api,shop_asset_registry}.gd, yumori_ui/hud.gd và HUD kế thừa A2. Dùng manager/subsystem theo kiến trúc hiện có, một nguồn dữ liệu cho trạng thái, preview và cấp quà. Không chèn logic giao dịch vào HUD.

## 2. Luật Sổ dấu

Một sổ 30 lần nhận quà, có các mốc tuần 7/14/21/28 trong cùng sổ. Không tạo thêm lượt nhận tuần độc lập. Nghỉ bao lâu cũng giữ tiến độ. Mỗi ngày UTC nhận thủ công tối đa một dấu. Không tích lượt bù, không reset đầu tháng, không tự nhận khi mở game, không khóa theo cấp. Sau ngày 30 hiển thị sổ hoàn tất cho hết ngày, sang ngày UTC tiếp theo mới được nhận ngày 1 của chu kỳ mới. Dùng giờ UTC như Shop, hiện đếm ngược và giờ reset theo múi giờ thiết bị, ví dụ 07:00 Việt Nam.

Lưu trạng thái bền vững gồm phiên bản, cycle_id, số dấu đã nhận 0..30, ngày UTC nhận gần nhất, mốc giờ lớn nhất đã thấy và định danh giao dịch cần chống lặp. Có thể dùng ShopManager.get_effective_now_unix() và get_utc_date_key() nếu bảo toàn test clock. Không dùng giờ địa phương làm key. Chặn nhận thêm khi lùi giờ. Không tự cấp nhiều phần thưởng khi nhảy thời gian. Kiểm tra lại khi resume, qua nửa đêm UTC, ngay trước khi bấm nhận và khi mở popup cũ. Không tuyên bố ngăn mọi gian lận chỉnh đồng hồ khi chưa có giờ server.

## 3. Nội dung thưởng đề xuất

Đọc chính xác 30 mục trong attendance_rewards.json. Một ngày chỉ cấp nội dung của ô đó. Không cộng thêm quà thường vào ngày mốc.
- coins_seconds nhân EconomyManager.get_income_per_second_bn() bằng BigNumber, không dùng tốc độ sau buff, không áp dụng hiệu suất offline. Nếu thu nhập chưa khởi tạo, chờ và cho thử lại, không mất dấu.
- hearts, gems là lượng cố định. Không phát service_hearts_earned, không tăng lượt phục vụ, EXP, nhiệm vụ dịch vụ, chỉ số thu nhập tim hoặc buff.
- ticket_* vào túi theo ID shop, không tự dùng. Dấu 7 là vé xu 15 phút, 14 vé tim 15 phút, 21 vé xu 1 giờ, 28 vé tim 1 giờ. Dấu 30 gồm 1 vé xu 3 giờ, 5 đá quý và 600 giây xu trả ngay.
- Tổng một vòng phải đúng 3.600 giây xu trả trực tiếp, 250 tim, 10 đá quý và 5 vé. Không trộn vé vào xu đã nhận. Giá trị vé tính khi sử dụng như D5.4.3. Không thay đổi giá hoặc quà Shop B2.

## 4. Giao dịch và save

Save cũ chưa có attendance khởi tạo ở 0 dấu, có thể nhận ngày 1. Không reset mastery, staff, building, shop, cooldown, tutorial hoặc inventory. Tích hợp save/load với GameManager và SaveManager, kiểm tra legacy save và ngày chuyển chu kỳ.

Trước khi cấp, khóa thao tác, kiểm tra lại ngày, cycle, số dấu, ID, số lượng và sức chứa tất cả stack. Snapshot giá trị hiển thị, nếu quote thay đổi thì làm mới trước xác nhận. Dùng claim ID bền vững theo chu kỳ và số dấu, sub-ID riêng cho từng khoản khi ledger dùng chung. Guard double tap, callback trùng và hai cửa sổ cùng ngày.

Lưu ý grant_ticket() hiện tự gọi _persist_save(). Không gọi nối tiếp API tự lưu giữa chừng. Dùng giao dịch theo lô, validate toàn bộ trước khi thay đổi, trì hoãn signal/autosave đến khi số dư, inventory và dấu được ghi nhất quán. Xử lý rollback hoặc journal có thể phục hồi khi lỗi lưu. Không hiện thành công trước khi lưu xong. Nếu túi đầy thì không cộng phần nào, không mất dấu, thông báo rõ vé cần dùng bớt. Không phá cơ chế đã dùng cho vé và rương tân thủ.

## 5. UI

- Đặt lối vào Sổ dấu bằng icon calendar trong tab Quà tặng của Tiệm Tanuki, ở trên danh sách, có tiến độ n/30 và quà tiếp theo. Mở được ngay cả khi không có provider quảng cáo. Giữ nút quà HUD trang 6 cho thu nhập offline. Không thêm nút nổi hoặc tự bật modal lúc boot.
- Red dot Shop và tab Quà tặng lấy OR quyền nhận hiện hữu với quyền nhận điểm danh. Nhận một loại không xóa chấm của các loại khác. Không tính quảng cáo là quà miễn phí.
- Bảng giấy kem phong cách A2, mascot ở đầu, 5 cột × 6 hàng trong ScrollContainer, ngày theo Label tiếng Việt. Cuộn tới hôm nay khi mở lần đầu. Các mốc 7,14,21,28 dùng gift_07/14/21/28. Mốc 30 dùng chest_30; chỉ đổi sang chest_open sau khi nhận thành công. today đánh dấu ô hiện tại, claimed là con dấu đã nhận, lock cho ô tương lai. Không phủ kín vật phẩm và số ngày. Có thể chạm từng ô để xem trước, không cho nhận sai thứ tự.
- Cố định vùng hành động ở đáy popup trong safe area, cho biết giá trị thực tế, nút “Nhận dấu hôm nay”. Sau khi nhận hiển thị “Đã nhận hôm nay” và đếm ngược. Không dùng đồng thời hai nút nhận. Khi thành công cho stamp hạ xuống nhẹ rồi hiện claimed, dùng tween vị trí/alpha khoảng 0,3 giây, không kéo giãn sprite. Dùng SFX hiện có, tôn trọng mute. Rương hiển thị đủ ba khoản trong một popup.
- Back đóng popup trước rồi về đúng tab/scroll. Không click xuyên, không cản tutorial, pan, slider, thao tác giữ hay mastery. Chỉ cập nhật countdown khi thấy, tối đa 1 lần/giây. Không dựng lại 30 ô mỗi giây.

## 6. Kiểm thử vừa đủ

Dùng save cô lập và giờ mô phỏng. Kiểm tra đủ 30 ngày liên tiếp, tổng quà, ngày 7 không nhân đôi, bỏ 3 ngày vẫn nhận đúng mốc tiếp, đổi tháng, múi giờ, 23:59→00:00 UTC, lùi giờ, background/resume, ngày 30→chu kỳ 2, reload cùng ngày, spam nhận. Kiểm tra rương ngày 30 khi đầy túi, lỗi lưu giữa giao dịch và khởi động lại. Test buff vàng ×2 không làm tăng xu điểm danh, số lớn, gift Shop và red dot độc lập, save có mastery giữ nguyên.

Kiểm tra 12 texture mới và 3 icon Shop, đường dẫn trong APK, UI 720×1280 và 720×1600. Nếu emulator sẵn sàng thì smoke test ngắn. Không full regression. Báo rõ NOT TESTED khi chưa chạy thiết bị.

Vì đây là lịch thưởng thử nghiệm, đối chiếu nhanh bật/tắt điểm danh trong mô phỏng Regular Free và Active Ads với cùng seed và chiến lược mua. Đo tim, đá quý, ngày lên bậc đầu, ngày mở đủ 18 công trình, số vé còn lại. Không thay giá, điều kiện mở khóa hoặc làm mất báo cáo lịch sử để khớp kết quả.

Cập nhật docs/PROGRESS.md, báo file thay đổi, PASS/FAIL/NOT TESTED và vấn đề còn tồn đọng. Dừng sau D5.5.3.

Commit gợi ý

    feat(attendance): add a 30-day stamp book with weekly rewards and a final chest

