# Yumori • Tích hợp nhân viên B2–B6 vào dev

Bạn là Antigravity. Hãy thực hiện tích hợp và kiểm thử trong repo Yumori. Gói này chỉ có artwork và tài liệu. Tìm thư mục giải nén cạnh repo hoặc trong Downloads theo tên Yumori-B2-B6. Xem Preview.html, manifest.csv và REUSE.csv trước khi chép. ART_PROMPTS.md chỉ để truy xuất nguồn, không chạy lại.

## Bảo toàn công việc

Đọc AGENTS.md nếu có, docs/PROGRESS.md, docs/b1 và kiểm kê A7. Kiểm tra nhánh, git status, HEAD và GitHub dev. Mốc tham chiếu 055318248a255f8739db9f156369fe9537f0e5e4 đã có A7. Nếu dev đi tiếp, đối chiếu diff rồi chỉ làm phần thiếu. Báo ngắn mốc và phạm vi trước khi làm. B1 có thể đang sửa cục bộ, đặc biệt concept_slice.gd và animal_behavior_controller_3d.gd. Đọc diff hiện tại, giữ nguyên thay đổi và 6 sheet B1. Nếu Anti khác đang ghi cùng file, đợi bàn giao rồi đọc lại. Không reset, revert, xóa file người dùng, commit hoặc push. Không tự đổi nhánh có thay đổi.

Xác minh SHA-256 và 34 PNG mới. Chỉ chép từng PNG trong manifest vào res://assets/concept_a/staff/ theo đường dẫn tương đối, không thay cả thư mục. File trùng hash thì bỏ qua, khác hash thì đối chiếu và báo xung đột trước khi ghi đè. Không import ZIP, HTML, CSV hoặc project thử. REUSE.csv liệt kê file đã có trong animals, kiểm tra lại nếu hash đổi. Giữ nguyên 200 sheet khách, manifest, cache A7 và các hành động B1. Không đổi save, logic đơn, thời lượng dịch vụ, giá, thưởng, tiến trình hoặc UI. Không dùng tranh cũ thay thế, không vẽ lại, không lấy idle của khách giả làm nhân viên. Nếu thiếu tài nguyên, cô lập phần chưa đạt và báo tên, kích thước, pivot, vai trò cụ thể.

## Nối vào game

Kiểm tra project.godot và đường F5 qua boot, SceneManager tới scenes/a2/concept_a_slice.tscn. Theo scripts/a2/concept_slice.gd từ nơi tạo cơ sở, _add_facility_staff_sprite và _animate_attendants. Đối chiếu scripts/systems/facility_registry_3d.gd và scripts/master_world/{staff_actor_3d,service_route_state_machine,walkable_ramen_kitchen_3d,walkable_tea_pavilion_3d}.gd với node thực sự đang chạy. Kiểm tra có nhân viên đường đi và sprite đứng trùng nhau không. Mỗi vị trí chỉ hiện đúng một người. Không chỉ sửa cảnh A1 mẫu.

Tạo ánh xạ riêng cho staff theo role và action. Dùng SpriteFrames dùng chung, cắt AtlasTexture từ sheet 1024×256 theo 4 ô ngang 256×256 F0–F3. Neo đề xuất (128,241) trong từng ô. Kiểm tra chân, tỉ lệ giữa dải mới và cũ, hướng nhìn, mirror cả điểm gắn vật và thứ tự che khuất ở zoom chơi. Nạp trước theo nhu cầu, tránh giải mã mỗi frame. Kiểm tra thật sự resolve được prep, work, serve dù cache khách chỉ có 10 action. Chỉ động vật dùng frame. Giữ chuyển động môi trường liên tục.

FPS trong manifest là gợi ý. blink_once giữ F0, thỉnh thoảng chạy 0–1–2–3 rồi nghỉ với nhịp lệch từng người. once phát một lần theo pha. pingpong_once đi 0–1–2–3–2–1–0. while_active chỉ lặp trong lúc làm việc. Không để cập nhật mỗi tick đặt lại F0. Gắn từng pha vào visit/order, khách, ghế và cơ sở thực, tránh chỉ dựa vào busy_until. Xử lý hủy giữa chừng, đổi khách, unload và load lại bằng cách vô hiệu callback cũ, trả slot và dọn đạo cụ đúng lượt. Animation không tạo giao dịch, đơn hoặc lần trả tiền mới.

