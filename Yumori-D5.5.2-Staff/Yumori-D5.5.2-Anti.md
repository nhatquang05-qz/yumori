# Yumori · D5.5.2 — Sổ tay nghề

Anti, triển khai trên dev tại D:/Project/yumori, Godot 4.4.1, mốc đã review bc2598e. Xem git status, HEAD, AGENTS.md nếu có và docs/PROGRESS.md. Giữ thay đổi chưa commit. Không commit, push, reset, xóa dữ liệu hoặc sửa save thật.

## 1. Nội dung gói

Giải nén ngoài repo. Chép assets/staff_mastery/ vào res://assets/staff_mastery/ và staff_mastery.json vào res://data/staff_mastery.json sau khi kiểm tra trùng tên. Không import preview, prompt, ZIP vào game. Nếu gói đã được giải nén trong project, loại bản sao khỏi export. Kiểm tra data/*.json và đủ 15 PNG khi export. Dùng paths trong JSON và registry preload hoặc cơ chế load hiện có. Có 7 huy hiệu nghề, 6 huy chương bậc, ui_heart cho giá đào tạo và ui_keys cho trạng thái khóa. Đây là artwork hoàn chỉnh. Giữ alpha, tỷ lệ và màu, không cắt hoặc vẽ lại. Không dùng emoji thay ảnh. Giữ icon tim hiện tại ở HUD chung.

Đọc scripts/managers/staff_manager.gd, economy_manager.gd, building_manager.gd, game_manager.gd, save_manager.gd, scripts/systems/ui_integration_api.gd, yumori_ui/hud.gd, data/staff.json và data/buildings.json. Kiểm tra cả script kế thừa HUD A2.

## 2. Luật tay nghề đề xuất để thử nghiệm

Mở riêng cho từng nhân viên unlocked đạt Lv20. Không yêu cầu cả đội max. Trước Lv20 giữ nguyên nút nâng cấp và đường cong chi phí D3. Lv20 chưa đào tạo là bậc 0, thưởng 0%. Mỗi lần xác nhận chỉ tăng một bậc. Không tiêu XP, xu, đá quý, không có quảng cáo hoặc thời gian chờ. Không bắt buộc tay nghề để mở khu, công trình, nhiệm vụ hoặc hoàn thành tutorial.

| Bậc | Tên | Tim trả lần này | Tổng thưởng xu dịch vụ |
|---|---|---:|---:|
| 1 | Mầm non | 500 | +2% |
| 2 | Trúc bạc | 1.500 | +4% |
| 3 | Anh đào | 3.500 | +6% |
| 4 | Sóng ngọc | 7.000 | +8% |
| 5 | Hạc tím | 12.500 | +10% |
| 6 | Thái dương | 20.000 | +12% |

Đọc từ JSON, không chép cứng vào UI. Tổng 45.000 tim/người, 315.000 tim cả đội sau Lv20. Bậc 6 dừng, không có prestige lặp. Huy hiệu nghề hiển thị từ đầu, huy chương bậc chỉ hiện khi đạt. Các tên là danh hiệu tay nghề, không thay tên nhân viên.

## 3. Chuyên môn và công thức

Dùng staff_id thật, không gán theo index. Gấu lễ tân, Mèo trà đạo, Shiba bếp, Thỏ nhà nghỉ, Gấu trúc trị liệu, Tanuki lưu niệm được hưởng thưởng tại các công trình có cùng building.staff_id, kể cả chi nhánh thứ hai khi hoạt động.

Ngoại lệ có chủ ý cho staff_otter_mill. Watermill là scenic có base_revenue và base_income_per_sec bằng 0. Giữ nguyên cối xay. Rái cá phụ trách nguồn nước, thưởng cho dịch vụ trả tiền tại main_onsen, main_onsen_2, private_bath, private_bath_2, private_bath_3 theo danh sách scope khi building.staff_id rỗng. Kiểm tra ID thực và ánh xạ service_id → building_id, không tự phát sinh giao dịch mới. Không cộng cho công trình chưa hoạt động. Mỗi lần thanh toán chỉ nhận tối đa một chuyên môn.

Tích hợp tại EconomyManager.record_service_completed sau guard visit_id, trước khi cộng xu. Dùng BigNumber, tránh ép int ở bước trung gian.
- R = doanh thu dịch vụ trước mastery và buff, đã bao gồm bonus Lv1–20 như hiện tại.
- Xu thực nhận = R × (1 + total_service_bonus_pct / 100) × gold_buff_multiplier.
- Ví dụ R=100, bậc 3 → 106 hoặc 212 khi có buff vàng ×2. Bậc 6 là 112 hoặc 224. Không cộng dồn % của các bậc trước.
- Tính satisfaction_for từ R gốc. Giữ nguyên lượng tim cơ sở gửi service_hearts_earned và tác dụng buff tim. Không tự nhân tim từ mastery.
- Thống kê xu, feedback, quest event và số dư khớp khoản thực trả, không phát service_completed lần hai. Không tăng lượt phục vụ, EXP hoặc tốc độ.
- Không sửa StaffManager.get_revenue_bonus() dùng chung cho idle. Giữ get_speed_bonus() = 0. Không thay đổi xu/s công trình, offline, vé, ads, quà, D5.5.1 hoặc bonus tốc độ. Không hiển thị “+12% toàn resort”.

## 4. Giao dịch và save

