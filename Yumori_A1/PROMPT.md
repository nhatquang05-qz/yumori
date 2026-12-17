# Prompt triển khai Yumori A1 cho Codex / Antigravity

Làm trực tiếp trên dự án Godot 4 Yumori, repository nhatquang05-qz/yumori, nhánh mục tiêu dev. Đọc AGENTS.md, kiểm tra nhánh, HEAD, thay đổi chưa commit, project.godot và docs/PROGRESS.md. Bảo toàn công việc đang có. Không tự push. Đọc toàn bộ tài liệu, CSV và xem trực tiếp ba PNG trong gói Yumori_A1 trước khi dựng cảnh.

## Ưu tiên

Art/01_Concept_A.png là chuẩn người dùng đã duyệt. Art/02_Master_Map.png chỉ dẫn bố cục và Art/03_Ramen.png chỉ dẫn không gian vận hành bếp. Khi mâu thuẫn về nét vẽ, màu, góc nhìn hoặc tỉ lệ, ưu tiên ảnh 01. Giữ nguyên bản sắc watercolor, đường nét nâu ấm và animal dễ quan sát. Không dùng ảnh toàn cảnh làm background gameplay, không đóng nhân vật vào artwork, không ghép hai nửa quán quanh nhân viên cố định. Giữ animation theo frame của animal. Cây, cỏ, nước, công trình và hiệu ứng môi trường phải chuyển động liên tục theo thời gian, gió, tiếp xúc và trạng thái thực. Cấm flipbook, atlas đổi frame, video hoặc rung nguyên khối công trình để giả chuyển động.

## Thứ tự thực hiện

1. Tìm scene và script thực tế điều khiển world, camera, depth, navigation, cầu, guest, staff, service, save và economy. Tái hiện lỗi hụt cầu bằng debug path và hình chiếu chân. Ghi nguyên nhân có bằng chứng. Kiểm kê từng asset theo assets.csv, ghi đường dẫn có thể dùng, phần cần tách và phần thiếu. Không tạo hệ thống song song. Mã trong Godot/ là ví dụ, chỉ áp dụng sau khi đối chiếu kiến trúc và phiên bản.
2. Dựng trước một vùng chơi liên tục gồm Onsen, thác, suối, một cầu gỗ, bếp ramen và trà. Bố trí theo WORLD.md và zones.csv. Giữ lối vào các dịch vụ cũ và dữ liệu mở khóa. Dùng cùng hình học cầu cho artwork, navigation và chiều cao chân. Kiểm thử hai chiều trước khi trang trí thêm.
3. Thực hiện gió trên lưới có neo, dòng chảy theo đường cong, bọt tại va chạm, gợn quanh animal, hơi nước, đèn treo, rèm, cửa và bánh xe theo WORLD.md. Tách phần đứng yên khỏi phần động. Không làm nhòe toàn ảnh. Kiểm tra pause, zoom, culling và chi phí mobile.
4. Dựng lại quán theo SERVICE.md. Có sàn đi được, cửa hông, điểm đứng và điểm đặt prop khác nhau. Nhân viên là actor độc lập, di chuyển thật từ bàn sơ chế đến bếp rồi quầy, phục vụ theo đơn. Trà có tuyến pha và mang đến bàn. Đồng bộ animation frame animal với đạo cụ, ghế, đặt chỗ, hủy đơn, dọn bàn và sự kiện thanh toán hiện có. Không teleport hoặc dùng timer thay cho việc đến đích. Áp dụng nguyên tắc này cho các quán khác sau khi mẫu đạt.
5. Giữ save v3, economy, progression, quest, offline rewards và UI đang hoạt động. Không thay engine, không triển khai quảng cáo hay phát hành. Nếu thiếu lớp tranh, không dùng placeholder hoặc tự đổi style. Hoàn thành phần độc lập, ghi chính xác lớp cần bổ sung, kích thước, alpha, pivot, vùng che và ảnh tham chiếu. Không thay cảnh chính bằng bản thiếu asset.
6. Chạy regression hiện có và QA.md. Cung cấp ảnh trước sau, video runtime cùng log. Tách kết quả đã chạy khỏi mục chưa kiểm chứng. Cập nhật docs/PROGRESS.md với file thay đổi, lỗi còn lại, cách chạy, cách rollback. Chỉ mở rộng bản đồ sau khi vùng mẫu đạt visual QA và gameplay QA. Không tuyên bố hoàn tất dựa trên headless test.

Bàn giao cuối bằng tiếng Việt, kèm đường dẫn bằng chứng. Tên commit đề xuất `feat(world): align onsen and bridge with Concept A and rebuild walkable service stations`.
