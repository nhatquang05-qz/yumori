# Yumori A2.2 · Thung lũng onsen theo Concept V2

Anti, triển khai theo thứ tự dưới đây trên dev, D:/Project/yumori, Godot 4.4.1 GL Compatibility. Bắt đầu bằng docs/PROGRESS.md, AGENTS.md nếu có, git status và diff từ a1f628a. Nếu layout mới hơn, đối chiếu trước khi dùng dữ liệu thử. Tôn trọng sửa đổi local, không tự commit, reset, push, xóa hoặc phát hành. Không di chuyển 18 công trình, hai cầu, thay camera nhằm giấu lỗi, thay save, kinh tế, tốc độ hay nhịp dịch vụ. Giữ tiếng Việt, dáng đi, luân phiên bể, sửa nhấp nháy, lối bảo trì cối và quyền điều khiển camera. D5.6 tiếp tục hoãn. Các món trong gói thuộc cảnh nền mặc định, không qua shop hay kho.

## Hình ảnh đích

Theo ảnh Yumori-Concept-V2 của chủ dự án. Nhìn lướt trên điện thoại phải thấy dòng mát từ thác đi qua cối và hai cầu, hồ ngâm nóng yên hơn, nhà trọ nằm trên cao, rặng cây và vách đá khép thung lũng. Bậc thang phải dẫn đến sân khác cao độ. Chỗ nghỉ có dấu vết sinh hoạt. Chừa khoảng yên ở lối đi và mặt nước. Không sao chép ảnh làm background hoặc đổi lại layout trước A2.1.

Giải nén ngoài project. Chép phần bên trong art/ vào gốc repo. Import PNG, giữ .import. Hai ảnh preview, qa và hướng dẫn ở ngoài game. design/props.json là gợi ý ID, pivot và chiều rộng theo mét, giữ tỉ lệ ảnh. Dùng loader hiện có sau khi kiểm tra đường dẫn hoặc ResourceLoader với đường dẫn đầy đủ. design/stream-trial.json là dữ liệu thử riêng, không thay cả world_layout_a21.json. Dùng một nguồn dữ liệu runtime duy nhất, chẳng hạn chuyển profile vào trường mới của layout và để đường cũ làm fallback. Không để hai đường đang hoạt động khác nhau.

## A2.2.1 · Đường suối và bờ

- Hiện 5 điểm đầu của river cùng U=7 từ V=-36 đến 10. scripts/a2/concept_slice.gd::_stream_waypoints chia đều từng đoạn thẳng trước khi làm trơn, nên thêm mẫu đơn thuần không sửa được dáng suối. Dùng 35 điểm thử [u,v,full_width_m,relative_flow] theo hệ UV layout. Nội suy Catmull–Rom đồng nhất trên các điểm gốc, lặp điểm đầu/cuối, sau đó lấy lại mẫu theo chiều dài cung khoảng 0,20–0,30 m. Không chạy spline hai lần. Giữ mẫu chính xác giữa cầu. Hạn chế độ cong nếu mép trong gập. Đầu nguồn có lòng hứng rộng, khúc trước onsen chính ôm về phía Tây, hạ lưu nghiêng qua C1 rồi đổi hướng ở bãi sỏi.
- scripts/master_world/master_river_3d.gd::get_dense_river_samples trả cùng chuỗi tâm, tangent, normal, width, dist và flow cho mesh, bờ, bọt, mask nền, va chạm và get_water_exclusion_polygons. Cache khi build, hủy khi rời world. Không cộng get_width_at_fraction lần nữa nếu dùng width mới. Mesh, mask và nav hiện có chỗ dùng 10, chỗ dùng 6 subdivisions. Giữ cùng hình học khi đổi mật độ. Bảo toàn biên an toàn nav và chỉ khoét dưới mặt cầu. Đảm bảo UV dọc liên tục.
- Giữ C2 (7,-13) và C1 (0,19) với tiếp tuyến nước vuông góc trục cầu. Bảo toàn vị trí và hướng mặt cầu, rail, cửa vào, bề rộng 2,65 m tại tâm cầu. Đo cả hai đầu, không đặt đá trên đường lên cầu. Không dùng abs(u - _layout.river[0].x) làm khoảng cách tới sông cho cây/đá. Đo đến mép mới tại vị trí thực.
- Kiểm tra đặc biệt trục bánh cối ở V gần -23 và lối ra guest_house_2 (4,-26.2). Bánh phải chạm nước, bục sửa, chân rái cá và cửa khô. Giữ hiệu chỉnh đá quanh trục và logic _separate_bank_card. Nếu cần nắn bờ cục bộ, không dời công trình. Không cho lộ khoảng trống giữa mép bờ và mặt nước.
- Bờ vẫn liên tục nhưng tránh hai hàng đá đều. Hiện _build_concept_banks chọn hai mẫu đá và hai mẫu cây. Thay một phần bằng nhóm bank_*. Phía ngoài khúc cua dùng đá dựng và lộ rễ, phía trong bãi sỏi và diên vĩ. Vùng phẳng dùng thềm đá thấp xen sỏi ướt. Không dựng đá cao thành hàng trước mặt thú. Đặt bọt sau đá chắn dòng thay vì phát theo mỗi 15 viên.