## Phân công

- B2 • food_stall và food_stall_2 dùng cat_ramen. Từ idle đi bằng chr_cat_walk, tại Prep dùng chr_cat_prep có thớt và dao, tại Cook dùng chr_cat_work có nồi và muôi. Qua Pass, bê tô bằng chr_cat_serve tới đúng bàn rồi phát pass. Tô nằm trong tranh F0–2, chuyển sang bàn lúc F3. Khi khách xong, clear nhận tô rỗng từ F1, wipe có khăn. Giữ lối hông, va chạm bếp, ghế và quầy. Không trượt xuyên quầy để giao món.
- B3 • tea_house và tea_house_2 dùng bear_tea. brew có bát và chổi. chr_bear_walk đi tay không, chr_bear_serve đã có khay, ấm và chén. Đến bàn mới chuyển sang pour tay trống, gắn đúng một ấm rời theo hai tay, nghiêng theo bản lề và căn tia vào chén. Kiểm tra đạo cụ khả dụng. chr_bear_pour có sẵn ấm và tia, chỉ tham khảo. give trao chén tại F2→F3, bow cúi rồi đứng lên. clear có chén từ F0. Tránh nhân đôi chén, ấm hoặc khay.
- B4 • massage_house dùng rabbit_spa, massage_house_2 dùng bear_spa. Chuẩn bị towel, massage khớp vai khách, clean sau khi rời. Khăn đã vẽ trong towel và clean. guest_house và guest_house_2 dùng rabbit_inn. linen mang đồ vải, bed trải chăn, pillow đặt gối khi chuẩn bị phòng. Căn mặt giường và che phần trùng, không phủ chăn lên khách đang nằm. Không cho nhân viên massage khoảng trống.
- B5 • souvenir_shop dùng tanuki_shop gói quà vải, souvenir_shop_2 dùng otter_shrine buộc bùa. wrap → give → bow. F2 còn quà trên tay, F3 đã nhả. Khớp đúng khách. Kiểm tra receive của khách có vé vàng, tránh dùng vé thay bùa hoặc chồng quà. Bow của rái cá đã đứng lên ở F3.
- B6 • Buildings/Watermill_A1 là landmark watermill. Dùng otter_mill tại điểm bảo trì trên bờ an toàn. idle → inspect kính lúp → repair búa gỗ → oil bình dầu → nghỉ, có khoảng nghỉ tự nhiên. Nếu chưa có sự kiện bảo trì, chỉ dùng lịch hình ảnh cục bộ khi cối hiện hữu. Căn búa vào bộ phận cố định ngoài vùng cánh quét, không đứng dưới nước. Giữ WatermillWheelHinge quay quanh tâm. Không thêm dịch vụ, hàng đợi, phí hoặc thu nhập.

## Nghiệm thu

Thêm test tự động cho mapping, 34 sheet, 136 frame, 6 dải tái dùng, không fallback, không nhân đôi actor/đạo cụ, đúng khách, hủy ở các pha, callback cũ, thanh toán một lần, save/load, không đổi kinh tế tại cối. Dùng hồ sơ test riêng, không đụng save thật. Chạy Godot 4.4.1 Compatibility, tests/test_a1_slice_and_service.gd, test_a7_guest_animation_qa.gd, test_b1_staff.gd nếu có và hồi quy hiện hành. Ghi lệnh, số pass/fail, lỗi và phần bị chặn.

Mở F5 có GPU, kiểm tra 720×1280 và 720×1600. Chụp toàn cảnh dọc và zoom chơi, quay đủ chu kỳ từng vai trò ở cả hai biến thể công trình, lúc trống, đông, hủy trước và sau khi trao, đổi khách liên tiếp, save/load. So tay, chân, mắt, viền alpha, đạo cụ, va chạm, chồng lớp và giật giữa các dải. Đối chiếu B1 và khách A7. Lưu bằng chứng và cập nhật docs/PROGRESS.md cùng bảng coverage B2–B6. Báo riêng test máy, quan sát GPU, Android thật, asset thiếu và vấn đề còn lại. Chưa chạy thì ghi chưa kiểm chứng. Không kết luận hoàn tất từ headless hoặc tự đánh dấu B7, C hay D đã xong.

Tên commit đề xuất sau QA

`feat(animation): integrate B2-B6 staff actions across resort facilities`

