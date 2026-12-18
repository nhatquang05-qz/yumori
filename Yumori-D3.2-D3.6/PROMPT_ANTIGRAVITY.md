# Yumori · D3.2–D3.6 | Prompt tích hợp cho Antigravity

Hãy triển khai trọn gói cân bằng kinh tế A2 trên dev tại D:/Project/yumori. Đọc AGENTS.md nếu có, git status -sb, HEAD và diff liên quan từ fe9f1e1. Nếu khác dev thì dừng và báo. Giữ thay đổi của người dùng, không reset, tự commit hay push. Không sửa art, audio, lịch D1, tốc độ đi bộ, animation, luật thanh toán một lần, quy trình giữ nâng cấp hay tự thêm quảng cáo. Dùng save test riêng, không dùng save thật.

Giải nén ngoài repo, đọc balance.json, buildings.csv và Preview.html. Đây là đề xuất v1 cho save mới. Không chép nguyên gói vào game. Chỉ hợp nhất trường đã chỉ định theo ID, giữ mọi dữ liệu khác. Nguồn duy nhất cho số liệu khi tích hợp là balance.json. path là thứ tự mua của mô hình, mix là trọng số mô phỏng. Không biến chúng thành khóa bắt buộc, không tự động chi tiền, không áp lịch 21 lượt/phút, không tự nâng cấp hoặc thay thuật toán chọn khách.

## 1. Bảo toàn save

- Tách phiên bản cân bằng khỏi phiên bản schema. Trước khi bổ sung mặc định, phân biệt save cũ thật với lượt tạo mới. Bản mới dùng D3, save cũ chưa có khóa dùng bộ quy tắc cũ. Lưu lựa chọn cục bộ qua các lần nạp, kể cả backup. Giữ cấu hình cũ làm nền và áp override D3 cho save mới ngay sau khi biết phiên bản, trước khi tính giá, offline, spawn và dựng HUD. Không ghi ngược override vào cache dùng chung khi đổi save. Kiểm tra GameManager.initialize_app, SaveManager, BuildingManager, StaffManager, OfflineProgressManager, ResortProgressionManager và GameplayBalance vì nhiều manager tự nạp dữ liệu lúc _ready.
- Giữ nguyên số dư BigNumber, cấp công trình, nhân viên, EXP, khu đã mở, lượt phục vụ, giao dịch, phần thưởng chờ, cài đặt âm thanh và hướng dẫn. Không thu hồi quyền hay tái tính khoản đã phát. Không tự áp giá 1.14^n lên save cấp cao cũ. Với save test mới kiểm tra rõ rule set đang chạy. Không yêu cầu người dùng xóa save.

## 2. D3.2 · Công trình

- Với D3, lấy các trường base_income_per_sec, base_revenue, construction_cost, upgrade_base_cost, income_growth, cost_growth, unlock_resort_level, required_guests_served từ facilities theo building_id. Giữ type, staff_id, zone_id, service_point_id, capacity, trạng thái khởi tạo và duration gốc. Nạp construction_cost_bn đồng bộ. Giữ vốn 500 xu, 7 cơ sở tạo thu nhập, cối nước là landmark không sinh xu, không tạo lượt trả tiền. Cối nước giữ cấu hình hiện tại. 10 chi nhánh còn lại AVAILABLE, chỉ bật nút mua khi đủ điều kiện. Không thêm thời gian xây.
- Dùng công thức hiện có tại scripts/systems/gameplay_balance.gd. n = cấp hiện tại − 1. Giá một cấp = upgrade_base_cost × 1.14^n. Giá k cấp = giá một cấp × (1.14^k − 1)/0.14. Thu thụ động và doanh thu mỗi dịch vụ dùng hệ số 1.0721523584^n × 1.20^(n/25) / (1+n/100)^1.35 × (1+bonus nhân viên). Giữ hệ số loại và toàn cục bằng 1. Dùng BigNumber, geometric_series_cost và MAX hiện tại, không triển khai pow float cho cấp lớn. Xem scripts/entities/building_data.gd, scripts/managers/building_manager.gd, scripts/systems/ui_integration_api.gd và yumori_ui/hud.gd. Đảm bảo báo giá, mua nhanh, x1/10/100/1000/MAX và trừ tiền dùng chung nguồn. Mức tăng chi phí cao hơn mức tăng doanh thu nên kiểm tra thêm giá ở cấp 100, 1000 trước khi chốt phát hành.
- EconomyManager.get_service_revenue_bn dùng chính chi nhánh trả tiền. Giữ idle_production và thanh toán theo visit_id độc lập. Không thay số dư bằng giá trị đã định dạng. Giao dịch trùng không cấp thêm xu, tim, lượt, EXP hoặc âm thưởng.

## 3. D3.3 · Nhân viên và tim

- Áp staff vào phần staff của game_balance cho D3. Cấp tối đa 20. Giá từ L lên L+1 = round(45 × 1.21^(L−1)) tim. Đủ 19 lần tốn 7.800 tim. Tăng doanh thu và thụ động 2,5 điểm % mỗi cấp, tối đa 47,5%. get_speed_bonus luôn 0. Giữ EXP +10 mỗi lần, giới hạn EXP hiện có, reset EXP sau thăng cấp và không tự thăng cấp. Giữ staff dùng chung cho những chi nhánh trùng staff_id. Hồ không có staff dùng điểm 0. Không tự gắn nhân viên mới. Trên UI ghi rõ cối nước không sinh doanh thu, không đề xuất tiêu tim lấy bonus doanh thu cho cối nước.
- Trong EconomyManager.satisfaction_for, giữ service_score hiện tại trong [0,1]. Tim mỗi giao dịch có doanh thu dương = 1 + score + min(0.5, coins × (0.0002 + 0.0001 × score)). Giới hạn phần theo xu bằng so sánh BigNumber trước khi cộng, tối đa 2,5 tim/lượt, không làm tròn số dư sau mỗi lượt. Kiểm tra hiển thị khi số dư sát ngưỡng 45, thanh toán dùng số thực có sẵn. Không sinh tim khi offline.