## A2.2.2 · Nước có hướng và sức sống

- shaders/master_world/concept_stream.gdshader đang trộn màu sáng theo upper = 1 - smoothstep(4.0,4.85,UV.y). V dọc tăng 0,16 mỗi mét nên hiệu ứng tắt hẳn sau khoảng 30,3 m. Áp dụng bảng màu trong trẻo trên toàn tuyến. Chuyển bằng độ sâu tương đối và tốc độ cục bộ, không làm một dải xanh đồng màu hoặc tô trắng toàn mặt. Giữ đáy sỏi gần bờ, xanh ngọc sáng ở nông, xanh lam ngọc sâu ở giữa. Thử màu tham chiếu sRGB #85DED0, #38B9BE, #258C9B, bọt #FFFBEA. Dùng uniform source_color hoặc chuyển không gian màu đúng một lần. So màu sau compositing thật với nền và ban đêm. Không tăng saturation cả world.
- Tách tọa độ đáy neo theo thế giới khỏi vệt sáng chạy xuôi. Tính pha dọc bằng tổng ds / max(relative_flow,0.1) khi tạo mesh, truyền qua UV2 hoặc kênh phù hợp. Dùng pha trừ sim_time nhân tốc độ. Không nhân thời gian trực tiếp với tốc độ từng đỉnh gây rách pha sau nhiều phút. Hai lớp gợn khác tần số, vệt mỏng bị ngắt, phản quang di chuyển theo dòng. Không kéo giãn sprite, không biến nước thành băng chuyền.
- Vũng sau thác và chỗ bánh quạt chạm nước có bọt cục bộ và vòng loang. Đoạn hẹp vệt dài hơn, vũng rộng có mặt nước nghỉ và xoáy nhỏ, vài cánh hoa theo tangent rồi tan trước khi ra khỏi bờ. Giới hạn số hiệu ứng đang thấy, không tạo node cho từng viên đá. Giữ bể tắm và koi dùng shader riêng. Bể nóng chỉ gợn nhẹ khi thú xuống nước, hơi thưa không che mặt.
- Kiểm soát sau 0 s, 30 s, 3.600 s mô phỏng để phát hiện đứng hình hoặc nháy. So thác, C2, ngang hồ và hạ lưu C1 lúc ngày và đêm. Tách hai bước hình học và shader để so được nguyên nhân.

Commit gợi ý — feat(world): shape the stream around both bridges and animate local currents

## A2.2.3 · Địa hình và bậc thang có chiều cao

- Làm thử trước ở một lối phía Bắc. concept_ground.gdshader hiện chỉ tô bậc trên mặt phẳng. _sample_walkable_elevation trong scripts/living_artwork/animal_behavior_controller_3d.gd mới tính mặt cầu. Không chồng ảnh bậc lên nền. Tạo mặt sân trên, mặt dựng kè, mặt bậc, cạnh bậc nhận nắng và bóng tiếp xúc dưới chân tường. Lối đi xuống phải nhìn thấy ít nhất một mặt đứng.
- Đề xuất sơ bộ theo hai hàng kè thật tại V khoảng -11,24 và -22,32. Sân hồ 0, sân bồn riêng +0,60 m, sân trọ +1,32 m. Thử 4 bậc 0,15 m và 5 bậc khoảng 0,144 m, mỗi mặt bậc sâu 0,36–0,42 m. Chỉ mở bậc nơi có đường kết nối thật. Không tạo bậc trước cửa ngang cốt. Thay lớp sọc shader tại vùng đã làm mesh. Dùng sườn dốc tự nhiên dần về 0 ở chân cầu, gần suối và điểm tiếp giáp. Không nâng cả bản đồ theo tọa độ V, đặc biệt không nâng bờ Đông hoặc tách cầu khỏi mặt đường.
- Dùng một hàm cao độ theo UV cùng vùng sân, lối bậc và dốc. Dùng chung cho hình học, bóng, root công trình, hàng chờ, khách, nhân viên, marker, ghế, bồn, điểm tiếp cận, hit test và projecting input từ camera. Tránh cộng Y hai lần khi con đã theo parent. Đo cao độ mặt cầu ưu tiên trong deck. Giữ quyền điều khiển Y của hoạt ảnh phục vụ trong bồn, ghế và khi chuyển tiếp.
- Sửa vùng bake của _bake_slice_navigation đồng bộ, không để mặt phẳng đi xuyên dưới sân. Dùng ramp liên tục cho navigation tại lối bậc, không cho cắt qua kè. Đặt chân theo độ cao liên tục ở bước đi, không teleport theo bậc. Kiểm tra khách đi hai chiều, không lơ lửng hoặc chìm. Giữ GUEST_STRIDE_M và tốc độ. Nếu chưa đạt, để thử nghiệm cao độ sau cờ tắt mặc định, báo rõ và tiếp tục phần độc lập. Không làm hỏng world hiện tại để chốt hình.

