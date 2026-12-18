# Yumori • Sửa di chuyển, giữ nâng cấp, căn bồn và tích hợp C1–C6 trên dev

## Yêu cầu bổ sung bắt buộc cùng đợt C1–C6

Ba sửa đổi dưới đây thuộc cùng nhiệm vụ. Chúng được phép thay đổi chuyển động, căn bồn và thao tác UI giữ nút trong phạm vi mô tả. Giữ nguyên giá, chi phí, save và quy tắc giao dịch. Đọc hết cả phần C bên dưới trước khi thực hiện. Mốc kiểm tra local mới hơn là dev 1bae8c1 đã có B2–B6. Xác minh lại HEAD và B7, không tự xem B7 là đã xong. Tiến hành các sửa đổi độc lập ngay. Không chạy lại prompt A hoặc B đã hoàn thành.

### 1. Mọi khách và nhân viên phải bước đi, kể cả đoạn cực ngắn

- Rà toàn tuyến thực tế trên F5, gồm xếp hàng, tiến lên một chỗ, lễ tân, qua cầu, tới ghế, từ quầy đến bàn, giao nhận, dọn, massage, ryokan, bồn, cối, quay về, hủy và đổi lượt. Kiểm tra cả công trình thứ hai, các cấp nâng, lối phụ. Không được lướt kiểu CSS, tăng tốc lao tới, dịch chuyển tức thời hoặc trượt khi đứng yên. Cấm cả đoạn ngắn sát đích.
- Điểm đã thấy ở 1bae8c1 gồm scripts/a2/facility_staff_actor_3d.gd move_to_local (tween và nhánh gán position khi dưới 0.02), scripts/a2/concept_slice.gd _tween_guest_position cùng các chỗ gọi 0.25/0.35/0.38 giây, scripts/master_world/staff_actor_3d.gd (đặt thẳng về đích), scripts/living_artwork/animal_behavior_controller_3d.gd. Truy tiếp registry, route, loader, mọi chỗ ghi position/global_position, reparent, offset sprite và callback hoàn tất. Rà cả dịch chuyển do đổi pivot/frame và đổi cấp công trình. Không chỉ đổi easing sang linear hay chạy walk trên tween cũ.
- Mỗi actor chỉ một nguồn điều khiển di chuyển. Theo lối đi thật bằng bước vật lý có giới hạn tốc độ theo delta, không đặt thời lượng cố định bất kể khoảng cách. Không cắt góc xuyên bàn, quầy, thành bồn, người khác hoặc mép cầu. Giữ hướng, độ cao, collision và bán kính. Nếu bị chặn, dừng bước, chờ hoặc tính lại đường. Không ép tới đích khi hết giờ.
- Trước dịch chuyển ngang phải vào đúng pose bước. Đồng bộ pha chân theo quãng đường đi thật, neo chân trụ, đổi chân thật, không chạy tại chỗ. Đoạn ngắn vẫn có nhấc chân → bước nhỏ → đặt chân nhìn thấy được, giảm sải và tốc độ cho khớp. Không có ngưỡng cho phép snap. Sai số số học không đáng di chuyển thì giữ nguyên tọa độ, tuyệt đối không nhảy nốt đoạn cuối. Chỉ chuyển sang ngồi, tắm, nhận, trao hoặc làm việc khi đến nơi và đặt chân. Vào/ra bồn cần đi tới đúng điểm lên xuống, bước qua bậc rồi hạ/nâng thân tại chỗ theo tư thế, không bay xuyên mép. Không dùng fade, ẩn/hiện hoặc đổi parent để che dịch chuyển.
- Kiểm tra từng role B1–B6 có chu kỳ chân thật khi đi tay không và mang vật. Dùng walk/carry đúng loài, trang phục, đạo cụ. Không đổi thành khách hoặc lấy idle/serve đứng yên trượt qua. Với thao tác trong tầm tay giữ chân đứng tại chỗ và dùng động tác tay. Nếu thiếu tranh cho đoạn bắt buộc di chuyển, ghi rõ role, action, hướng, trang phục, đạo cụ, kích thước, pivot, số frame cần tạo. Không tự vẽ bằng code hoặc kết luận đã đạt. 36 PNG C là đạo cụ tĩnh.
- Thay callback Tween.finished bằng sự kiện tới nơi đúng visit/token. Hủy an toàn khi đổi lượt, callback cũ không được kéo khách về, mở khóa sai slot hoặc trả tiền lần hai. Giữ thời lượng phục vụ đã thiết kế, tính từ khi thực sự sẵn sàng. Không vô hiệu tween camera, UI, môi trường và đạo cụ hợp lệ.

### 2. Nhấn giữ để nâng cấp liên tiếp trên tất cả nút nâng cấp

