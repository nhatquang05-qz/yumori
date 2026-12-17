# Mẫu tích hợp Godot 4

Giả định cảnh 2.5D dùng Node3D và mesh trong không gian 3D. Kiểm tra repo trước khi chuyển mã. Với CanvasItem cần chuyển shader sang canvas_item và điều chỉnh đơn vị. Không sao chép project.godot hoặc check.gd vào game.

Chạy trong thư mục Godot bằng lệnh `godot --headless -s check.gd` ở bản editor có assert. Đã chạy trên Godot 4.8 stable. Bài thử kiểm tra danh sách tham số shader, góc bánh xe và cửa xoay, đơn đang bận, hủy đơn, đến sai chỗ, tín hiệu cũ, giao đúng một lần và vị trí trùng. Chưa kiểm tra hình ảnh GPU, gameplay thực, thiết bị Android hay hiệu năng.

## Thiết lập

- wind.gdshader dùng mesh thẳng đứng trục X ngang với nhiều hàng đỉnh, UV.y từ 0 trên đến 1 dưới. Texture paint có alpha. Với cỏ đặt hang=false, với rèm đặt hang=true. Tách từng tà rèm. Chỉnh amplitude theo đơn vị scene, phase theo cụm. Dùng material riêng nếu đổi tham số từng cụm. Tăng cull margin theo biên độ. Shader mẫu chưa có bản đồ trọng số cành.
- stream.gdshader dùng ribbon chỉ phủ mặt nước. UV.x từ bờ trái sang phải, UV.y từ nguồn 0 đến cuối 1, tính theo chiều dài. bed là tranh đáy không lặp. glints là mask đỏ liền mạch có vệt sáng trên nền tối. speed dương làm vệt đi xuôi. Điều chỉnh tiles theo chiều dài để không kéo giãn. Tạo riêng foam, ripple và sương. Hai shader dùng TIME mặc định. Khi cần đồng bộ pause, thay TIME bằng uniform thời gian game.
- mechanism.gd gắn lên Node3D tại tâm trục có scale đơn vị, mesh con lệch theo điểm treo. WHEEL dùng drive theo dòng nước, LANTERN dùng phase và reach_degrees nhỏ. DOOR dành cho cửa bản lề với góc mở tự đặt. Cửa trượt cần nội suy vị trí dọc ray riêng.
- kitchen_route.gd là ví dụ cho một lượt bếp. Giữ tham chiếu đối tượng RefCounted. Nối tín hiệu trước khi gọi start với mã lượt duy nhất và ba Vector3 global của điểm đứng Prep, Cook, Pass. walk_to gửi mục tiêu cho agent hiện có. Sau khi đến, gọi arrive với đúng mã, bước và tọa độ chân. interact kích hoạt frame hành động. Gọi finish khi thao tác tương ứng hoàn tất. handed_over mới là lúc giao món lên quầy. Khi hủy, gọi cancel và dọn đường đi, khóa, prop ở hệ thống quản lý. Mẫu không tự điều hướng, quản lý ghế, xử lý timeout hay trả tiền. Nếu game có FSM tương đương hãy bổ sung vào đó.
