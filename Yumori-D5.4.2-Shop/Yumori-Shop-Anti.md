# Yumori D5.4.2 — Tiệm Tạp Hóa Tanuki

Anti, tích hợp giao diện và artwork sau khi D5.4.1 ổn định. Đọc AGENTS.md nếu có, docs/PROGRESS.md, git status, HUD thực tế và các thay đổi chưa commit. Giữ nguyên công việc đang có. Làm trên dev trong D:/Project/yumori, project.godot ở gốc.

## Nhập ảnh

Giải nén ngoài repo. Chép assets/shop/ vào res://assets/shop/ sau khi kiểm tra trùng tên. Có 25 PNG alpha riêng, vẽ cho A2. Không dùng emoji, placeholder, không vẽ lại, đổi màu hoặc cắt thêm. Dùng shop_assets.json làm bảng tra ID → đường dẫn. Ưu tiên preload hoặc registry typed trong GDScript, tránh phụ thuộc đường dẫn JSON ngoài APK. Không đưa preview, prompt hoặc ZIP vào res://. Không dùng ticket_heart_6h trong danh mục bán, đây là bản dự phòng.

## Luồng và bố cục

- Mở từ shop_bag trong nhóm nút bên phải của yumori_ui/hud.gd. Rà cả scripts/a2/concept_hud.gd nếu override. Dùng nền nút cùng bộ HUD. Cập nhật chiều cao nhóm và vùng chạm cho 4 nút. Tránh đè hướng dẫn, upgrade, notch và navigation bar. Nếu thiếu chỗ giảm khoảng cách trước, vẫn giữ vùng bấm dễ chạm. Không hiện chấm đỏ khi chưa có quà thật.
- Modal dùng theme kem, gỗ, viền nâu và điểm nhấn xanh ngọc hiện có. Đầu trang đặt merchant_tanuki bên trái, tên Tiệm Tạp Hóa Tanuki, nút đóng bên phải. Có thể dùng shop_stall ở trạng thái túi trống. Đừng đặt cả hai ảnh lớn trên cùng một hàng. Hiển thị số dư xu, tim, đá quý từ dữ liệu thật. Không tạo thêm HUD tiền thứ hai nếu vẫn thấy thanh trên.
- Bốn tab cố định, thân cuộn riêng. tab_gifts Quà tặng, tab_tickets Vé, tab_offers Ưu đãi, tab_inventory Túi đồ. Giữ tab và scroll khi cập nhật số dư. Back đóng modal trước, không click xuyên, không pan world khi cuộn. Không làm mất trạng thái tutorial, giữ nâng cấp hoặc thanh âm lượng.
- Với chiều rộng thiết kế 720, ưu tiên danh sách thẻ ngang, ảnh 100–116 bên trái, tên và giá trị ở giữa, nút bên phải. Trên màn hẹp chuyển nút xuống hàng sau. Giữ tỷ lệ, căn giữa, lọc tuyến tính, không kéo giãn. Không đưa chữ lên mặt vé. Ghi rõ tên và thời lượng bằng Label tiếng Việt, không bắt người chơi phân biệt chỉ bằng màu.

## Ánh xạ nội dung

1. Quà tặng dùng gift_free, reward_gold, reward_hearts, reward_gems và ticket_gold_1h. action_video chỉ dành cho thao tác quảng cáo tự nguyện. cooldown_clock dùng cùng thời gian thực còn lại khi có dữ liệu.
2. Vé dùng ticket_gold_15m, ticket_gold_1h, ticket_gold_3h, ticket_gold_6h và ticket_heart_15m, ticket_heart_1h, ticket_heart_3h. Tên mẫu “Vé xu · 1 giờ”. Có thể hiển thị ước tính xu bằng EconomyManager.get_income_per_second_bn() nhân số giây bằng BigNumber, ưu tiên formatter hiện có. Không dùng số dư hoặc thu nhập xu để dự đoán tim. Nếu chưa có rate tim thì chỉ hiển thị thời lượng.
3. Ưu đãi dùng buff_tea Trà thịnh vượng, buff_sakura Hương hoa anh đào, buff_festival Lễ hội đèn lồng, chest_starter Rương tân thủ.
4. Túi đồ dùng lại đúng hình vé. Khi trống ghi “Túi đang trống. Vé bạn nhận sẽ được cất ở đây.” và nút chuyển sang tab Vé.

## Giới hạn và kiểm tra

D5.4.2 chỉ làm UI và tích hợp ảnh. Tách dữ liệu hiển thị khỏi logic mua, nhận, dùng vé và quảng cáo để nối D5.4.3–5. Nếu backend chưa có, chỉ mở bằng chế độ preview debug, action chưa nối phải disabled và ghi “Sắp có”. Không cấp thưởng giả, tự phát quảng cáo, thay đổi D3, schema save hoặc tích hợp SDK. Không hiển thị shop chưa hoạt động cho người chơi release.

Kiểm tra import và truy cập 25 texture, mở/đóng, bốn tab, cuộn, Back và hitbox tại 720×1280 và 720×1600. Kiểm tra nhãn tiếng Việt và số lớn. Nếu có emulator, kiểm tra nhanh bản x86_64. Báo PASS/FAIL/NOT TESTED, danh sách file chỉnh, cập nhật docs/PROGRESS.md. Không full regression, commit, push, reset.

Commit gợi ý — feat(shop): add Tanuki shop artwork and responsive catalog preview