Commit gợi ý — feat(world): build walkable terraced courts with grounded stairs

## A2.2.4 · Rìa map và nhịp sinh hoạt

- Vùng bake đang khoảng U [-24,23], V [-37,40]. Camera có vùng hiển thị lớn hơn. Đo footprint thật ở bốn góc và zoom xa thay vì lấp kín 220 m. Lớp gần đặt đá thấp, gốc và bụi hoa rải từng cụm lệch. Lớp giữa dùng edge_cliff, edge_cedars và sườn đồi có khối thật, chừa khe nhìn ra thác và dòng thoát ở Tây Nam. Lớp xa dùng tán cây mềm hơn, giảm tương phản và sương ấm. Phía trước cổng chỉ dùng cây thấp, lùi cây lớn về hai góc. Không dàn cây thành vòng đều hoặc nhốt camera.
- Bắc là vách ẩm, thông và thác. Tây là sakura và rêu. Đông là tre, lá phong và mái củi. Nam có hoa thấp, đèn và khoảng thở. Không bắt buộc cùng một mật độ. Đặt theo cụm có seed cố định, tránh lặp mẫu chủ đạo trong hai cụm sát nhau. Chọn hướng trước, ngẫu nhiên nhẹ scale đồng nhất sau. Không lật mọi cụm thành đối xứng. Sprite cây lớn dùng lớp ngoài, giữ chuyển động lá gần camera bằng hệ thống cũ. Không uốn cả thân đá và rễ.
- Trong _build_landscape, thay mẫu rập khuôn hai bên cửa cùng moss_rock, azalea và grass_patch bằng bố cục theo công năng. Một nơi có ghế khăn và chai sữa cạnh đường ra bể, một nơi có kệ guốc dưới hiên, vòi tre bên bờ với tia nước riêng, phên hoa trà che phía sau bồn, giỏ yuzu ở quầy và đèn thấp ở chỗ rẽ. Không nhân đôi đạo cụ hoạt ảnh hoặc lấp kín. Không che tay phục vụ hoặc vùng chạm. Rà lại cả carve của vật cũ khi bỏ chúng.
- Ánh sáng ban ngày giữ tông kem ở đá lát, bóng mát xanh dịu, mái có bóng dưới hiên, cửa sổ và đèn điểm vàng mật ong ngay cả lúc sáng. Tối giảm sáng nền và giữ vài vùng ấm cạnh cửa, dùng emissive/mask chung thay nhiều đèn động. Bảo toàn thời gian ngày đêm. Batch theo texture và vùng bằng MultiMesh nếu hợp lý, culling vùng xa, không clone material cho mỗi món.

Commit gợi ý — feat(art): layer the valley edges and add lived-in onsen details

## A2.2.5 · Nghiệm thu có mục tiêu

Lấy mốc trước bằng local hiện tại, cùng save tạm và camera. Thử khởi đầu và đủ 18 công trình. 720×1280 và 720×1600, xem bốn góc và zoom mặc định/xa. Chỉ cần một ảnh ghép 4 khung từ Godot gồm thác/cối, bậc nhìn nghiêng có khách, hồ chính/cầu Đông, hạ lưu/cổng. Không cần video hay full regression. Kiểm tra một lượt đi từ cổng tới 70 entry/exit/Q, sai số đầu đích ngang tối đa 0,30 m như mốc A2.1. Đo thêm Y tại bậc và hai đầu cầu. Test khách ngược chiều ở cả hai cầu 30 FPS, tách lỗi có sẵn khỏi hồi quy. Không sửa AI hàng chờ ngoài phạm vi. Kiểm tra một lượt vào/ra bể, cối bảo trì, chạm nhà trọ và đổi zoom. So số draw call, thời gian khung hình và bộ nhớ cùng góc nếu có render. Không suy diễn GPU từ headless, không báo Android thật nếu chưa chạy.

Cập nhật docs/PROGRESS.md theo kết quả trực tiếp. Báo file thay đổi, ảnh, các điểm phải nắn, trạng thái cao độ, PASS/FAIL/NOT TESTED. Dừng ở A2.2. Không khởi động D5.6.
