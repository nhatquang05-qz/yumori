# Giữ đúng Concept A

Ở zoom chơi, người xem nhận ra ngay quả yuzu trên đầu capybara, khăn trắng của thỏ, rái cá nổi ngửa và áo xanh của Shiba. Giữ nét nâu mảnh, giấy màu kem, vùng sáng thoáng, bóng tiếp xúc ấm. Giữ góc camera của ảnh 01. Dùng ảnh 02 để xác định quan hệ giữa các khu. Nếu nét vẽ hoặc tỉ lệ khác, lấy ảnh 01 làm chuẩn. Không thêm viền đen, ánh sáng neon, nền cỏ lặp hoặc hiệu ứng phủ kín màn hình. HUD thuộc lớp riêng, giữ chức năng hiện có.

## Bố cục

Tọa độ trong zones.csv đo gần đúng theo phần trăm ảnh 02 từ góc trái trên. Đây là tâm thị giác để so khung hình. Chỉ đặt điểm đứng sau khi chiếu xuống mặt đi được trong scene. Kiểm tra lại theo camera và kích thước collision thật.

Từ cổng dưới, khách đến lễ tân, đi giữa bếp và hồ Koi rồi lên đầu cầu phải. Qua cầu về phía trái trên là lối vào khu tắm. Chừa đường vòng bên ngoài bờ hồ tới phòng thay đồ và lên ryokan. Không cho khách cắt qua mặt hồ. Đền và bồn riêng thuộc nhánh vườn trên. Bãi cỏ dưới phải dành cho mở rộng. Khi chơi chỉ cần thấy một cụm hoạt động rõ như ảnh 01, khi thu nhỏ mới hiện toàn bản đồ.

## Một dòng suối, một cầu chính

Vẽ đường tâm từ thác phía trên phải, lượn quanh bờ phải Onsen, chạm bánh xe, xuyên bên dưới cầu rồi ra ngoài mép trái. Dựng dải mesh theo độ dài cung. Bờ có đá chìm, rễ cây, dương xỉ và vùng nước nông. Tách hồ Koi và nước nóng khỏi suối. Đá và lòng suối đứng yên. Vệt sáng chạy thuận dòng, bọt phát sinh nơi va đá. Thác dùng dải riêng theo phương rơi, sương hạt ở điểm chạm. Nước tắm nhận gợn theo vị trí khách xuống hồ và vòi tre. Mỗi gợn có tâm, tuổi, bán kính và độ mờ riêng. Cắt gợn theo bờ.

Dùng chung dữ liệu mặt cầu cho hình học, độ cao, hai đầu lên xuống, collision và vùng navigation. Trừ bán kính khách và khoảng an toàn khỏi hai mép đi được. Kiểm tra bề rộng với hai khách đối đầu, cho chờ ở đầu cầu nếu không đủ chỗ. Lan can xa nằm sau khách, lan can gần che chân đúng góc. Không nâng chân hai lần. Khi đổi zoom, kiểm tra cả tọa độ thế giới lẫn hình chiếu bàn chân lên mặt ván. Không tắt collision toàn sông để xử lý kẹt.

## Chuyển động liên tục

- Giữ sprite frame cho animal. Với môi trường, dùng biến dạng lưới, shader, xoay quanh bản lề, mô phỏng hạt và nội suy liên tục. Không dùng spritesheet động, GIF, video hoặc chuỗi ảnh đổi texture.
- Gốc và thân lớn cố định. Bẻ nhẹ các nhánh con, tán lá và ngọn cỏ bằng trọng số theo độ cao. Các cụm gần nhau chịu cùng đợt gió với độ trễ nhỏ. Cánh hoa rời tán là hạt độc lập. Tránh rung cả cây.
- Cột, mái, sàn đứng yên. Noren cố định mép trên và uốn mép dưới. Đèn quay quanh dây treo. Cửa trượt mở khi khách tới, đóng khi vùng cửa trống. Cối xay có trục cố định, tốc độ theo dòng nước. Bọt phát ra ở mép cánh chạm nước.
- Hơi bếp tăng khi nấu, giảm khi nhấc nồi. Ấm trà nghiêng quanh tay cầm, dòng trà chỉ xuất hiện khi miệng ấm hướng về cốc. Giữ vật thể gắn với tay theo frame animal, nội suy chuyển động đạo cụ giữa các điểm neo.
- Ưu tiên nhìn rõ hành động. Xa camera giảm hạt và chi tiết tán, không dừng mô phỏng đơn hàng. Dừng hiệu ứng theo pause của game. Đo chi phí trên Android trước khi tăng mật độ.
