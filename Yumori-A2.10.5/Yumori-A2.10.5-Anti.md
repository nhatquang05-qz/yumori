# Yumori A2.10.5 · Sửa đầu kè và bờ suối

Làm trên dev tại D:/Project/yumori, Godot 4.4.1 GL Compatibility. Đọc AGENTS.md nếu có, docs/PROGRESS.md và git status. Mốc kiểm tra aa13b1da42f012d5451dc75b0ac72f9f47e192f6. Nếu có phần đang làm dở thì giữ nguyên. Không commit, push, reset, xóa dữ liệu hay xuất APK. Dùng cảnh A2 đang chạy. Giữ giới hạn camera A2.10.4, các suối phụ, thác, cối và ánh sáng. Không bật A3.

## 1. Sửa nguyên nhân ở đầu kè bên trái dòng nước

Đặt camera gần (u=5, v=-22.32), phía đối diện cối nước. Xem cả zoom 7.5 và 21.5. So sánh khi bật/tắt tạm NorthRetainingStones trong lúc debug. Theo scripts/a2/concept_slice.gd, _build_north_courts dừng tường ở u=4.62. Trong scripts/a2/terraced_ground.gd, mặt nối _join có UV.x=2, cao 0.60 → 1.32 tại u=4.65 (BANK), tụ về 0 ở 5.43 (TOE). Shader concept_ground.gdshader tô mặt đứng bằng sand. Đây là vùng tam giác nâu thấy trên ảnh. Dốc cỏ cạnh đó rơi 1.32 m chỉ trong 0.78 m.

- Giữ nguyên height, _patch, _join, lưới va chạm và dữ liệu sinh navigation. Sửa bề mặt nhìn thấy và hình dáng đoạn kết kè. Tách riêng vùng này khỏi bậc thang, tránh đổi toàn bộ UV.x=2. Không xóa mặt nối làm hở nền.
- Tạo mũ kết kè bằng vài mặt đá bo góc có hình khối nối hàng trên và hàng dưới, thu dần về phía suối. Dùng cùng SurfaceTool và vật liệu kè nếu phù hợp. Đo đỉnh và chân ở cả hai đầu từng đoạn theo _ground.height(Vector2(u,v±0.05)), không lấy chiều cao trung điểm cho cả đoạn. Lấy BANK, TOE và flight từ ground. Tách đoạn ở BANK, xử lý TOE có chiều cao về 0, không truyền h=0 cho _wall_stone vì hàm chia cho h. Tránh mặt đồng phẳng, khe hở, vuông cụt và kéo UV dọc.
- Trên dải dốc cỏ sát bờ từ thác xuống ngang cối, chuyển sang vỉa đá lẫn đất rêu. Dùng mặt bên có UV theo chiều cao hoặc chiếu texture theo mặt dốc, tránh kéo dài cỏ bằng world_xz. Làm mép trên hơi bất quy tắc, chân kè chìm nhẹ vào đất. Dùng wall_end hoặc fern_ledge điểm nhẹ sau khi đã xử lý hình học. Không che cả dốc bằng dãy sprite.
- Kiểm tra riêng đầu kè dưới gần v=-11.24. Có đoạn hạ cốt vào cầu nên chỉ sửa nếu thực sự lộ mép. Không áp dụng cứng tọa độ kè trên cho cả hai.
- Với sprite sát bờ, lấy lại cao độ sau khi _separate_bank_card và sau dịch chỉnh chân cối nếu có. Tôn trọng không gian local/global, không ép cả nhóm xuống y=0. Nếu đá lệch chân trên dốc, ưu tiên bệ phẳng hoặc bỏ vị trí đó. Không để đá nhô như lơ lửng trên nước.

## 2. Thay mẫu lặp bằng các đoạn bờ có khoảng nghỉ

scripts/master_world/master_river_3d.gd → _build_concept_banks. ROCK_GROUPS có 3/4 mẫu dùng root_rock, SHELF_GROUPS có 5/6 mẫu dùng pebbles. So sánh next == group chỉ loại được chuỗi giống hệt. Không giảm mật độ đồng loạt thêm lần nữa.