- Rà yumori_ui/hud.gd, HUD kế thừa, danh sách, popup chi tiết, thanh Quick Upgrade, nhân viên và mọi nơi phát quick_upgrade, building_upgrade, building_upgrade_bulk, staff_upgrade. Chạm nhanh hoặc click một lần vẫn đúng một thao tác theo chế độ đang chọn. Giữ chuột trái hoặc một ngón tay thì sau khoảng 350 ms bắt đầu lặp, gợi ý 140 ms/lần rồi rút dần tới 80 ms/lần. Nhả ngừng ngay, không phát thêm click sau giữ. Cho phép chỉnh nhịp ở một nơi. Đừng lặp nút đổi chế độ, mở khóa, xây mới, quảng cáo, mua tiền thật hoặc nhận thưởng.
- Với danh sách cuộn, chỉ xác nhận tap khi thả hợp lệ hoặc bắt đầu giữ sau ngưỡng, kéo cuộn không được mua. Quản lý pointer ID duy nhất, chống touch phát kèm mouse giả lập. Dừng khi trượt ra, hủy touch, mất focus, pause, modal, chuyển trang, đổi mục tiêu/chế độ, nút disabled, max, hết tiền/tim hoặc giao dịch lỗi. Không cộng dồn lượt khi tụt FPS. Không spam toast, âm hoặc rung.
- Đặt bộ điều khiển giữ ở HUD sống qua các lần vẽ lại. Mỗi nhịp xác nhận đúng nút logic đang dưới ngón tay, đúng action/id/mode, không giữ callback của node cũ. Nếu HUD dựng lại cùng nút thì giữ vẫn chạy. Nếu nút đổi sang mục tiêu khác thì dừng để tránh tiêu nhầm. Dùng lại dispatch_action và manager. Tính lại giá, tài nguyên, mức tối đa và số lượng mỗi lần, không thay công thức. Quick Upgrade lấy quote mới gồm id/count/signature từng nhịp, không dùng lại payload cũ, không tự mua mục tiêu kế. Không chạy song song giao dịch. MAX chỉ mua đúng mức hợp lệ.

### 3. Đặt khách vào giữa mặt nước thật của cả ba bồn riêng

Xem QA_REFERENCE/private_bath_before.png. Vòng nước xanh và thân khách đang sát viền gỗ phía trước, phía sau còn khoảng nước lớn. Yêu cầu tâm vùng tiếp xúc thân–nước nằm giữa phần nước nhìn thấy trong lòng bồn. Không căn theo tâm ảnh nhân vật, đầu, chân, đáy PNG, tâm hộp collision, tâm toàn bồn hoặc trung điểm hai lớp trước/sau.

- Đọc scripts/a2/concept_slice.gd phần private_tub, get_tub_soak_world_position, _TUB_SPECIES_OFFSETS, GuestAnimationManifest.get_tub_offset, shaders/master_world/concept_tub_water.gdshader cùng texture và camera thật. Hai lớp dùng để che khuất. Không lấy trung bình Z của chúng. Loại bỏ cách dựa vào cộng hằng Vector3(0,0.24,-0.10) để chữa mọi loài.
- Tạo một nguồn dữ liệu dùng chung cho hình học vùng nước và shader. Xác định phần nước thực sự lộ ra sau khi giao mask lòng bồn với mask nước và trừ mép gỗ phía trước theo hình chiếu camera. Đo khi bồn trống, không tính nhân vật, gợn và hơi. Lấy trọng tâm vùng này trên màn hình, chiếu ngược tới vị trí hợp lệ trong lòng bồn hoặc dùng phép biến đổi UV → quad → world tương đương. Tính cả pivot, kích thước mesh, scale, billboard, camera và khác biệt hình chiếu giữa các lớp. Không hardcode pixel theo ảnh chụp. Cache và cập nhật khi transform, camera, viewport hay model đổi, không đọc GPU mỗi frame.
- Đo neo đường ngấn nước trên frame bath từng loài, gồm gợn đã vẽ sẵn, căn neo đó trùng tâm vừa tính. Bù lệch pose nếu cần, tránh nhấp nhô do đổi frame. Không cộng offset hai lần. Giữ đầu và tai nổi tự nhiên, thân dưới chìm, mép trước che đúng phần, gợn trong lòng nước và chỉ một vòng. Không kéo giãn ảnh. Kiểm tra registry, điểm vào/ra, load lại, nâng cấp và mọi chỗ có thể ghi đè vị trí. Không đổi căn chỉnh hồ chung theo bồn nhỏ.
- Thêm debug overlay bật/tắt hiển thị mask, tâm mục tiêu và neo khách thực. Đo sai số chiếu theo từng trục, mục tiêu tối đa 5% bề rộng và 5% chiều cao vùng nước nhìn thấy. So ảnh sạch trước và sau giống góc ảnh gửi kèm. Không chỉ kiểm tra Z nằm giữa hai lớp.

