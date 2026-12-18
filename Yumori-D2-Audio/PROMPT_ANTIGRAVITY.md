# Yumori • D2.6 | Tích hợp âm thanh trong Godot 4.4.1

Anti, thực hiện tích hợp trực tiếp trên nhánh dev của D:/Project/yumori. Mốc đối chiếu a17e60e. Đọc AGENTS.md nếu có, git status -sb và HEAD trước khi làm. Nếu đang ở nhánh khác hãy dừng và báo. Giữ mọi thay đổi của người dùng, không reset, commit hoặc push. Không thay gameplay, save, art, nhịp di chuyển, lịch trình D1, kinh tế hay bố cục HUD.

## 1. Import có kiểm soát

Giải nén bên ngoài repo. Đọc manifest.csv UTF-8 và đối chiếu SHA-256 từng file với nguồn, kiểm tra đường dẫn nằm dưới assets/audio/. Chỉ chép 11 Ogg Vorbis và 23 WAV PCM theo cột path. Bỏ qua file đã trùng hash. Nếu khác hash hoặc cùng stem có đuôi khác, giữ bản cũ, báo xung đột và xét ưu tiên .ogg trước .wav. Không kéo HTML, CSV, tài liệu, mã sinh âm hay ảnh vào Godot. Không commit .godot/. Giữ quy ước file .import của repo.

Đọc data/audio_catalog.json, docs/AUDIO_ASSET_CATALOG.md, scripts/managers/audio_manager.gd, resources/default_bus_layout.tres. Đối chiếu 21 ID catalog trong manifest, giữ nguyên path_stem, volume_db, max_distance và bus. Đăng ký 13 ID ở bảng cuối vào mục gameplay để play_gameplay_sfx(id) dùng được, kể cả bước chân ở thư mục footsteps. Với mỗi dòng tạo entry { "path_stem": "res://"+path bỏ đuôi, "bus": "SFX", "loop": false, "volume_db": số trong bảng }. Không dùng tên file thay các ID cũ.

Giữ AudioManager autoload, cơ chế cache thiếu file an toàn, pool, BGM alias và Master/Music/Ambience/SFX/UI. scripts/managers/game_manager.gd áp dụng settings.audio. Đảm bảo mute, âm lượng lưu, pause/resume khi app mất focus vẫn hoạt động. Khởi động lại game sau khi import để loại cache thiếu file.

## 2. Nhạc và môi trường

F5 qua scenes/boot/boot.tscn và scripts/managers/scene_manager.gd tới scenes/a2/concept_a_slice.tscn. scripts/a2/concept_slice.gd đã tạo WorldSpatialAudio3D. Không thêm manager hay listener thứ hai.

- Trong scripts/master_world/world_spatial_audio_3d.gd, _sync_time_phase đọc env_3d.current_phase. DUSK/NIGHT dùng night, còn lại day. Giữ play_music_state với crossfade 1,5 giây. Kiểm tra việc gọi mỗi 0,35 giây không khởi động lại nhạc hoặc tween. Nếu thiếu env_3d hãy tìm nguồn phase thật của A2, dùng day khi chưa có phase, không tạo đồng hồ mới. Chỉ dùng menu khi có màn menu thực. Nếu chưa có, ghi menu chưa gắn.
- Đặt loop bật cho 11 Ogg khi import, tắt loop cho 23 WAV. Kiểm tra _enable_loop_if_supported của AudioManager. Nhánh _register_world_emitters gán stream trực tiếp, vì vậy bảo đảm stream Ogg spatial cũng loop liên tục, không chờ lần quét sau mới phát lại. Không chỉnh stream của one-shot. Kiểm tra điểm nối qua cuối file.
- Đối chiếu đường dẫn node trong _register_world_emitters với node A2 thực tế sau dựng cảnh. Nếu target null, bỏ qua hoặc đăng ký lại khi node sẵn sàng. Bỏ fallback Vector3.ZERO để tránh dồn tiếng ở tâm. Neo từng nguồn vào vị trí thật của hồ, suối, các quán đang hoạt động, cối nước và chuông. Lọc chim/dế theo phase. Dùng listener theo camera_rig, ưu tiên nguồn gần, giữ max_concurrent_sources = 4 cho nguồn spatial kể cả lúc đổi nguồn. Có hysteresis khoảng 1 m và fade ngắn 150–300 ms, nhả nguồn cũ trước khi chiếm slot. Tránh phát cả cụm quán hoặc để thác lấn nhạc. Không gắn doanh thu cho cối nước.
- Nếu dùng pool one-shot 2D hiện có cho âm thế giới, chỉ chọn sự kiện gần camera, suy giảm âm theo khoảng cách trước khi phát. Đặt lại gain khi tái dùng player. Không sinh player theo từng frame hoặc từng khách.

## 3. Sự kiện một lần