- Dùng lịch sử riêng từng bờ theo khoảng cách thật. Không tái dùng cùng hình nổi bật trong 7–10 m, kể cả khi lật ngang. Không lặp cùng cặp liền kề hoặc đảo cặp trong 2 cụm gần nhất. Nếu cạn ứng viên, để bờ thoáng. Tránh hai bờ đối xứng. Dùng seed cố định, không thêm xử lý mỗi frame.
- Từ thác đến hết cối, mỗi bên tối đa một root_rock. Không lặp mô típ root_rock + slate + fern như ảnh. Thác ưu tiên đá tự nhiên, mép cối có rêu thấp, đoạn thoải xen cát ướt, cỏ hoặc khoảng trống. Khúc cua ngoài có một điểm đá, cua trong có bãi bồi. Hoa màu đậm chỉ là điểm nhấn xa nhau.
- Cho phép cụm 0, 1 hoặc 2 món, thỉnh thoảng 3. Sửa logic first/member vốn chỉ ghi cụm khi có món thứ hai. Bảo đảm bước remaining luôn tăng kể cả khi bỏ cụm, không có vòng while vô hạn. Không ép rải đủ mọi mẫu. Giữ khoảng trống hai cầu, mặt nước, _build_bank_foam, 12 điểm bọt, hai hướng xoáy và seed hiệu ứng tách biệt.
- Thay thế vật thể cũ thay vì cộng thêm. Mục tiêu không vượt mốc 210 chi tiết hai bờ của A2.10.4, tính cả vật thể trong batch mới. Giữ MultiMesh cũ cho hình cũ. Không tăng node theo số vật thể.

## 3. Bộ ảnh kèm theo

Giải nén ngoài repo. Chép 3 file của atlas/ vào res://assets/concept_a/bank105/ nếu dùng helper. PNG 1024² trong suốt, JSON lưu rect, pivot và chiều rộng đề xuất. individual/ là bản rời dự phòng, không nhập trùng. Dùng lossless, fix alpha border. Kiểm tra JSON được đóng gói khi export về sau.

bank_batch_105.gd là helper tùy chọn cho phần mới. Khởi tạo một lần trong _build_concept_banks, gọi append_prop(key, support, facing, width_m, flip) cho từng món sau khi đã duyệt khoảng cách và vị trí, rồi finish(_bank_props_root) đúng một lần sau cả hai bờ. support là tọa độ chân local của parent, không cộng thêm nửa chiều cao. facing là Basis(Vector3.UP, PI/4.0) chưa scale. Đưa các vật cạnh cối qua bước kiểm tra chân cối trước khi thêm. Không đưa tên atlas qua ConceptArt.texture theo đường dẫn a22. Có thể tích hợp vào batch tương đương của dự án nếu giữ đúng pivot, alpha và thứ tự chiều sâu. Riêng wall_end chỉ để hoàn thiện mép nếu cần. Không chồng cả hai cách dựng.

## 4. Nghiệm thu gọn trên PC

- Pan từ thác xuống cối và hai cầu ở zoom gần và thường. Xem cả hai bờ. Không còn tam giác nâu trơn, cỏ kéo vệt, nắp kè vuông cụt, đá lơ lửng, nhấp nháy hay cụm quấn rễ lặp. Kiểm tra nhanh màu kè lúc đêm và cối quay.
- Đếm số sprite thật bao gồm batch mới. Báo số root_rock, slate, pebbles và khoảng lặp nhỏ nhất từng bờ. So sánh hash mặt sông, va chạm và nav với mốc trước nếu có probe. Chạy thử một lần qua mỗi cầu. Không cần full regression.
- Báo file đổi, kết quả thực tế, điểm còn vướng. Cập nhật docs/PROGRESS.md và để game mở ở đầu kè trên cho người dùng xem.

Commit đề xuất sau nghiệm thu

fix(world): finish terrace abutments and vary riverbank clusters
