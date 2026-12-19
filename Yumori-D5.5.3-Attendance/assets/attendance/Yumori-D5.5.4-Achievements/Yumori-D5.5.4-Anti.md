# Yumori D5.5.4 — Bộ sưu tập 16 huy chương

Làm trên nhánh dev tại D:/Project/yumori. Mốc đối chiếu 1c4495b. Kiểm tra git status, HEAD, AGENTS.md và docs/PROGRESS.md trước. Giữ thay đổi của chủ dự án. Không commit, push, reset, xóa dữ liệu hay phát hành.

## Tích hợp

Giải nén ngoài repo. Chỉ chép 16 PNG trong assets/achievements vào đúng thư mục res://assets/achievements. Mở preview để đối chiếu. Giữ tỉ lệ, alpha và màu, import lossless. Không nhét preview hoặc prompt vào game. Dùng achievement_medals.json làm bảng đối chiếu khi cập nhật data/quests.json. Duy trì một nguồn định nghĩa duy nhất. 8 ID đầu giữ nguyên văn bản, điều kiện, thưởng và trạng thái cũ trong repo nếu có khác biệt. Không tạo thành tích trùng. 8 ID sau là đề xuất mới, tổng 130 đá quý một lần, không thêm hệ số thu nhập hay tốc độ. Kiểm tra ngưỡng có thể đạt với dữ liệu thực trước khi áp dụng, báo rõ nếu có mốc bất khả thi.

Đọc scripts/managers/quest_manager.gd, staff_manager.gd, attendance_manager.gd, building_manager.gd, resort_progression_manager.gd, economy_manager.gd, game_manager.gd cùng scripts/systems/ui_integration_api.gd và yumori_ui/hud.gd. Mở rộng QuestManager sẵn có. Tìm tên thực tế nếu file đã đổi.

## Tiến độ và save

- Đọc giá trị tuyệt đối từ manager tương ứng sau khi load hoàn tất và khi nhận sự kiện thay đổi. Không quét từng frame. Lượt phục vụ dùng stats.total_guests_served, loại bỏ lượt chỉ mới spawn. Đếm công trình đang hoạt động và nhân viên khác nhau đạt cấp. Cộng bậc thông thạo thực đã đạt, kiểm tra cách đánh số. Điểm danh dùng tổng lượt nhận hợp lệ xuyên chu kỳ, kiểm tra cycle_id bắt đầu từ đâu. Không cộng lại khi reload hoặc mở UI.
- Lưu cờ hoàn thành vĩnh viễn. Tính Linh hồn Yumori sau 15 mục khác, chỉ tính đã hoàn thành dù chưa nhận, loại chính nó. Mở danh hiệu cùng tên khi đạt. Không tự phát thưởng khi chuyển save cũ. Giữ toàn bộ claimed, tiến độ cũ, daily, nhiệm vụ tiến trình, điểm danh và shop.
- Rà QuestManager.claim_reward. Chặn double tap và gọi lồng nhau. Dùng giao dịch im lặng theo mẫu D5.5.3.1. Snapshot các trạng thái bị tác động, kiểm tra kết quả add_currency và save_current_state(). Nếu thất bại khôi phục ví, XP, cờ và tiến độ liên quan, cho thử lại. Chỉ phát signal thành công, hiệu ứng và toast sau khi lưu thành công. Không nhận lại sau khi load.

## Giao diện

Trong _render_page_5_achievements hiển thị “Huy chương • n/16”, lưới cuộn 4 cột hoặc 3 khi hẹp. Giữ A2, font tiếng Việt, vùng an toàn, ảnh không kéo méo. Khóa thì giảm sáng, đủ điều kiện thì có chấm nhận, đã nhận thì có dấu tick. Chạm mở chi tiết gồm tên, điều kiện, thanh tiến độ, số hiện tại/mục tiêu, thưởng và nút phù hợp. Nút Back đóng chi tiết trước. Chấm trên cúp chỉ khi còn thưởng chưa nhận. Toast mở khóa 3 giây theo hàng đợi, tránh hiện hàng loạt lúc load. Hồ sơ cho chọn hoặc bỏ 1 huy chương đã đạt qua featured_achievement_id, mặc định rỗng, bỏ qua ID lỗi.

## Nghiệm thu gọn

Kiểm tra đủ 16 texture đúng ID. Test save cũ có thưởng đã nhận, mốc trước/đúng/sau, điểm danh qua chu kỳ, hoàn thành 15/16 chưa claim, chọn/bỏ và reload, chạm đôi, lưu thất bại rồi thử lại. Kiểm tra nhanh giao diện 720×1280 và 720×1600, cuộn, Back, safe area. Đối chiếu tác động đá quý 30 ngày bằng số mốc thực tế có thể đạt, không mặc định nhận đủ 130. Không full regression. Cập nhật docs/PROGRESS.md, báo file đổi, PASS/FAIL/NOT TESTED và phần chưa kiểm tra trên Android thật.

Commit đề xuất
feat(achievements): add collectible medals and long-term resort milestones