# Yumori D3 · Bản đề xuất cho Anti

Mở Preview.html bằng trình duyệt để xem các mốc. Đưa gói và PROMPT_ANTIGRAVITY.md cho Anti. Không giải nén vào repo. Cấu hình balance.json là dữ liệu hợp nhất theo ID, không thay thế file JSON gốc. Mốc fe9f1e1. Không có bản vá game.

## Tái lập

Dùng Python 3.10 trở lên, không cần thư viện ngoài. Từ bản sao thư mục đã giải nén, chạy python scenarios.py. Hai bảng milestones.csv và snapshots.csv được tạo lại trong package/ bên cạnh summary.json ở thư mục chạy. Mỗi dòng milestones ghi phút chơi tích lũy. snapshots có số liệu lũy kế từ đầu lượt, riêng wallet là số dư. off trong mã là số giây thu thụ động tương đương (8 giờ × 25% = 7.200). Xem danh sách profiles và seeds trong scenarios.py. Chương trình tái lập mô hình kinh tế, không chạy Godot. Để tránh báo cáo tĩnh lỗi thời, sau khi chỉnh cấu hình dùng dữ liệu CSV mới.

## Nguồn

Dữ liệu cơ sở từ data/buildings.json, game_balance.json, zones.json, staff.json, GameplayBalance và các manager trên dev. Thông lượng gốc dựa vào log D3.1 cho seed 41 và 73. Giá, hệ số, mốc và cách chơi D3 là đề xuất mô phỏng. Tất cả tính trên save mới. Các phép thử Godot giới hạn ghi trong Preview. Không có tài nguyên hình ảnh hay âm thanh ngoài. Manifest không tự băm chính nó.
