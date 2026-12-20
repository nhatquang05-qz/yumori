# Yumori A2.5 • Đêm ở thung lũng

Làm trực tiếp trên dev hiện có. Đọc AGENTS.md nếu có, docs/PROGRESS.md, kiểm tra diff local và HEAD so với 8068acd. Giữ thay đổi của người dùng. Không commit, push, reset, xóa dữ liệu. Godot 4.4.1 GL Compatibility Android dọc. Giữ chu kỳ 900s, tiền tệ A2.4, địa hình R2, suối A2.3, gameplay, save, audio, camera và HUD.

## Đích hình ảnh

Khi dừng ở hồ chính ban đêm, mắt nhìn thấy khách, mặt nước ngọc và nhà tắm đầu tiên. Hai bên là các cụm hiên sáng, đường đi có nhịp sáng tối. Rừng xanh lam tối, vài chấm vàng xanh bay chậm. Không phủ cam toàn màn hình, không cháy trắng, không biến rừng thành dây đèn. Giữ khoảng tối giữa các cụm. Ban ngày vẫn thấy vật liệu gỗ, đá và giấy.

## Gói kèm theo

Chép có chọn lọc assets/night25, data/night25.json, scripts/a2/forest_fireflies.gd và shaders/master_world/forest_fireflies.gdshader vào res:// tương ứng. Hai PNG preview và prompt để ngoài project. Đọc JSON bằng cách hiện có của layout, bảo đảm JSON và texture nạp động có trong export. PNG RGBA, lọc linear, fix alpha border, mipmaps khi zoom xa. Không kéo méo ảnh. Script đom đóm là mẫu chạy độc lập đã thử logic headless 4.8, cần kiểm tra shader thật trên 4.4.1 và sửa nếu cần.

## 1. Chiếu sáng khu hoạt động trước

- Trong scripts/a2/concept_slice.gd xem _sync_ground_light, _refresh_light_mask, _unlit_scenery, cách lấy material và built_vis. Tách đèn khỏi tint tối chung để tránh nhân đôi. Tận dụng night, twilight và cache hiện có cả khi load giữa đêm, chuyển LOW, xây mới.
- scripts/a2/valley_light_mask.gd dùng 512×768, 8 px/m. Giữ R tiếp xúc, G tán, A bóng hiên. B là ánh vàng lấy max. Trong update sau duplicate thêm vùng sáng mềm cho sân từng nhà đã xây. Thử tâm trước cửa 1.2m, bán kính ngang 0.72 × chiều rộng nhà, dọc 2.8m, mạnh 0.32–0.46. Với main_onsen thêm vùng khoảng 5.4 × 4.4m, mạnh 0.48, hồ phụ 0.33, bồn riêng 0.25. Không để bệt một màu. Giữ bóng tiếp xúc. Chỉ cập nhật mask khi xây hoặc đổi bố trí, không mỗi frame.
- Mask đất không chiếu lên khách, hiên hoặc mặt nước. Trong concept_bath.gdshader và valley_water.gdshaderinc giữ màu ngọc sáng hơn ở hồ chính, phản quang vàng cục bộ gần mép sau theo vị trí đèn đã chốt. Tách hệ số riêng cho hồ, không nâng đồng loạt suối, thác, hồ koi. Kiểm tra shader khách và nhân viên, nếu quá tối thì nâng nhẹ độ sáng phần RGB theo vùng phục vụ, giữ alpha, animation, màu lông và khăn. Ưu tiên tham số vật liệu sẵn có hoặc lấy mẫu mask theo vị trí chân trong vertex khi phù hợp, không duyệt mọi khách mỗi khung. Điều chỉnh valley_facade.gdshader để cửa sổ, noren và quầy dễ đọc, tránh làm mái phát sáng.
- Đích thử ở cùng góc đêm cũ và mới là vùng khách và hồ trung tâm sáng hơn khoảng 20–30%, rừng gần như giữ nguyên. Xem bằng mắt, không ép thông số khi mất nét.

## 2. Đèn sân vườn và hiên