- scripts/living_artwork/animal_behavior_controller_3d.gd có _step_movement và _sync_locomotion_animation. Theo dõi đổi frame chạm đất của dải walk thực, chỉ phát nếu XZ thực sự thay đổi và đang đi. Nếu không có callback frame, dò thay đổi index ở nơi cập nhật sprite. Chọn wood trên cầu/sàn gỗ, stone trên lối đá, grass trên cỏ theo bề mặt thật. Không đoán khi chưa biết vật liệu. Chọn ngẫu nhiên 01–03 khác lần trước cùng nhóm, ưu tiên tối đa hai nhân vật gần, cooldown gợi ý 260 ms mỗi nhân vật và 85 ms toàn cảnh. Dừng khi đứng, chờ bất động, kẹt hoặc ra khỏi cảnh. Không sửa tốc độ hoặc animation.
- Trà chính ở scripts/master_world/walkable_tea_pavilion_3d.gd → _set_kettle_pouring. Trà phụ ở scripts/a2/concept_slice.gd → _set_tea2_pouring. Phát một lần khi dòng rót chuyển từ tắt sang bật, không gọi trong _update_tea2_pour_stream mỗi frame. Từ _begin_facility_service lần tới action thực của hồ chung/bồn riêng và massage. Splash khi thú thực sự vào nước, vải khi khăn chạm, không phát lúc đặt chỗ. Chặn trùng theo khách, lượt và action. Dọn trạng thái khi hủy.
- Kiểm tra bind_gameplay_signals trước khi nối thêm. Đã có service_revenue_earned, building_upgraded, zone_unlocked, quest_completed, animal_discovered cho sfx_coins, sfx_upgrade, sfx_zone_unlock, sfx_quest_complete, sfx_animal_discover. Xác minh autoload đã sẵn sàng lúc bind và không nối hai lần khi reload. scripts/managers/economy_manager.gd có service_paid_at(coins, hearts, at). Phát sfx_hearts_earn khi thưởng tim thực dương, kiểm tra kiểu String của số. Xác minh luồng thưởng A2, tránh phát xu hai lần nếu cả hai signal cùng chạy. Gộp burst trong 150 ms, giãn tim sau xu khoảng 100 ms khi cùng lượt. Không nối vào việc dựng lại overlay. Âm thanh không gọi hàm cộng tài nguyên, hoàn tất dịch vụ hoặc nâng cấp.
- yumori_ui/hud.gd và scripts/a2/concept_hud.gd dùng play_ui_sfx với ui_click cho nhấn hợp lệ, ui_modal_open/close khi panel thực đổi trạng thái. Kiểm tra _animate_modal_open và tránh phát khi render lại. Với _on_upgrade_button_pressed, is_hold_upgrade_active và cancel_hold_upgrade, tách nhấn đơn thành công (sfx_upgrade) khỏi hold lặp (ui_click nhỏ tối đa 1 lần mỗi 250 ms sau lần nâng thành công). Lọc ngay trong callback building_upgraded để không chồng âm. Không phát thêm khi nhả, thiếu tiền, hủy hoặc lỗi. Giữ nhấn xuyên rebuild. Chỉ phát sfx_decor_place và sfx_decor_recall sau thao tác trang trí đã xác nhận nếu có hook thực.

## 4. Kiểm tra giới hạn

Kiểm tra import và ID thiếu. Chạy ngắn một loop qua điểm nối, một lần đổi nhạc nếu có trigger, một SFX dịch vụ, một đoạn bước chân, UI giữ nâng cấp và mute. Quan sát không nhân đôi khi reload và không vượt bốn nguồn spatial. Không chụp ảnh, quay video, full regression, benchmark nặng hay thử mọi loài. Không nhận đã thử Android nếu chưa chạy thiết bị thật.

Cập nhật ngắn docs/PROGRESS.md và docs/AUDIO_ASSET_CATALOG.md theo kết quả. Báo file thay đổi, hook đã nối, ID chưa dùng kèm lý do, kiểm tra đã chạy và phần chưa xác nhận. Nếu thiếu trigger thì để asset sẵn, không tạo tính năng mới.

Commit đề xuất sau khi người dùng duyệt

`feat(audio): integrate original resort music, ambience, footsteps and service sounds`

## 5. Bảng đăng ký mới

Tất cả thuộc gameplay, bus SFX, phát một lần. Cột stem đã đủ tiền tố Godot.

| ID | path_stem | volume_db | Sự kiện |
|---|---|---:|---|

| step_wood_01 | res://assets/audio/footsteps/step_wood_01 | -13 | Chạm chân khi đi trên gỗ |
| step_wood_02 | res://assets/audio/footsteps/step_wood_02 | -13 | Chạm chân khi đi trên gỗ |
| step_wood_03 | res://assets/audio/footsteps/step_wood_03 | -13 | Chạm chân khi đi trên gỗ |
| step_stone_01 | res://assets/audio/footsteps/step_stone_01 | -13 | Chạm chân khi đi trên đá |
| step_stone_02 | res://assets/audio/footsteps/step_stone_02 | -13 | Chạm chân khi đi trên đá |
| step_stone_03 | res://assets/audio/footsteps/step_stone_03 | -13 | Chạm chân khi đi trên đá |
| step_grass_01 | res://assets/audio/footsteps/step_grass_01 | -13 | Chạm chân khi đi trên cỏ |
| step_grass_02 | res://assets/audio/footsteps/step_grass_02 | -13 | Chạm chân khi đi trên cỏ |
| step_grass_03 | res://assets/audio/footsteps/step_grass_03 | -13 | Chạm chân khi đi trên cỏ |
| sfx_tea_pour | res://assets/audio/gameplay/sfx_tea_pour | -9 | Bắt đầu tia trà |
| sfx_bath_splash | res://assets/audio/gameplay/sfx_bath_splash | -10 | Khách bước vào nước |
| sfx_massage_cloth | res://assets/audio/gameplay/sfx_massage_cloth | -11 | Khăn chạm khi massage |
| sfx_hearts_earn | res://assets/audio/gameplay/sfx_hearts_earn | -6 | service_paid_at với tim dương |
