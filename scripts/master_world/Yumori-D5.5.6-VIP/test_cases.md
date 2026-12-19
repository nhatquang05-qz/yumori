# Ca kiểm tra D5.5.6

1. Save cũ đủ 20 loài → vẫn 20/20, VIP 0/6. Kiểm tra cả 12 texture.
2. Cấp 2, tutorial, guest demo, loài khóa, công trình chưa xây hoặc tuyến không có đích → không roll và không tăng pity.
3. RNG ép trượt 14 lần hợp lệ, xen khách không hợp lệ → lần hợp lệ 15 có VIP. Giữ nguyên RNG D1.
4. Hai khách cùng loài. Khách thường trả tiền trước hoặc VIP hoàn tất dịch vụ khác → chưa nhận quà. Đúng chặng VIP mới mở quà. Callback trùng và các chặng sau không cộng lại.
5. Kiểm tra từng cặp trong JSON, gồm chi nhánh thứ hai, đổi tuyến, rời world giữa chừng, chờ cầu và chưa có ghế. So sánh giới hạn khách, phân luồng và tốc độ với bản không bật VIP.
6. Hana có thu nhập nền 8 xu/s → quà lần đầu 960 xu + 2 đá, lần sau 960 xu. Tăng level trước khi nhận không đổi số. Mugi lần đầu 1 vé tim 15 phút + 2 đá. Hai lần thành công trước khi claim chỉ một gói có thưởng đầu.
7. Ép lỗi lưu khi tạo quà, lỗi lưu lúc nhận, kho vé đầy, tap đôi, reload. Thử lại đúng một lần, không xóa pending khi lỗi, tiền dịch vụ không bị trùng.
8. Sau lần thứ hai thành công, hết cooldown vẫn bị giới hạn tới ngày UTC tiếp theo. Đổi ngày, chỉnh giờ ngược, nền/resume, reload không tái nhận hoặc bỏ qua cooldown. Quà tồn vẫn nhận được.
9. Kiểm tra tab VIP, Back, marker ở cầu và lúc tắm, pan/zoom, hiển thị tiếng Việt, chấm báo và vị trí cuộn. Không che nút hệ thống.
10. So sánh simulator và mẫu tự nhiên riêng. Báo từng loài không có ứng viên thay vì kết luận đã cân bằng.