## 4. D3.4 · Offline

- Áp offline cho D3. Dưới 60 giây hoặc đồng hồ lùi không thưởng. Xét tới 28.800 giây, trả 25% tổng xu/giây của cơ sở đang hoạt động trong khu đã mở tại thời điểm rời game. Không cộng tiền khách, tim, EXP hay lượt giả. Tính trước mọi mua mới khi quay lại. Không cộng dồn phần vượt trần. Giữ session_tx_id, khôi phục pending sau reload, chống nhận hai lần kể cả nhấn đồng thời. Không mất pending khi gọi lại evaluate_offline_progress, không đánh dấu đã nhận nếu cộng tiền thất bại. Giữ luồng nhân đôi tự nguyện chỉ khi có xác nhận thưởng thực. Không bật luồng test cho người chơi.

## 5. D3.5 · Điều kiện mở

- Áp zones vào data/zones.json qua lớp cấu hình D3. Mở sẵn zone_east vì guest_house đã ACTIVE và load_from_save tự mở khu này. Giữ các khu mặc định khác. Northwest yêu cầu cấp 3, 52 lượt, main_onsen và 5.500 xu. Northeast yêu cầu cấp 12, 710 lượt, guest_house và 75.000 xu. Giữ node và đường đi đang dùng, không khóa ngược bồn riêng gốc hay cối nước. Hai khu là điều kiện phụ cho mở chi nhánh, không đổi tọa độ hoặc gán lại zone_id. Kiểm tra ánh xạ service_point_ids cũ để không chặn các công trình starter. Cần có lối mở hai khu trong HUD với trạng thái và nút mua thực sự truy cập được.
- Bổ sung required_guests_served và required_zone vào BuildingData hoặc bảng runtime theo ID. Tại can_construct và start_construction kiểm tra lại AVAILABLE, cấp resort, số lượt dịch vụ, khu phụ nếu có và số dư đủ. Dùng EconomyManager.stats.total_guests_served hiện đếm lượt dịch vụ, không đếm khách duy nhất. Bồn riêng 2, 3 cần Tây Bắc. Quà 2 cần Đông Bắc. Không áp thêm điều kiện mua chi nhánh trước. Giữ EXP resort hiện hành. Không thu tiền khi thiếu bất kỳ điều kiện nào.
- Đưa lý do thiếu vào UIIntegrationAPI và thẻ công trình hiện có, ví dụ “Cấp resort 3/4 · Phục vụ 68/80 lượt · Mở khu Tây Bắc”. Cập nhật theo sự kiện, không dựng lại toàn bộ HUD mỗi frame. Nếu thiếu khu, liên kết tới đúng trang mở khu. Giữ vị trí cuộn, hold, phản hồi thành công, chữ tiếng Việt không tràn. Không dùng alert.

## 6. D3.6 · Kiểm tra giới hạn

- Chạy ca nhỏ có liên quan trên save tạm mới và save cũ. Bắt đầu 500 xu, 89,5 xu/s. Giá lễ tân 450, x10 khoảng 8.701,783 xu. Kiểm tra MAX đúng tại biên, khoản trừ thực tế bằng báo giá, giữ nâng cấp không mua thêm khi nhả. Ví dụ cấp 2 và đủ xu nhưng 21 lượt chưa mua Massage, 22 lượt mua được đúng một lần. Thử các biên thiếu cấp, thiếu khu, thiếu 1 xu, mở hai khu và mở đủ 10 chi nhánh bằng fixture. Sau mở đủ với tất cả cấp 1, nhân viên cấp 1 đạt 787,5 xu/s.
- Kiểm tra dịch vụ trùng ID, staff 1→20, tim trần và bonus tốc độ 0. Offline ở mức khởi đầu 59 giây = 0, 60 giây = 1.342,5 trước làm tròn, 1 giờ = 80.550, 8 và 12 giờ = 644.400. Thử nhận, nạp lại và nhận lần nữa bằng 0. Kiểm tra save cũ có công trình cấp cao, không đổi giá hoặc mất quyền.
- Chạy một lượt A2 headless ngắn khoảng 180 giây, ghi số lượt, xu khách, thu thụ động, tim, thời gian mua và cảnh báo kẹt. Mốc dài trong Preview là mô hình thống kê, không hardcode thời gian. Trong bản thử có no_progress gần X −6,25 và Z 0,5. Ghi riêng để xử lý đường đi sau, không sửa tốc độ hoặc dùng teleport.
- Không full regression, ảnh, video, benchmark nặng hay chạy Godot suốt 7 giờ. Cập nhật docs/PROGRESS.md ngắn gọn. Báo file sửa, test thực, sai lệch và giới hạn. Không nhận đã thử Android khi chưa chạy thật.

Commit đề xuất sau khi người dùng duyệt

`feat(economy): balance resort expansion, staff rewards and offline progression`