- data/night25.json có 36 vị trí gợi ý theo UV layout mét, 4 đầu cầu, 9 hiên theo site, 6 cụm rừng. Sơ đồ chỉ dẫn bố cục. Chốt theo scene thực tế, lưu tọa độ cuối ổn định. Dùng hệ local của Vegetation và cách đổi tọa độ A2. Lấy Y thực từ mặt R2 ngay tại chân, không đặt Y=0 hàng loạt. height_m là chiều cao, pivot và core là UV ảnh gốc trái trên. Với chochin chân lệch trái, lật cả pivot và core khi cần đối xứng.
- Kiểm tra từng điểm với lane, Q, entry, exit, service, sight, bậc, cây, bờ suối và camera dọc. Dời dọc mép hoặc bỏ khi che khách. Không đổi nav, collider hoặc thêm vùng bắt chạm. Đối chiếu 5 dấu đèn cũ trong _init, đèn đá có sẵn và đèn treo của từng nhà. Thay mẫu hoặc dùng lại nếu gần nhau dưới ~2.2m, đồng bộ dấu sáng đã dời. Không cộng cả hai. Không cố nhồi đủ 36.
- Hai trụ cedar sau hồ, yukimi thấp phía trước, tre ở bồn riêng, đỏ ở cổng và quầy mì, sakura ở trà và quà. Bridge A/B là tim lối đi, bắt buộc gắn lên trụ lan can phía xa camera tại mỗi đầu, theo transform cầu thật. Hiên gắn vào built_vis ở móc hoặc tường thật, tránh chồng lantern cũ, giữ chuyển động bản lề. Không treo lơ lửng khi chưa xây.
- Mỗi đèn đứng có bóng chân nhỏ và dấu B bán kính 1.2–2.3m, mạnh 0.4–0.8 theo loại. Đăng ký trước lần update đầu, đèn theo nhà chỉ stamp khi active. Dùng core và màu giấy để tăng sáng cục bộ, quầng additive mờ có depth test, giới hạn gọn, không xuyên mái. PNG đã vẽ lõi vàng nên giảm bão hòa và độ sáng lõi ban ngày. Gom theo texture bằng MultiMesh hoặc atlas có padding. Không dùng OmniLight3D từng đèn, không bật bloom toàn cảnh.

## 3. Đom đóm

- Tạo một node từ script mẫu dưới Vegetation sau _rim.build. Với forest lấy Vector3 local tại đất thật từ mesh rìa đã dựng, dịch 3 điểm đầu ra thảm cây cạnh khe suối, tránh đá che và đường khách. Truyền PackedVector3Array vào setup một lần. Script tự cộng chiều cao bay. Gọi sync(env_3d.night_factor, settings.graphics_quality == "LOW", settings.reduced_motion) sau setup, trong đồng bộ sáng và khi đổi settings kể cả giữa đêm ổn định.
- Một MultiMesh, 5 con/cụm, LOW 2. Shader tự tạo lõi và halo, quỹ đạo và nhịp riêng. Ban ngày ẩn, giảm chuyển động giữ chấm tĩnh dịu. Không đổi âm thanh. Kiểm tra AABB và depth test khi pan, không hiện qua nhà, không nhân node khi vào lại world.

## Nghiệm thu gọn

Godot 4.4.1 GL, xem cùng góc hồ chính đêm trước và sau. Pan một vòng qua sân Bắc, hai cầu, quầy phía Nam và mép suối. Kiểm tra khách đang phục vụ, chuyển ngày đêm, xây một nhà, LOW, giảm chuyển động, reload đêm. Kiểm tra shader log và draw calls nhanh cùng góc. Nếu được giữ một ảnh so sánh hồ chính để chủ dự án xem. Không yêu cầu benchmark dài, full regression hay export. Ghi file đổi, số đèn thực, lỗi còn lại và kết quả thật vào docs/PROGRESS.md. Không báo Android nếu chưa chạy thiết bị. Dừng ở A2.5.

Commit đề xuất — feat(world): light onsen courtyards and add forest fireflies
