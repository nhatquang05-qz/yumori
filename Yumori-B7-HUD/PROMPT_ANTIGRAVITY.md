# Yumori B7.1 + B7.2 và HUD • Prompt gửi Antigravity

Hãy thực hiện cả ba phần dưới đây trong game trên nhánh dev. Đọc AGENTS.md nếu có, xem HEAD, git status, diff, phần liên quan trong docs/PROGRESS.md và đối chiếu dev với mốc local 78312bf. Chỉ làm phần thiếu. Giữ thay đổi của người dùng. Không reset, revert, xóa file người dùng, tự commit hoặc push. Không làm lại A1–A7, B1–B6, C1–C6 hay khởi động Phase D.

Giải nén ngoài project. Xem Preview.html, manifest.csv và hai ảnh trong REFERENCE. Kiểm tra hash và chép đúng 8 PNG theo path vào res://assets/concept_a/. Không thay nguyên thư mục, không đưa tài liệu hoặc ảnh lỗi vào game. Bỏ qua file trùng hash, bảo toàn và báo nếu trùng tên khác nội dung. Không chạy lại ART_PROMPTS.md.

## B7.1 • Nối cả bảy hoạt ảnh đi bộ

Xác minh đường F5 tới scenes/a2/concept_a_slice.tscn. Rà scripts/systems/staff_animation_registry.gd, scripts/a2/facility_staff_actor_3d.gd, scripts/a2/bath_attendant.gd và scripts/a2/concept_slice.gd. Đăng ký walk cho sáu role B2–B6 đang thiếu và bộ riêng B1. Tên file dùng tiền tố chr_staff_.

| Role | File sau tiền tố | Nơi dùng |
|---|---|---|
| rabbit_spa | rabbit_spa_walk.png | massage_house |
| bear_spa | bear_spa_walk.png | massage_house_2 |
| rabbit_inn | rabbit_inn_walk.png | guest_house và guest_house_2 |
| bath_attendant | rabbit_walk.png | thỏ B1 trực bồn và hồ |
| tanuki_shop | tanuki_shop_walk.png | souvenir_shop |
| otter_shrine | otter_shrine_walk.png | souvenir_shop_2 |
| otter_mill | otter_mill_walk.png | watermill |

Không nhầm chr_staff_rabbit_walk với chr_rabbit_walk của khách. Tái sử dụng cache riêng nhân viên và các strip đi bộ mèo, gấu đã có. Không sửa manifest hoặc cache A7. Sheet 1024×256, 4 ô ngang 256×256, neo chân (128,241), +X sang phải, flip_h khi sang trái. Dùng đúng scale theo idle. Gợi ý 5 fps khi đi bình thường, chỉnh theo sải và quãng đường thực, giữ nhịp chậm 78312bf. Không tăng vận tốc để kịp lịch. Giữ pha bước giữa các tick, không reset F0 liên tục.

Nối vào tuyến phục vụ thật thay vì chỉ khai báo texture. Mỗi vai trò có đường tiếp cận ngắn và quay về hợp lý khi cần, dùng điểm đứng an toàn trên sàn. Nếu đã trong tầm tay thì làm việc tại chỗ. Mọi chuyển động ngang nhìn thấy được, kể cả rất ngắn, phải có bước chân. Không dùng tween vị trí, snap ở cuối, lướt trong pose làm việc hay chạy khi bị cản. Giữ một nguồn điều khiển vị trí, tôn trọng va chạm, quầy, ghế, bờ nước và vùng quét cánh guồng. Không thêm chuyển động ngẫu nhiên hoặc khiến nhân viên đi xuyên khách.

## B7.2 • Đồng bộ theo lượt phục vụ

Kiểm tra nơi tạo người, marker, điều phối hàng đợi và service route đang chạy. Sửa điểm lệch giữa đến nơi, quay mặt, làm việc, trao nhận, giải phóng slot và quay về. Theo đúng facility_id, visit/order, ghế, guest_id. Không tạo hai nhân viên cho một chỗ. Chỉ bắt đầu động tác khi đã đứng đúng vị trí. Hủy hoặc đổi khách phải vô hiệu callback cũ, dọn vật tạm và trả slot an toàn. Không thay giá, logic đơn, thưởng, save, số lần thanh toán hoặc thời lượng dịch vụ. Không phá giữ nút nâng cấp.

