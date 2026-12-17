# Bếp mở và phục vụ

Ảnh 03 quyết định mặt bằng bếp. Giữ tông màu và tỷ lệ nhân vật ảnh 01. Sàn kéo liên tục từ cửa bên phải đến bàn trái. Để lối đi đủ cho collision của đầu bếp cùng khoảng tránh cột, bếp và quầy. Thử đường thật từ cửa vào đến từng điểm. Không đặt một nhân viên cố định ở tâm giữa hai nửa hình quán.

| Điểm | Vị trí đứng | Hành động và kết quả |
|---|---|---|
| Entry | Cửa hông phải | Vào ca, quay về vị trí chờ khi chưa có đơn |
| Prep | Trước bàn trái | Quay về thớt, lấy nguyên liệu, mang tới bếp |
| Cook | Bên nồi phải | Khuấy, nhấc mì, phát hơi từ nồi, nhận bát |
| Pass | Mép trong quầy trước | Đặt đúng bát lên khay của đơn |
| Seat 1–3 | Phía khách, mỗi ghế có điểm tiếp cận | Khách ngồi, nhận đúng món, ăn rồi rời |
| Clear | Phía trong quầy ứng với ghế | Thu bát sau khi ăn và trả chỗ |

Tách điểm đứng ở chân khỏi điểm đặt vật trên bàn. Dùng đường đi thực tế cho mọi lần chuyển trạm. Mỗi actor có thể ra vào độc lập. Một nhân viên vẫn phải đi đủ tuyến. Nếu hệ thống có nhiều người, khóa từng vị trí theo mã đơn và chủ sở hữu. Không đòi hỏi thuê thêm người để quán hoạt động.

## Một đơn ramen

1. Khách đặt món. Giữ chỗ theo cơ chế hiện có, gán mã lượt duy nhất. Khi hết chỗ, chờ ngoài lối vào bếp.
2. Nhân viên đến Prep, Cook, Pass. Mỗi lần phải tới đúng vùng, xoay đúng hướng rồi mới chạy frame thao tác. Chuyển nguyên liệu, bát từ tay sang bàn đúng mốc hoạt ảnh. Không tạo bát sẵn trong tranh.
3. Chuyển bát từ khay đến vị trí khách bằng thao tác trao hoặc nhân viên phục vụ. Ghế xa cần điểm giao tương ứng. Chỉ bắt đầu ăn sau khi nhận món.
4. Dùng sự kiện hoàn thành dịch vụ hiện có để tính tiền đúng một lần. Không cộng tiền từ hiệu ứng, animation hay tín hiệu handed_over. Dọn bát, giải phóng ghế và vị trí.
5. Khách hủy, đổi ca, mất đường, nâng cấp quán hoặc tải save giữa chừng phải thu hồi khóa và prop, bỏ callback cũ. Tái lập từ trạng thái hợp lệ. Không nhân đôi phần thưởng.

## Trà và quán khác

Trà có kệ lấy ấm, bàn pha, điểm nhận khay, lối ra và điểm đứng cạnh từng bàn. Gấu mang khay đến khách, hạ cốc, rót rồi quay về dọn. Nhân viên không xuyên qua bàn. Lễ tân di chuyển giữa vị trí đón và kệ chìa khóa nếu có tương tác tương ứng. Áp dụng cùng nguyên tắc cho các quầy dịch vụ khác sau khi kiểm kê repo.

## Che khuất

Tách nền, tường sau, cột, bàn, ghế và mặt trước quầy theo độ sâu. Vật trên bàn phải nằm trên mặt bàn. Mái phía gần có thể mờ cục bộ khi che thao tác. Thử nhìn nhân viên đi từ trái qua phải, quay lưng, ra cửa và rời hẳn quán. Khi không có ai, bếp vẫn hoàn chỉnh.
