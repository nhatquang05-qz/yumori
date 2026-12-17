# Yumori • Concept A2

Giải nén ngoài repo. Đưa thư mục này và Yumori_A2_PROMPT.md cho agent có quyền truy cập nhánh dev. Không cần chạy prompt A1 lần nữa. Artwork mới theo Concept A, bản đồ và bếp đã cung cấp. Không lấy lại sprite bản cũ.

## Nội dung
132 PNG trong assets/concept_a, gồm 20 dải 4 frame (80 ô), 16 nút và 96 ảnh môi trường, đạo cụ, vật liệu hoặc mask. Hai JPEG chỉ dùng tra cứu. Nguồn là các bảng sprite mới, xuất riêng và căn trên canvas theo audit. Một số ảnh đã phóng lên kích thước đích, độ chi tiết gốc thấp hơn canvas. Đã kiểm kích thước và nạp texture trong Godot 4.8 headless độc lập. Chưa kiểm tra chiếu hình, va chạm, animation hoặc hiệu năng trong game.

## Cách dùng
- Đường dẫn trong manifest tương đối với assets/concept_a. Pivot là điểm khởi đầu, cần hiệu chỉnh theo chân và góc camera thật. Không xếp mọi ảnh cùng tọa độ. Vị trí bàn bếp, cột và lan can phải theo vị trí thế giới.
- Animal dùng hframes=4, vframes=1, mỗi ô 256 vuông. Thử 6–8 fps đi bộ, 3–5 fps tắm, thao tác theo sự kiện. Dải đi bộ có một hướng chính, có thể lật ngang khi phù hợp. Tư thế bếp có thớt hoặc nồi, đặt khớp mặt bàn và ẩn đạo cụ trùng. Các dải mang khay, ăn và rót đã vẽ kèm vật cầm. Nếu cần điều khiển độc lập, dùng pose tay trống và gắn PNG food, water/tea_stream vào tay, tránh vẽ hai lần. Bản rót liền dùng để tham khảo khi dùng ấm xoay thật.
- food_noodles_raw và water/tea_stream tương ứng food_noodles và tea_stream_ribbon trong audit. Noren 01–04 trong garden. Bánh xe lấy tâm giữa, cửa ray lấy đáy. Giữ UV gốc cỏ, điều chỉnh trọng số theo vùng alpha. Dùng mask trắng trên đen theo kênh đỏ. lawn, sand và stream_glints là vật liệu lặp theo phép phản chiếu. stream_bed trải một lần theo chiều dài, hai mép ngang có alpha. Đổi tỉ lệ UV nếu thấy sỏi kéo dài. Không animate đáy.
- Tách dịch vụ lễ tân bằng reception_roof và reception_desk. Một số nhà xa, bụi cảnh quan, cây thông, hồ Koi và đèn gắn trên mái trà có chi tiết liền hình. Dùng bản xa khi phù hợp. Cần tách thêm nếu muốn từng chi tiết này chuyển động độc lập. Vật liệu và hình tĩnh cần shader, mesh, hạt hoặc script trong game để chuyển động.
- Phạm vi là bộ art cho khu A1 và các khu nhìn thấy trong bản đồ. Chưa đối soát toàn bộ biến thể, loài, hướng đi, trạng thái, skin công trình và màn hình UI của kho mã. Không coi số file là bằng chứng đã thay hết game.