- Thỏ onsen đi từ điểm chờ tới mép khô an toàn, chuẩn bị/chăm sóc/dọn đúng lượt. Giữ căn ngấn nước và giao vé B1.
- Hai spa đi tới cạnh đệm, trao khăn, massage đúng khách và dọn sau khi khách rời. Ryokan đến cạnh giường rồi trải chăn và đặt gối, giữ lớp che mặt. 
- Tanuki và rái cá tới vị trí gói/trao đúng khách. give F0–2 đang giữ quà, F3 mới nhả. Tránh dùng vé vàng cho quà. Cối nước chỉ bảo trì trên bờ, không phát sinh đơn hay thưởng.
- Giữ các mốc đồng bộ hiện có của ramen và trà, kiểm tra logic khi chạm code dùng chung. Không nhân đôi tô, chén, khăn, bùa hay dụng cụ đã vẽ trong actor. Các sheet mới đều tay không. Dùng action mang đồ sẵn có khi thích hợp. Nếu cần di chuyển với vật rời thì neo theo tay từng frame, chỉ một chủ sở hữu. Không để đồ biến mất hoặc trượt theo sau.

## HUD • Hiện đủ tim và dùng icon cho thông báo thưởng

1. Xem REFERENCE/HUD.png. Trong yumori_ui/hud.gd, dãy tài nguyên chính hiện chỉ có coins và gems, tim nằm ở ô phụ nhỏ có điều kiện wallet. Đưa tim lên thanh chính thành ba ô rõ ràng cùng cấp, theo thứ tự xu, đá quý, tim. Hiển thị đủ icon và số dư tim ngay khi mở, kể cả 0. Đọc số dư thực từ EconomyManager.get_balance_formatted("hearts") theo luồng hiện có và cập nhật khi nhận thưởng hoặc nâng nhân viên. Khi wallet khởi tạo muộn, làm mới ngay khi có dữ liệu. Bỏ bản tim nhỏ trùng lặp. Giữ avatar, cấp, EXP, thu nhập mỗi giây, cài đặt và vùng chạm. Dùng layout thích ứng chiều rộng, format số gọn hiện có, tránh cắt số, đè nút hoặc thu chữ quá nhỏ trên màn dọc hẹp.
2. Trong scripts/a2/concept_hud.gd rà mapping heart và ui_heart hiện trỏ village/bathhouse và _make_heart_badge dùng glyph. Dùng texture mới res://assets/concept_a/ui/heart.png đúng vai trò, giữ tỉ lệ và tránh bọc thêm viền trùng. Dùng lại res://assets/concept_a/ui/coin.png cho xu và icon gem hiện tại. Kiểm tra loader thực sự resolve đúng file.
3. Xem REFERENCE/Reward.png và _show_guest_rewards trong scripts/a2/concept_slice.gd. Thay hai Label3D ghép hậu tố bằng hai dòng gồm icon xu + số có dấu cộng và icon tim + số có dấu cộng. Ví dụ [ảnh xu] +431.8b và [ảnh tim] +129.5m. Dấu ngoặc mô tả texture, không in ra. Tuyệt đối không hiện chữ xu/tim, emoji hoặc ký tự font thay hình trong thông báo hoàn tất dịch vụ. Tận dụng chuỗi số đã format, không tự tính lại tiền. Giữ màu và viền dễ đọc, icon ngang chiều cao chữ, canh hàng theo chiều rộng thực và tránh chồng hai dòng. Cho cả nhóm bay lên và mờ cùng nhau tại cơ sở, dọn cả icon lẫn nhãn khi kết thúc. Có thể dùng một Control bám vị trí chiếu của điểm phát thưởng hoặc nhóm billboard. Không chặn input. Không thay nội dung hướng dẫn, thông báo thiếu tiền hay giao dịch kinh tế.

## Kiểm tra nhẹ đúng phần thay đổi

Không chụp ảnh, quay clip, chạy full regression, benchmark, test toàn bộ loài hay các flow không liên quan. Dùng một kiểm tra gọn cho 7 mapping, 4 frame hợp lệ, một lượt đi → phục vụ → về và một ca hủy giữa đường bằng dữ liệu test. Kiểm tra HUD với số 0 và số dài, nhận thưởng một lần hiện đúng hai texture và số, không còn hậu tố, không tràn. Có thể kiểm tra rect ở 720×1280 và 720×1600 trong cùng phiên. Nếu cần chỉ mở một lượt ngắn để nhìn trực tiếp. Không chạy lại cầu, save/load, Android hay các bộ QA cũ. Nếu lỗi, chỉ kiểm tra lại phần vừa sửa.

Báo ngắn file thay đổi, kết quả thực chạy và giới hạn chưa kiểm chứng. Ghi cập nhật ngắn vào docs/PROGRESS.md. Không kết luận đã QA toàn game.

Commit đề xuất nếu gộp

`feat(yumori): sync B7 staff walks and display heart balance and reward icons`