### Nghiệm thu thêm, thực hiện cùng QA C bên dưới

1. Ghi log vị trí, vận tốc, action, frame chân và video tốc độ thường cùng quay chậm. Thử đoạn dưới 0.02, một bước, nhiều bước, đổi hướng, chen hàng, qua cầu đối đầu, hủy giữa đường, vào/ra bồn và sau load ở 30/60 FPS. Không có đoạn dịch chuyển ngang hiển thị mà chân đứng im, nhảy bước cuối, xuyên vật hoặc chạy khi bị chặn. Kiểm thử tự động cả đường đi và chuyển trạng thái, không chỉ tìm chuỗi tween.
2. Với từng loại nút, thử tap, giữ 3 giây, nhả, kéo cuộn, rời nút, mất focus, hai ngón, redraw, quote cũ, đổi mục tiêu, thiếu tiền/tim, sát MAX. So sổ giao dịch và số dư với click tay cùng số lần thành công. Không có lượt phát sinh sau khi nhả.
3. Chạy kiểm tra tọa độ cho 20 loài × 3 bồn × mọi frame bath, hai độ phân giải dọc và zoom chơi/toàn cảnh. Chụp GPU với thỏ giống ảnh lỗi, loài nhỏ và lớn. Báo sai số lớn nhất, trường hợp chưa đạt và bằng chứng hình ảnh.
4. Tách báo cáo ba lỗi và C1–C6. Chạy hồi quy liên quan. Không dùng headless thay visual QA. Ghi phần còn thiếu, đặc biệt sheet đi bộ. Không tự commit/push.


## Kiểm tra trước khi sửa

Đọc AGENTS.md nếu có, docs/PROGRESS.md, các báo cáo B và git status, diff, HEAD, dev trên GitHub. Mốc kiểm tra local là 1bae8c1. Đọc lại bản hiện hành, đặc biệt scripts/a2/facility_staff_actor_3d.gd và scripts/systems/staff_animation_registry.gd nếu có. Không ghi đồng thời với tác vụ đang sửa cùng file. Không reset, revert, xóa file người dùng, commit hoặc push. Báo ngắn mốc và phần cần làm.

Mở Preview.html offline sau khi giải nén ngoài repo. Xác minh manifest.csv, 36 PNG RGBA 512×512, SHA-256, 6 món mỗi nhóm. Chỉ chép PNG theo path tương đối vào res://assets/concept_a/props/. Bỏ qua file trùng hash. Nếu cùng tên khác nội dung, đối chiếu và bảo toàn bản đang dùng. Không import nguyên ZIP hay tài liệu. ART_PROMPTS.md chỉ để tra nguồn. Không vẽ lại, không dùng ảnh catalog làm nền, không thay A7 hoặc sheet B. Dùng ConceptArt theo quy ước project, không dùng tranh cũ dự phòng.

## Cách nối

Kiểm tra cảnh F5 từ project.godot qua boot, SceneManager tới scenes/a2/concept_a_slice.tscn và scripts/a2/concept_slice.gd. Lần theo ServiceProp, _animate_attendants, registry, node runtime, quầy phụ và các script trong scripts/master_world. Kiểm tra công trình sau nâng cấp và load. Không tạo nhân viên hay vòng phục vụ thứ hai.

Tất cả là PNG tĩnh, hframes=1. Không dùng flipbook hoặc phát 6 món như một hoạt ảnh. Preview chỉ tự chuyển để duyệt. Neo đáy đề xuất (256,480) tức UV (0.5,0.9375). Căn lại điểm cầm, móc, chân và mặt bàn theo alpha thật, mirror và độ sâu khi cần. Giữ tỉ lệ, không kéo giãn. Cặp tô và đĩa phải giữ vị trí và bề ngang vành khi đổi. Cache texture, dùng lại node, không nạp mỗi tick. Không tạo collision từ khung ảnh hoặc cản điểm vào. Chuyển động dùng transform liên tục, bản lề, shader hoặc hạt theo cơ chế hiện có.

Mỗi đạo cụ chuyển giao chỉ xuất hiện ở một nơi giữa nhân viên, vật rời và khách. Đọc cả frame có sẵn đạo cụ của hai phía. Dùng đúng facility, visit, ghế, order và sự kiện thực. Hủy, thoát cảnh, đổi lượt hay load phải gỡ trạng thái tạm và callback cũ. Không thay save, giá, thời gian, thanh toán một lần, hàng đợi, thu nhập, UI hoặc thêm dịch vụ. Không có sự kiện phù hợp thì dùng đúng vai trò trang trí hoặc ghi rõ chưa nối, không tạo giao dịch giả.