Mở rộng StaffManager, không tạo danh sách nhân viên thứ hai. Bổ sung mastery_rank vào state.staff[staff_id], export_save_data, load_from_save, reset_to_defaults và view model. Save cũ mặc định 0, clamp 0..6, min level và unlocked phải hợp lệ khi dùng bonus. Lưu bậc, tính lại thưởng từ config. Config lỗi hoặc thiếu thì khóa đào tạo an toàn, giữ Lv1–20 và quyền đã lưu. Không ghi đè bậc cũ chỉ vì load config lỗi.

Đề xuất get_mastery_quote(staff_id), promote_mastery(staff_id, expected_rank) và signal staff_mastery_changed. Xác nhận lại bậc, đủ điều kiện và số dư tại thời điểm nhấn. Giao dịch có khóa chống re-entry, tx_id theo staff_id và bậc đích, chặn callback cũ, kiểm tra spend_currency_bn("hearts", ...). Không trừ hai lần, không để lộ autosave giữa trừ tim và tăng bậc. Persist đồng nhất, xử lý lỗi lưu, không phát feedback thành công nếu giao dịch thất bại. Giữ EXP, level, buff, vé và save cũ.

## 5. UX trong Đội ngũ

Mở rộng _render_page_2_staff và get_staff_view_model. Giữ chân dung, tên, level và chức năng cũ. Huy hiệu nghề cỡ 48–56 cạnh tên, không đè mặt. Bậc hiện tại 56–68 kèm tên và số La Mã hoặc số thường. Bậc 0 dùng “Chưa đào tạo”. Trước Lv20 chỉ hiện gợi ý “Mở tay nghề ở cấp 20”. Khi đạt Lv20, nút “Tay nghề” mở bảng chi tiết. Không thêm nút cố định ngoài world HUD.

Bảng chi tiết dùng nền giấy kem và viền gỗ A2. Hiện chân dung + nghề, dịch vụ được hưởng, phần trăm hiện tại → tiếp theo, số tim sở hữu và giá bậc kế. Dùng 6 huy chương theo thứ tự, 3×2 trên màn hẹp. Bậc đã đạt đủ màu, bậc kế có viền vàng, các bậc chưa tới giảm sáng. Chạm xem trước được, chỉ mua bậc liền kề. Giá dùng ui_heart + số. Nếu thiếu ghi rõ còn thiếu bao nhiêu, vô hiệu hóa xác nhận. Khi tối đa ghi “Đã đạt Thái dương”, ẩn mua. Cho xem tiến độ bộ sưu tập 0–42 bậc, không thêm thành tích hoặc phần thưởng ngoài scope.

Xác nhận một lần, không hold-to-buy. Sau thành công, huy chương mới hiện nhẹ 0,2–0,35 giây và phát SFX có sẵn theo cài đặt. Back đóng chi tiết trước, giữ tab/scroll và không click xuyên. Chỉ cập nhật khi dữ liệu đổi, tránh rebuild toàn HUD theo từng lượt thanh toán. Không hiện chấm đỏ liên tục khi có tim.

## 6. Nghiệm thu gọn

- Kiểm tra 15 texture load được, 7 staff_id hợp lệ, 6 bậc và 42 tổ hợp hiển thị bằng dữ liệu. Test Lv19, Lv20, locked, thiếu 1 tim, đủ đúng giá, bậc tối đa, stale quote, double tap, giao dịch lỗi, save cũ và restart.
- Test mỗi nghề và ít nhất một chi nhánh thứ hai. Riêng Rái cá test onsen chính, bồn riêng và watermill không sinh xu. Test R=100, BigNumber lớn, buff ×2, trùng visit_id, tim và rate cơ sở không đổi. Không tăng tốc. Kiểm tra guard UI, Android Back, 720×1280 và 720×1600. Nếu có emulator kiểm tra trực tiếp, ghi rõ phần chưa test.
- Dùng simulator D5.5.1, ghi riêng docs/balance/D5.5.2/. So sánh tắt/bật mastery cùng 5 seed ở Casual, Regular Free, Active Ads và Power. Chạy 30 ngày, Casual thêm mốc 45 nếu cần. Mô phỏng tự mua bậc rẻ nhất hợp lệ sau khi ưu tiên nâng cấp Lv1–20, giữ quỹ cho lần nâng cấp thường tiếp theo khi còn nhân viên chưa max. Đó chỉ là chiến lược mô phỏng, không tự chi tim trong game. Nếu simulator cộng dịch vụ theo lô, đưa bonus vào đúng phần xu dịch vụ từng công trình. Không nhân lên toàn bộ thu nhập. Nếu roster mô phỏng bỏ qua Rái cá thì sửa chiến lược test và nêu rõ.
- Báo ngày đầu có nhân viên đạt Lv20 và bậc 1, tim kiếm/chi thường/chi tay nghề/dư, tổng bậc trên 42, số người max, mức chênh vàng và ngày đủ 18 công trình. Nếu lệch nhiều so với D5.5.1 hoặc người miễn phí chưa mua nổi bậc đầu, đề xuất phương án trong báo cáo, không tự sửa D3 hoặc tăng thưởng.
- Cập nhật docs/PROGRESS.md. Báo PASS/FAIL/NOT TESTED, file thay đổi, ghi rõ kết quả mô phỏng khác với chạy thiết bị thật. Không full regression. Dừng ở D5.5.2.

Commit đề xuất

    feat(staff): add six mastery ranks and profession badges for level 20 staff

