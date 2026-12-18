# Yumori D2 • Nguồn âm và phạm vi sử dụng

34 bản âm thanh được tổng hợp riêng cho yêu cầu Yumori bằng mã Python, NumPy và libsndfile trên máy tạo gói. Toàn bộ đầu vào âm học là dao động, nhiễu tạo bằng bộ sinh số giả ngẫu nhiên và dãy nốt viết cho đợt này. Không nhập sample, MIDI, bản thu môi trường, giọng người, thư viện nhạc hay giai điệu tham chiếu từ bên ngoài. Không đóng gói phần mềm hay thư viện thực thi. Tên và mức âm lấy từ data/audio_catalog.json trên dev a17e60e cho 21 ID đầu. 13 ID còn lại là đề xuất.

## Chỉ dẫn sáng tác và cách dựng

- Viết nhạc onsen nhẹ ở Rê trưởng với đường giai điệu có khoảng nghỉ, chia sẻ mô-típ dây gảy. Ngày 24 ô nhịp 4/4 ở 76 BPM, đêm 16 ô ở 60 BPM, menu 8 ô ở 80 BPM. Mô phỏng koto, piano, sáo và hộp nhạc bằng các họa âm tắt dần, lệch cao độ nhỏ, tiếng chạm và hơi thổi. Trộn đuôi nốt qua đầu vòng và tạo phản xạ stereo.
- Gợi tiếng suối, hơi nước, gió, chim và côn trùng bằng các dải nhiễu biến thiên, xung cộng hưởng, âm lướt và chuỗi nhịp ngắt. Tạo ấm trà, nồi nước dùng, guồng gỗ và chuông bằng các lớp riêng. Đây là âm mô phỏng, có thể nghe khác bản thu thực địa.
- Dùng cộng hưởng gỗ, nhiễu ma sát và xung thấp cho nút, giấy, vải, bước chân. Tạo từng biến thể chân riêng rồi cân RMS. Tạo tín hiệu thưởng bằng các cụm nốt khác nhau. Tách tương tác ngắn khỏi nền liên tục.
- Nhạc stereo, nguồn tại chỗ và hiệu ứng mono. Tất cả 32 kHz. Ogg Vorbis cho loop, WAV PCM 16 bit cho one-shot. Cột peak là biên độ mẫu chuẩn hóa, peak_dbfs là dBFS, rms là trung bình bình phương căn trên toàn file, seam_delta là chênh mẫu cuối và đầu lớn nhất giữa các kênh. Mức volume_db áp dụng sau giải mã. Trình nghe nhúng đúng các byte trong ZIP, hỗ trợ mở riêng offline bằng Chrome hoặc Edge.

## Quyền sử dụng và kiểm tra

Gói được tạo cho việc tích hợp vào Yumori, kể cả bản dự kiến kiếm tiền. Trong quy trình này không dùng bản ghi bên thứ ba cần mua quyền hoặc ghi công. Phạm vi xác minh là nguồn đầu vào và phương pháp tạo. Không có kiểm định độc lập về độ tương đồng giai điệu, bảo hộ bản quyền, tính độc quyền hay cam kết miễn khiếu nại. Giữ tài liệu và hash để đối chiếu trước phát hành.

Kiểm tra ở cấp tệp gồm giải mã, thời lượng, kênh, peak, RMS, khoảng lặng dài ngoài ý muốn ở loop, biên vòng so với phân vị 99,9% biến thiên giữa các mẫu, CRC ZIP và SHA-256. Có nghe trích đoạn đại diện trong quá trình dựng. Chưa thử trong Godot hoặc trên thiết bị Android. Cần kiểm tra loop sau import, tương quan âm lượng khi phát đồng thời và mức nghe trên loa điện thoại.