## Phạm vi theo manifest

1. C1 • Hai quầy lễ tân, hai hồ chung và ba bồn nhỏ. Trong reception_booth_3d.gd dùng ticket làm texture của _counter_ticket hiện có. Căn tâm vé theo tay, giữ thời điểm bàn giao B1, ẩn ngay khi khách đã có vé trong tranh. Không thêm vé mới. Đặt seal và locker_key trên quầy. Tách towel_basket đầu sạch, soap cạnh bồn, linen_bin ở điểm thu khăn. Giữ khăn và xô Concept A đúng vai trò.
2. C2 • food_stall và food_stall_2. Kiểm tra walkable_ramen_kitchen_3d.gd và quán phụ. Tô đầy dùng food/food_ramen khi mèo nhả tô ở pass F3, sau đó half rồi empty theo tiến độ ăn, ẩn lúc clear F1 đã cầm tô. Kiểm tra khách có tô trong tranh. clear_tray chứa sẵn hai tô, dùng tại nơi thu gom thích hợp. Đặt chopsticks, spoon và condiments vừa tầm trên bàn, tránh nhân đôi.
3. C3 • tea_house và tea_house_2. Giữ tea_kettle_hinged, chén rỗng/đầy, khay và tia trà ở walkable_tea_pavilion_3d.gd. canister, scoop và whisk ở kệ pha. brew đã có chổi và bát, chỉ dùng matcha rời khi tay đã trống. wagashi và sweets_plate là hai trạng thái cùng đĩa, chỉ đổi nếu có ngữ cảnh dùng bánh. Không coi bát matcha là chén của khách.
4. C4 • massage_house và massage_house_2 dùng mat, bolster, oil. guest_house và guest_house_2 dùng futon dưới khách, pillow dưới đầu, quilt che thân và chừa mặt. Phối hợp linen, bed, pillow của thỏ, không chồng thêm vải lên vật có sẵn trong tranh. Kiểm tra khay trà ServiceProp cũ, giữ đúng vai trò nếu cần.
5. C5 • souvenir_shop dùng box, furoshiki, bag. souvenir_shop_2 dùng omamori, ema, display. Thay khay trà đang đại diện bùa bằng kệ bùa đúng vị trí. Quà và bùa đã có trong give F0–2, chỉ hiện vật chuyển giao khi tay đã nhả F3. Không dùng receive có vé vàng thay quà. Không đặt thêm bùa chồng lên bốn bùa có sẵn trên kệ.
6. C6 • Buildings/Watermill_A1. Bố trí toolbox, paddle dự phòng, pegs và grain trên bờ khô, tránh đường đi và vùng cánh quét. Ẩn mallet và oiler tại chỗ cất trong lúc nhân viên cầm đúng món repair hoặc oil. Giữ bản lề bánh xe, không thêm dịch vụ hoặc phần thưởng.

## Kiểm thử và bàn giao

Dùng Godot 4.4.1 Compatibility và hồ sơ test riêng. Thêm test đủ 36 đường dẫn, alpha, chuyển trạng thái đúng ghế, không trùng vật, hủy trước/sau trao, đổi khách nhanh, save/load, thanh toán một lần. Chạy test_a1_slice_and_service.gd, test_a7_guest_animation_qa.gd, test_b1_staff.gd và regression B2–B7 hiện có. Không ghi đè save người dùng.

Mở F5 có GPU tại 720×1280 và 720×1600. Chụp toàn cảnh và zoom chơi. Quay chu kỳ từng nhóm ở cả cơ sở chính và phụ, lúc trống, đông, hủy và load lại. Quan sát tay, bàn, độ sâu, viền nền, vật lơ lửng, lẫn tranh cũ, hiệu năng. Báo riêng kết quả máy, GPU và Android thật. Nếu chưa chạy ghi chưa kiểm chứng. Không kết luận từ headless.

Cập nhật docs/PROGRESS.md và docs/c/COVERAGE.csv theo từng id, node, trạng thái, bằng chứng, phần thiếu và kích thước/pivot nếu cần bổ sung. Ghi rõ món nào chưa nối, tránh nhồi đủ đồ vào một cảnh. Báo diff và lệnh test. Chưa đánh dấu Phase D hoàn thành.

Các commit đề xuất sau QA, tách theo phạm vi
 
fix(animation): enforce grounded walking for guests and staff on every route
feat(ui): support hold-to-repeat on all upgrade buttons
fix(onsen): align bathers with the visible water surface in private tubs


`feat(art): integrate C1-C6 service props across Yumori resort`


