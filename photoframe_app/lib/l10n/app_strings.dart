class AppStrings {
  final String code;
  const AppStrings(this.code);

  bool get isVi => code != 'en';

  static const vi = AppStrings('vi');
  static const en = AppStrings('en');

  // Tabs
  String get tabStudio => isVi ? 'Biên tập' : 'Studio';
  String get tabGallery => isVi ? 'Bộ sưu tập' : 'Gallery';
  String get tabDevice => isVi ? 'Thiết bị' : 'Device';

  // Connection banner
  String get checkingConn =>
      isVi ? 'Đang kiểm tra kết nối...' : 'Checking connection...';
  String onlineStatus(String ssid, String ip) => 'Online: $ssid ($ip)';
  String apStatus(String ssid) =>
      isVi ? 'AP trực tiếp: $ssid' : 'Direct AP: $ssid';
  String disconnectedFrom(String host) =>
      isVi ? 'Chưa kết nối tới $host' : 'Disconnected from $host';
  String get lockedMsg => isVi
      ? 'Khung đang khóa bảo mật — Quét QR hoặc nhập PIN 6 số'
      : 'Frame is locked — Scan QR or enter 6-digit PIN';
  String get scanQrBtn => isVi ? 'Quét QR' : 'Scan QR';
  String get retryBtn => isVi ? 'Thử lại' : 'Retry';

  // Editor modes
  String get modePhotoStudio => isVi ? '📸 Ảnh & Polaroid' : '📸 Photo & Polaroid';
  String get modeMiniGif => isVi ? '🎞️ Ảnh động (GIF)' : '🎞️ Mini GIF';

  // Editor
  String get pickGallery => isVi ? 'Thư viện' : 'Photos';
  String get pickCamera => isVi ? 'Chụp ảnh' : 'Camera';
  String get canvasEmptyHint => isVi
      ? 'Chọn ảnh từ Thư viện hoặc Chụp ảnh\nđể cắt vuông 240×240, bọc Polaroid & ký tên'
      : 'Pick from Photos or Camera\nto crop 240×240, add Polaroid & sign';
  String get toolCrop => isVi ? 'Cắt & Khung' : 'Crop & Frame';
  String get toolText => isVi ? 'Chữ kỷ niệm' : 'Story Note';
  String get toolPolaroidText => isVi ? 'Chữ Polaroid' : 'Polaroid Note';
  String get toolExport => isVi ? 'Màu & Xuất' : 'Filter & HQ';
  String get rotate90 => isVi ? 'Xoay 90°' : 'Rotate 90°';
  String get panPhoto => isVi ? 'Kéo ảnh' : 'Pan photo';
  String get fitCanvas => isVi ? 'Fit khung' : 'Fit frame';
  String get resetZoom => isVi ? 'Reset zoom' : 'Reset zoom';
  String get zoomLabel => isVi ? 'Phóng to' : 'Zoom';
  String get polaroidChip => isVi ? '🖼️ Viền Polaroid' : '🖼️ Polaroid Frame';
  String get polaroidWriteShortcut =>
      isVi ? '✍️ Ghi chữ Polaroid' : '✍️ Write on Polaroid';
  String get polaroidSeparateBadge => isVi
      ? '🖼️ Đang chỉnh chữ riêng của khung Polaroid — kéo tự do mọi vị trí trong khung'
      : '🖼️ Editing separate Polaroid text — drag freely anywhere inside frame';
  String get freeNoteSeparateBadge => isVi
      ? '📸 Đang chỉnh chữ ảnh không khung (lưu độc lập với khung Polaroid)'
      : '📸 Editing frameless photo note (saved separately from Polaroid)';
  String get filterSectionLabel => isVi ? 'Bộ lọc màu nhanh' : 'Quick Color Filters';
  String get filterNone => isVi ? 'Gốc' : 'Original';
  String get filterVivid => isVi ? 'Rực rỡ' : 'Vivid';
  String get filterWarm => isVi ? 'Ấm áp' : 'Warm';
  String get filterVintage => isVi ? 'Vintage' : 'Vintage';
  String get filterBw => isVi ? 'Đen trắng' : 'B&W';
  String get editorGestureTip => isVi
      ? 'Kéo 4 góc chữ L xanh để chỉnh khung • Chạm đúp hoặc dùng 2 ngón tay để zoom • Kéo chữ tự do.'
      : 'Drag 4 cyan L-corners to resize • Double-tap or pinch with 2 fingers to zoom • Drag text freely.';

  // Text & Handwriting overlay
  String get storyTextPh =>
      isVi ? 'Nhập chữ kỷ niệm...' : 'Enter story text...';
  String get fontLabel => isVi ? 'Kiểu chữ' : 'Mode / Font';
  String get fontSans => isVi ? 'Hiện đại' : 'Sans';
  String get fontSerif => isVi ? 'Cổ điển' : 'Serif';
  String get fontMono => isVi ? 'Kỹ thuật' : 'Mono';
  String get fontScript => isVi ? '✍️ Viết tay' : '✍️ Handwrite';
  String get fontSizeLabel => isVi ? 'Cỡ chữ' : 'Size';
  String get handPadHint => isVi
      ? 'Dùng ngón tay viết chữ hoặc ký tên trực tiếp vào đây...'
      : 'Write or draw your signature here with your finger...';
  String get penWidthLabel => isVi ? 'Nét bút' : 'Pen width';
  String get handScaleLabel => isVi ? 'Cỡ trên ảnh' : 'Sticker scale';
  String get undoStrokeTip => isVi ? 'Xóa nét vừa viết' : 'Undo stroke';
  String get clearPadBtn => isVi ? 'Xóa trắng' : 'Clear pad';
  String get textColorLabel =>
      isVi ? 'Màu chữ / Màu mực' : 'Text / Ink color';
  String get customColorTitle =>
      isVi ? 'Pha màu tùy chọn' : 'Custom Color Picker';
  String get hexLabel => isVi ? 'Mã màu Hex' : 'Hex code';
  String get applyColorBtn => isVi ? 'Chọn màu' : 'Apply';
  String get textBgToggle => isVi ? 'Hộp nền chữ' : 'Background box';
  String get textBgColorLabel => isVi ? 'Màu nền hộp' : 'Box color';
  String get textBgRadiusLabel => isVi ? 'Bo góc' : 'Corner radius';

  // Mini GIF / Animation
  String get pickGifBtn => isVi ? 'Chọn ảnh GIF / WebP' : 'Pick GIF / WebP';
  String get pickMultiPhotosBtn =>
      isVi ? 'Ghép nhiều ảnh (2–12)' : 'Multi-Photo (2–12)';
  String get gifEmptyHint => isVi
      ? 'Chọn 1 file GIF/WebP động hoặc chọn 2–12 tấm ảnh\nđể tạo hoạt ảnh phát lặp mượt trên khung 240×240'
      : 'Pick an animated GIF/WebP or 2–12 photos\nto create a looping 240×240 animation';
  String get gifSpeedLabel => isVi ? 'Tốc độ chuyển frame' : 'Frame delay';
  String get gifMaxFramesLabel => isVi ? 'Số frame tối đa' : 'Max frames';
  String get gifPolaroidNoteTitle => isVi
      ? '✍️ Chữ & Ký tên trên khung Polaroid'
      : '✍️ Polaroid Caption & Signature';
  String get gifPolaroidDragHint => isVi
      ? 'Chạm & kéo chữ trực tiếp trên ô GIF để đặt vị trí bất kỳ trong khung Polaroid'
      : 'Touch & drag text directly on the GIF box to move anywhere inside Polaroid';
  String get sendGifToFrame =>
      isVi ? 'Gửi ảnh động vào Khung' : 'Send Animation to Frame';

  // Filter & Export
  String get deepBlackTitle => isVi
      ? '✨ Tăng độ sâu màu đen (IPS Deep Black)'
      : '✨ IPS Deep Black & Rich Contrast';
  String get deepBlackSub => isVi
      ? 'Hạ nền tối + tăng 8% độ tươi màu cho tấm nền IPS ST7789'
      : 'Crushes murky blacks + 8% saturation boost for ST7789 IPS';
  String get hqSubsamplingTitle => isVi
      ? '💎 Nén JPEG 4:4:4 sắc nét cao (Chống nhòe màu)'
      : '💎 Ultra-Crisp JPEG 4:4:4 (No color blur)';
  String get hqSubsamplingSub => isVi
      ? 'Giảm kích thước đa bước khử răng cưa, giữ nguyên chi tiết viền mảnh'
      : 'Multi-step anti-aliased downscaling with full 4:4:4 chroma';
  String get preview240Btn =>
      isVi ? 'Xem ảnh 240×240 thật' : 'Actual 240×240 Preview';
  String get sendToFrame => isVi ? 'Gửi vào Khung' : 'Send to Frame';
  String get sendRemoteBtn => isVi ? '☁️ Gửi từ xa' : '☁️ Send Remote';
  String get sendingRemote => isVi ? 'Đang gửi qua mạng...' : 'Sending remotely...';
  String get uploading =>
      isVi ? 'Đang gửi vào khung...' : 'Uploading to Frame...';
  String uploadingPct(int pct) => isVi
      ? 'Đang gửi vào khung: $pct%'
      : 'Uploading to Frame: $pct%';
  String get connectToUpload =>
      isVi ? 'Kết nối khung để gửi LAN' : 'Connect Frame for LAN';
  String get choosePhotoFirst =>
      isVi ? 'Hãy chọn một bức ảnh trước!' : 'Please pick a photo first!';

  // Gallery & Playback
  String get brightnessLabel => isVi ? 'Độ sáng' : 'Brightness';
  String get slideshowStart => isVi ? 'Trình chiếu' : 'Slideshow';
  String get slideshowStop => isVi ? 'Dừng chiếu' : 'Stop show';
  String get shuffleTip => isVi ? 'Phát ngẫu nhiên' : 'Shuffle';
  String get needTwoPhotos => isVi
      ? 'Cần ít nhất 2 ảnh trên khung để bật trình chiếu.'
      : 'At least 2 photos on Frame are required for slideshow.';
  String galleryHeader(int count) =>
      isVi ? 'BỘ SƯU TẬP TRÊN KHUNG ($count)' : 'PHOTOS ON FRAME ($count)';
  String get emptyGalleryTitle =>
      isVi ? 'Khung ảnh chưa có ảnh nào' : 'No photos on Frame yet';
  String get emptyGallerySub => isVi
      ? 'Qua tab Biên tập để cắt ảnh, thêm chữ kỷ niệm và gửi bức ảnh đầu tiên lên khung!'
      : 'Open the Studio tab to crop a photo, add story notes, and upload your first memory!';
  String deleteConfirmTitle(String name) =>
      isVi ? 'Xóa khỏi khung ảnh?' : 'Delete from Frame?';
  String deleteConfirmBody(String name) => isVi
      ? 'Bạn có chắc muốn xóa $name khỏi bộ nhớ khung ảnh?'
      : 'Remove $name from the Frame storage?';
  String get cancel => isVi ? 'Hủy' : 'Cancel';
  String get delete => isVi ? 'Xóa' : 'Delete';
  String get close => isVi ? 'Đóng' : 'Close';

  // Device, Wi-Fi & Remote Cloud Tab
  String get connSectionTitle =>
      isVi ? 'KẾT NỐI & ĐỊA CHỈ KHUNG ẢNH' : 'CONNECTION & FRAME ADDRESS';
  String get changeHostBtn => isVi ? 'Đổi IP / Host' : 'Edit IP / Host';
  String get pairSectionTitle =>
      isVi ? 'GHÉP ĐÔI BẢO MẬT (QR HOẶC MÃ PIN)' : 'SECURITY PAIRING (QR OR PIN)';
  String get pairHint => isVi
      ? 'Trên khung ảnh: nhấn đúp (2 lần) nút BOOT để vào Menu -> giữ 3s mở mã QR & PIN 6 số (nếu khung chưa có Wi-Fi, quét mã sẽ tự nối cả Wi-Fi lẫn App).'
      : 'On Frame: double-click BOOT for Menu -> hold 3s to show QR & 6-digit PIN (auto-connects both Wi-Fi & App if Frame is offline).';
  String get pinInputHint => isVi ? 'Mã PIN 6 số' : '6-digit PIN';
  String get verifyPinBtn => isVi ? 'Ghép đôi PIN' : 'Verify PIN';
  String get remoteQrTitle =>
      isVi ? 'HIỂN THỊ MÃ QR LÊN MÀN HÌNH KHUNG' : 'SHOW QR ON FRAME SCREEN';
  String get showAppQr => isVi ? 'Hiện QR Kết nối' : 'Show Connect QR';
  String get showWifiQr => isVi ? 'Hiện QR Wi-Fi' : 'Show Wi-Fi QR';
  String get hideQr => isVi ? 'Tắt QR' : 'Close QR';
  String get homeWifiTitle => isVi
      ? 'WI-FI & MDNS (http://photoframe.local)'
      : 'WI-FI & MDNS (http://photoframe.local)';
  String get scanWifiBtn => isVi ? 'Quét mạng Wi-Fi' : 'Scan Wi-Fi';
  String get selectScannedWifi =>
      isVi ? 'Chọn mạng Wi-Fi tìm thấy' : 'Select scanned network';
  String get ssidLabel => isVi ? 'Tên Wi-Fi (SSID)' : 'Wi-Fi Name (SSID)';
  String get passLabel => isVi ? 'Mật khẩu Wi-Fi' : 'Wi-Fi Password';
  String get saveConnectBtn => isVi ? 'Lưu & Kết nối' : 'Save & Connect';
  String get forgetWifiBtn => isVi ? 'Quên Wi-Fi' : 'Forget Wi-Fi';

  // Remote Cloud Relay (Telegram Bot)
  String get remoteCloudTitle => isVi
      ? '☁️ GỬI ẢNH & LỜI NHẮN TỪ XA QUA INTERNET (TELEGRAM BOT)'
      : '☁️ REMOTE PHOTO & MESSAGE RELAY (TELEGRAM BOT)';
  String get remoteCloudGuide => isVi
      ? 'Tạo bot miễn phí tại @BotFather lấy Bot Token, nhắn 1 tin bất kỳ vào bot rồi bấm "Tự lấy Chat ID". Lưu lên khung 1 lần là đi xa vẫn gửi được ảnh, Polaroid viết tay & ảnh động GIF về nhà!'
      : 'Create a free bot via @BotFather, send any message to it, and tap "Auto-detect Chat ID". Sync once to Frame to send photos, Polaroids & GIFs from anywhere!';
  String get remoteEnableToggle =>
      isVi ? 'Tự động nhận ảnh từ xa trên Khung' : 'Auto-receive remote photos on Frame';
  String get botTokenLabel => isVi ? 'Telegram Bot Token' : 'Telegram Bot Token';
  String get chatIdLabel => isVi ? 'Chat ID được phép gửi' : 'Authorized Chat ID';
  String get detectChatIdBtn => isVi ? '🔍 Tự lấy Chat ID' : '🔍 Auto-detect Chat ID';
  String get syncRemoteToFrameBtn =>
      isVi ? 'Đồng bộ lên Khung' : 'Sync to Frame';
  String get checkRemoteNowBtn =>
      isVi ? 'Kiểm tra tin mới ngay' : 'Check Now';
  String get quickNoteHint =>
      isVi ? 'Gửi nhanh lời nhắn chữ lên màn hình khung...' : 'Send a quick text note to Frame screen...';
  String get sendNoteBtn => isVi ? 'Gửi lời nhắn' : 'Send Note';
  String get chatIdHint => isVi
      ? 'VD: 123456789 (nhiều ID cách dấu phẩy)'
      : 'e.g. 123456789 (comma-separated for family)';

  // QR Scanner Screen
  String get qrScannerTitle =>
      isVi ? 'Quét mã QR trên Khung ảnh' : 'Scan QR on PhotoFrame';
  String get qrScannerHint => isVi
      ? 'Nhấn đúp (2 lần) nút BOOT trên khung để vào Menu -> giữ 3s mở QR, rồi đưa camera vào quét'
      : 'Double-click BOOT on Frame for Menu -> hold 3s to show QR, then scan to pair';

  // Host Dialog
  String get hostDialogTitle =>
      isVi ? 'Địa chỉ IP / mDNS Khung ảnh' : 'Frame IP / mDNS Address';
  String get hostDialogHint =>
      isVi ? '192.168.4.1 hoặc photoframe.local' : '192.168.4.1 or photoframe.local';
  String get connectBtn => isVi ? 'Kết nối' : 'Connect';

  // Common Errors & Network Messages
  String get unauthorizedDefaultMsg => isVi
      ? 'Khung ảnh đã khóa bảo mật. Hãy nhấn đúp nút BOOT trên khung để vào Menu -> mở QR rồi quét kết nối!'
      : 'Frame is security-locked. Double-click BOOT on Frame for Menu -> open QR and scan to pair!';
  String frameTimeout(String host) => isVi
      ? 'Quá thời gian phản hồi từ khung ảnh ($host). Kiểm tra nguồn điện hoặc Wi-Fi.'
      : 'Timed out waiting for Frame ($host). Please check power or Wi-Fi.';
  String frameDisconnectedDetail(String host) => isVi
      ? 'Mất kết nối tới khung ảnh ($host). Vui lòng kiểm tra nguồn điện hoặc mạng Wi-Fi.'
      : 'Lost connection to Frame ($host). Please check power or Wi-Fi network.';
  String get invalidResponseFormat => isVi
      ? 'Dữ liệu phản hồi từ khung ảnh không hợp lệ.'
      : 'Invalid response data from Frame.';
  String genericError(Object e) => isVi ? 'Lỗi: $e' : 'Error: $e';
  String cannotConnectFrame(Object e) => isVi
      ? 'Không thể kết nối khung ảnh: $e'
      : 'Cannot connect to Frame: $e';
  String httpError(int code) => isVi ? 'Lỗi HTTP $code' : 'HTTP error $code';
  String thumbLoadError(int code) => isVi
      ? 'Lỗi tải ảnh thu nhỏ (HTTP $code)'
      : 'Thumbnail load failed (HTTP $code)';

  // Pairing & Wi-Fi Flows
  String connectingPhoneWifi(String ssid) => isVi
      ? 'Đang kết nối điện thoại vào Wi-Fi $ssid...'
      : 'Connecting phone to Wi-Fi $ssid...';
  String get pairErrorPrefix => isVi ? 'Lỗi ghép đôi' : 'Pairing error';
  String get pairFailedPrefix => isVi ? 'Ghép đôi thất bại' : 'Pairing failed';
  String get pairFailedGeneric => isVi
      ? 'Không thể ghép đôi với khung ảnh'
      : 'Could not pair with Frame';
  String pairFailedHttp(int code) => isVi
      ? 'Ghép đôi thất bại (HTTP $code)'
      : 'Pairing failed (HTTP $code)';
  String get apPairDialogTitle => isVi
      ? 'Kết nối Wi-Fi & Ghép đôi Khung'
      : 'Join Wi-Fi & Pair Frame';
  String apPairDialogBody(String reason, String ap, String pw) => isVi
      ? '$reason\n\nHãy kiểm tra kết nối Wi-Fi trên điện thoại tới:\nSSID: $ap\nMật khẩu: $pw\n\nSau khi đã nối Wi-Fi, bấm nút bên dưới để hoàn tất ghép đôi ngay (không cần quét lại):'
      : '$reason\n\nPlease connect your phone Wi-Fi to:\nSSID: $ap\nPassword: $pw\n\nOnce connected, tap below to complete pairing immediately (no rescan needed):';
  String get autoReconnectBtn => isVi ? 'Tự nối lại' : 'Auto-join';
  String get pairNowBtn => isVi ? 'Ghép đôi ngay' : 'Pair now';
  String pairedWifiSuccess(String ap) => isVi
      ? 'Đã nối Wi-Fi $ap & ghép đôi khung ảnh thành công!'
      : 'Joined $ap & paired with Frame!';
  String get pairSuccessToast => isVi
      ? 'Ghép đôi khung ảnh thành công!'
      : 'Paired with Frame successfully!';
  String connectingFrameIp(String ip) => isVi
      ? 'Đang kết nối tới khung ảnh ($ip)...'
      : 'Connecting to Frame ($ip)...';
  String get pairedLanSuccess => isVi
      ? 'Kết nối & ghép đôi khung ảnh thành công!'
      : 'Connected & paired with Frame!';
  String get unreachableFrameTitle => isVi
      ? 'Không gọi được tới Khung ảnh'
      : 'Cannot Reach PhotoFrame';
  String unreachableFrameBody(Object err, String ip) => isVi
      ? '$err\n\nKhung ảnh đang ở mạng Wi-Fi LAN ($ip). Hãy đảm bảo điện thoại đang nối cùng mạng Wi-Fi với khung ảnh rồi quét lại.'
      : '$err\n\nFrame is on LAN Wi-Fi ($ip). Make sure your phone is connected to the same Wi-Fi network, then scan again.';
  String frameInApModeReason(String ap) => isVi
      ? 'Khung ảnh đang phát Wi-Fi trực tiếp ($ap).'
      : 'Frame is broadcasting direct Wi-Fi AP ($ap).';
  String joinedWifiToast(String ssid) =>
      isVi ? 'Đã nối vào $ssid!' : 'Connected to $ssid!';
  String joinWifiManualHint(String ssid, String pw) => isVi
      ? 'Hãy nối Wi-Fi $ssid (MK: $pw)'
      : 'Please join Wi-Fi $ssid (Pass: $pw)';
  String hostChangedTo(String host) => isVi
      ? 'Đã đổi địa chỉ khung → $host'
      : 'Frame address changed → $host';
  String invalidQrPayload(String raw) =>
      isVi ? 'Mã QR không hợp lệ: $raw' : 'Invalid QR code: $raw';
  String get enterSixDigitPin => isVi
      ? 'Vui lòng nhập đủ mã PIN 6 chữ số!'
      : 'Please enter all 6 PIN digits!';
  String get pinPairSuccess => isVi
      ? 'Ghép đôi PIN thành công! Đã mở khóa.'
      : 'PIN paired successfully! Unlocked.';
  String get uploadFailedPrefix => isVi ? 'Gửi thất bại' : 'Upload failed';

  // Telegram Remote Flow
  String get configureTelegramFirst => isVi
      ? 'Hãy cài đặt Telegram Bot Token & Chat ID trong tab Thiết bị trước!'
      : 'Please configure Telegram Bot Token & Chat ID in the Device tab first!';
  String get enterChatIdRequired => isVi
      ? 'Bắt buộc nhập ít nhất 1 Chat ID được phép gửi để bật tự động nhận!'
      : 'At least 1 authorized Chat ID is required to enable auto-receive!';
  String chatIdFoundToast(String id, String title) => isVi
      ? 'Đã tìm thấy Chat ID: $id ($title)'
      : 'Found Chat ID: $id ($title)';
  String get detectingChatWaitToast => isVi
      ? '⏳ Đang chờ tin nhắn mới... Hãy mở Telegram nhắn "hi" vào Bot ngay!'
      : '⏳ Waiting for new message... Open Telegram and send "hi" to your Bot now!';
  String get savedRemoteLocalOnly => isVi
      ? 'Đã lưu cấu hình gửi từ xa trên điện thoại! (Nối chung mạng với Khung 1 lần để đồng bộ sang mạch)'
      : 'Saved remote config on phone! (Connect to Frame LAN once to sync to hardware)';
  String get syncRemoteErrorPrefix =>
      isVi ? 'Lỗi đồng bộ lên Khung' : 'Sync to Frame failed';
  String get syncedRemoteToFrameToast => isVi
      ? 'Đã đồng bộ cấu hình nhận từ xa lên Khung ảnh!'
      : 'Synced remote relay settings to Frame!';
  String get sentQuickNoteToast => isVi
      ? '☁️ Đã gửi lời nhắn từ xa tới Khung ảnh!'
      : '☁️ Sent remote note to PhotoFrame!';
  String get invalidBotTokenMsg => isVi
      ? 'Vui lòng nhập Bot Token hợp lệ từ @BotFather!'
      : 'Please enter a valid Bot Token from @BotFather!';
  String telegramRejectedToken(int code) => isVi
      ? 'Telegram từ chối Token (HTTP $code). Kiểm tra lại Bot Token!'
      : 'Telegram rejected Token (HTTP $code). Please check your Bot Token!';
  String get noTelegramMsgConflictHint => isVi
      ? 'Chưa thấy tin nhắn mới (hoặc Khung ảnh đang bật tự nhận đã đọc tin cũ). Hãy mở Telegram nhắn "hi" vào Bot rồi bấm lại ngay!'
      : 'No recent message found (Frame auto-sync may have already consumed old messages). Send "hi" to your Bot in Telegram and tap again right away!';
  String telegramConnError(Object e) => isVi
      ? 'Lỗi kết nối tới Telegram: $e'
      : 'Telegram connection error: $e';
  String get telegramNotConfiguredMsg => isVi
      ? 'Chưa cấu hình Telegram Bot Token & Chat ID trong tab Thiết bị!'
      : 'Telegram Bot Token & Chat ID not configured in Device tab!';
  String remoteSendFailedHttp(int code, String body) => isVi
      ? 'Gửi từ xa thất bại (HTTP $code): $body'
      : 'Remote send failed (HTTP $code): $body';
  String remoteSendNetworkError(Object e) => isVi
      ? 'Lỗi mạng khi gửi từ xa: $e'
      : 'Network error while sending remotely: $e';
  String noteSendFailedHttp(int code) => isVi
      ? 'Gửi lời nhắn thất bại (HTTP $code)'
      : 'Failed to send note (HTTP $code)';
  String noteSendNetworkError(Object e) => isVi
      ? 'Lỗi mạng khi gửi lời nhắn: $e'
      : 'Network error while sending note: $e';

  // Gallery, Brightness, Slideshow & Device Controls
  String get deletePhotoErrorPrefix =>
      isVi ? 'Lỗi xóa ảnh' : 'Delete photo failed';
  String get selectPhotoErrorPrefix =>
      isVi ? 'Lỗi chọn ảnh' : 'Select photo failed';
  String get showOnFrameBtn =>
      isVi ? 'Hiển thị lên khung' : 'Show on Frame';
  String get saveBrightnessErrorPrefix =>
      isVi ? 'Lỗi lưu độ sáng' : 'Save brightness failed';
  String get slideshowErrorPrefix =>
      isVi ? 'Lỗi trình chiếu' : 'Slideshow error';
  String get slideIntervalErrorPrefix =>
      isVi ? 'Lỗi đổi chu kỳ chiếu' : 'Change interval failed';
  String get shuffleErrorPrefix =>
      isVi ? 'Lỗi đổi phát ngẫu nhiên' : 'Toggle shuffle failed';
  String get remoteCheckErrorPrefix =>
      isVi ? 'Lỗi kiểm tra từ xa' : 'Remote check failed';
  String get openQrErrorPrefix => isVi ? 'Lỗi mở QR' : 'Open QR failed';
  String get closeQrErrorPrefix => isVi ? 'Lỗi tắt QR' : 'Close QR failed';
  String get scanWifiErrorPrefix =>
      isVi ? 'Lỗi quét Wi-Fi' : 'Wi-Fi scan failed';
  String get enterWifiSsidToast => isVi
      ? 'Vui lòng nhập tên Wi-Fi (SSID)!'
      : 'Please enter Wi-Fi SSID!';
  String get saveWifiErrorPrefix =>
      isVi ? 'Lỗi lưu Wi-Fi' : 'Save Wi-Fi failed';
  String get connectingHomeWifiToast => isVi
      ? 'Đang nối Wi-Fi... Chờ ~9 giây'
      : 'Connecting to Wi-Fi... Wait ~9s';
  String get clearWifiErrorPrefix =>
      isVi ? 'Lỗi xóa Wi-Fi' : 'Clear Wi-Fi failed';
  String get clearedHomeWifiToast => isVi
      ? 'Đã xóa Wi-Fi. Khung chuyển sang chế độ AP.'
      : 'Cleared Wi-Fi. Frame switched to AP mode.';

  String frameRemoteStatusLine(String raw) {
    if (isVi) return 'Trạng thái Khung: $raw';
    String mapped = raw;
    if (raw == 'Chua kiem tra') {
      mapped = 'Not checked yet';
    } else if (raw.startsWith('Da dong bo')) {
      mapped = 'Synced (No new messages)';
    } else if (raw.startsWith('Loi ket noi Telegram')) {
      mapped = 'Telegram connection error';
    } else if (raw.startsWith('Chan tin tu Chat ID la') ||
        raw.startsWith('Bo qua tin tu Chat ID la')) {
      mapped = 'Blocked message from unknown Chat ID';
    } else if (raw.startsWith('Chua nhap Chat ID')) {
      mapped = 'Authorized Chat ID required!';
    } else if (raw.startsWith('Da nhan anh dong: ')) {
      mapped = 'Received GIF: ${raw.substring(18)}';
    } else if (raw.startsWith('Da nhan anh moi: ')) {
      mapped = 'Received photo: ${raw.substring(17)}';
    } else if (raw.startsWith('Da nhan loi nhan: ')) {
      mapped = 'Received note: ${raw.substring(18)}';
    } else if (raw.startsWith('Da xoa cau hinh')) {
      mapped = 'Cleared remote config';
    } else if (raw.startsWith('Bo nho Flash')) {
      mapped = 'Flash storage full';
    }
    return 'Frame Status: $mapped';
  }

  // Editor Toasts
  String readPhotoError(Object e) =>
      isVi ? 'Lỗi đọc ảnh: $e' : 'Failed to read photo: $e';
  String pickAnimError(Object e) =>
      isVi ? 'Lỗi chọn ảnh động: $e' : 'Failed to pick animation: $e';
  String get pickAtLeastTwoPhotos => isVi
      ? 'Hãy chọn ít nhất 2 bức ảnh để tạo ảnh động!'
      : 'Please select at least 2 photos to create an animation!';
  String pickMultiPhotoError(Object e) =>
      isVi ? 'Lỗi chọn nhiều ảnh: $e' : 'Failed to pick photos: $e';
  String exportPhotoError(Object e) =>
      isVi ? 'Lỗi xuất ảnh: $e' : 'Failed to export image: $e';
  String renderGifNoteError(Object e) =>
      isVi ? 'Lỗi ghép chữ lên GIF: $e' : 'Failed to render caption on GIF: $e';

  // Phase 2: Display Rotation, NTP Night Mode & Corner Clock
  String get displayAndNightTitle => isVi
      ? '🖥️ MÀN HÌNH, NGỦ ĐÊM NTP & ĐỒNG HỒ'
      : '🖥️ DISPLAY, NTP NIGHT MODE & CLOCK';
  String get rotationLabel =>
      isVi ? 'Xoay chiều hiển thị (vỏ khung)' : 'Screen orientation';
  String get cornerClockToggle =>
      isVi ? 'Hiện đồng hồ nhỏ (HH:MM) góc phải' : 'Show corner clock (HH:MM)';
  String get nightModeToggle => isVi
      ? '🌙 Tự hạ sáng ban đêm (Night Mode)'
      : '🌙 Auto dim at night (Night Mode)';
  String get nightStartLabel => isVi ? 'Bắt đầu' : 'Start';
  String get nightEndLabel => isVi ? 'Kết thúc' : 'End';
  String get nightBrightLabel => isVi ? 'Độ sáng ban đêm' : 'Night brightness';
  String get saveDisplaySettingsBtn =>
      isVi ? 'Lưu cài đặt màn hình & Ngủ đêm' : 'Save Display & Night Settings';
  String get savedDisplaySettingsToast => isVi
      ? '✅ Đã cập nhật màn hình & chế độ ngủ đêm!'
      : '✅ Updated display & night mode settings!';
  String get saveDisplaySettingsErrorPrefix =>
      isVi ? 'Lỗi lưu cài đặt khung' : 'Save settings failed';
  String ntpStatusText(bool synced, String timeStr, bool nightActive) {
    if (!synced) {
      return isVi
          ? 'NTP: Chưa đồng bộ giờ (cần Wi-Fi Internet)'
          : 'NTP: Waiting for Wi-Fi time sync';
    }
    final activeTag = nightActive ? (isVi ? ' • Đang ngủ đêm' : ' • Night active') : '';
    return isVi
        ? 'Giờ trên khung: $timeStr$activeTag'
        : 'Frame time: $timeStr$activeTag';
  }

  // Phase 2: Wi-Fi OTA Firmware Update
  String get otaSectionTitle => isVi
      ? '🚀 CẬP NHẬT FIRMWARE QUA WI-FI (OTA)'
      : '🚀 WI-FI OTA FIRMWARE UPDATE';
  String otaVersionText(String ver) =>
      isVi ? 'Phiên bản hiện tại: v$ver' : 'Current version: v$ver';
  String get otaHint => isVi
      ? 'Chọn file firmware.bin đã build từ máy để nạp thẳng qua Wi-Fi (không cần tháo khung cắm USB).'
      : 'Pick a compiled firmware.bin to flash over Wi-Fi without plugging in USB.';
  String get pickOtaBtn =>
      isVi ? 'Chọn file .bin & Nạp OTA' : 'Pick .bin & Flash OTA';
  String get otaAndroidOnlyMsg => isVi
      ? 'Chọn file .bin trực tiếp hiện hỗ trợ trên Android (hoặc dùng Web Studio trên PC).'
      : 'Direct .bin picker is available on Android (or use Web Studio on PC).';
  String get invalidOtaBinMsg => isVi
      ? 'File .bin không phải firmware ESP32-S2 hợp lệ (thiếu header 0xE9)!'
      : 'Invalid ESP32-S2 firmware .bin file (missing 0xE9 header)!';
  String get otaConfirmTitle =>
      isVi ? 'Xác nhận nạp Firmware OTA?' : 'Flash OTA Firmware?';
  String otaConfirmBody(String fileName, String kb) => isVi
      ? 'Sắp nạp "$fileName" ($kb KB) vào khung ảnh qua Wi-Fi.\nĐừng tắt nguồn khung trong lúc nạp (~15 giây).'
      : 'Flash "$fileName" ($kb KB) to the Frame over Wi-Fi.\nDo not power off during flashing (~15s).';
  String get otaStartBtn => isVi ? 'Nạp ngay' : 'Flash Now';
  String otaUploadingPct(int pct) =>
      isVi ? 'Đang truyền & nạp Flash: $pct%' : 'Uploading & flashing: $pct%';
  String get otaSuccessToast => isVi
      ? '🚀 Nạp OTA thành công! Khung đang tự khởi động lại (~8 giây)...'
      : '🚀 OTA flashed! Frame is rebooting (~8s)...';
  String get otaErrorPrefix => isVi ? 'Lỗi nạp OTA' : 'OTA failed';

  // Phase 2: Vietnamese Sticky Note Card
  String get stickyThemeLabel =>
      isVi ? 'Thiệp lời nhắn 240×240 (Đủ dấu TV)' : '240×240 Sticky Note Card';
  String get stickyThemeYellow => isVi ? 'Vàng ấm' : 'Warm';
  String get stickyThemePink => isVi ? 'Hồng' : 'Pink';
  String get stickyThemeBlue => isVi ? 'Xanh' : 'Sky';
  String get stickyThemeDark => isVi ? 'Đêm' : 'Night';
  String get sendNoteLanBtn => isVi ? 'Gửi LAN' : 'Send LAN';
  String get sendNoteCloudBtn => isVi ? 'Gửi từ xa' : 'Send Cloud';
  String get sentStickyLanToast => isVi
      ? '✨ Đã gửi thẻ lời nhắn lên khung ảnh!'
      : '✨ Sent Sticky Note card to Frame!';
  String get stickyPreviewLabel =>
      isVi ? 'Xem trước 240×240' : '240×240 Live Preview';
  String get stickyPreviewPlaceholder =>
      isVi ? 'Nhập lời nhắn để xem trước...' : 'Type a note to preview...';

  // v2.5.0 Collections / Albums (Shared Photo Store)
  String get albumsBoxTitle => isVi ? 'HỘP BỘ SƯU TẬP' : 'COLLECTIONS';
  String get sharedLibraryBadge => isVi
      ? 'Kho ảnh chung • 0 KB nhân bản'
      : 'Shared library • 0 KB duplicated';
  String get sharedLibraryShort => isVi ? '0 KB nhân bản' : '0 KB dup';
  String get newAlbumBtn => isVi ? 'Tạo mới' : 'New';
  String get createAlbumTitle =>
      isVi ? 'Tạo bộ sưu tập mới' : 'New Collection';
  String get renameAlbumTitle =>
      isVi ? 'Đổi tên bộ sưu tập' : 'Rename Collection';
  String get albumNameHint =>
      isVi ? 'VD: Du lịch, Gia đình...' : 'e.g. Vacation, Family...';
  String get albumEmptyHint => isVi
      ? 'Chưa có bộ sưu tập. Bấm "Tạo mới" rồi kéo ảnh từ kho chung vào đây — 0 KB nhân bản!'
      : 'No collections yet. Tap "New" and drag photos from the shared library — 0 KB duplicated!';
  String get albumDragHint => isVi
      ? 'Nhấn giữ & kéo ảnh từ kho bên dưới thả vào bộ sưu tập'
      : 'Long-press & drag photos below onto a collection';
  String albumPhotoCount(int n) =>
      isVi ? '$n ảnh' : (n == 1 ? '1 photo' : '$n photos');
  String get playAlbumBtn => isVi ? 'Chạy bộ sưu tập' : 'Play Album';
  String get stopAlbumBtn => isVi ? 'Dừng bộ sưu tập' : 'Stop Album';
  String get playAllPhotosBtn => isVi ? 'Chiếu tất cả' : 'Play All';
  String get playingAlbumTag => isVi ? 'Đang chiếu' : 'Playing';
  String get addPhotosToAlbumBtn => isVi ? 'Chọn ảnh' : 'Pick Photos';
  String get pickPhotosTitle =>
      isVi ? 'Thêm ảnh vào bộ sưu tập' : 'Add Photos to Collection';
  String get albumRemoveRefNote => isVi
      ? 'Gỡ khỏi bộ sưu tập chỉ bỏ liên kết, không xóa ảnh gốc trên Flash.'
      : 'Removing only drops the reference — Flash file stays safe.';
  String deleteAlbumTitle(String name) =>
      isVi ? 'Xóa bộ sưu tập "$name"?' : 'Delete "$name"?';
  String get deleteAlbumBody => isVi
      ? 'Các ảnh gốc trong kho dùng chung trên khung vẫn được giữ nguyên 100%.'
      : 'All original photos in the shared Frame library stay 100% intact.';
  String addedToAlbumToast(String album) =>
      isVi ? 'Đã thêm ảnh vào "$album"' : 'Added photo to "$album"';
  String alreadyInAlbumToast(String album) =>
      isVi ? 'Ảnh đã có trong "$album"' : 'Photo already in "$album"';
  String get albumNeedTwoPhotos => isVi
      ? 'Bộ sưu tập cần ít nhất 2 ảnh trên khung để trình chiếu.'
      : 'Collection needs at least 2 photos on Frame to play.';
  String get albumOrderSequential => isVi ? 'Tuần tự' : 'Sequential';
  String get albumOrderShuffle => isVi ? 'Ngẫu nhiên' : 'Shuffle';
  String get albumIntervalLabel => isVi ? 'Chu kỳ' : 'Interval';
  String get albumOrderLabel => isVi ? 'Thứ tự' : 'Order';
  String get saveBtn => isVi ? 'Lưu' : 'Save';
  String get renameBtn => isVi ? 'Đổi tên' : 'Rename';
  String get doneBtn => isVi ? 'Xong' : 'Done';
  String get dropHereLabel => isVi ? 'Thả để thêm' : 'Drop to add';
  String get albumEmptyPhotosHint => isVi
      ? 'Chưa có ảnh nào. Bấm "Chọn ảnh" hoặc kéo ảnh vào hộp bộ sưu tập.'
      : 'No photos yet. Tap "Pick Photos" or drag photos onto this collection.';
  String get moveUpTip => isVi ? 'Đưa lên' : 'Move up';
  String get moveDownTip => isVi ? 'Đưa xuống' : 'Move down';
  String get removeFromAlbumTip =>
      isVi ? 'Gỡ khỏi bộ sưu tập' : 'Remove from collection';
  String get albumLimitToast => isVi
      ? 'Tối đa 12 bộ sưu tập trên khung.'
      : 'Maximum 12 collections on Frame.';
  String get albumPhotoLimitToast => isVi
      ? 'Tối đa 64 ảnh mỗi bộ sưu tập.'
      : 'Maximum 64 photos per collection.';
  String get albumSaveErrorPrefix =>
      isVi ? 'Lỗi lưu bộ sưu tập' : 'Save collection failed';

  // Phase 2: Mini GIF Crop / Zoom / Framing
  String get gifFramingLabel =>
      isVi ? 'Căn khung & Zoom GIF' : 'GIF Framing & Zoom';
  String get gifFrameTop => isVi ? '⬆️ Phần trên' : '⬆️ Top';
  String get gifFrameCenter => isVi ? '🎯 Giữa' : '🎯 Center';
  String get gifFrameBottom => isVi ? '⬇️ Phần dưới' : '⬇️ Bottom';
  String get gifZoomLabel => isVi ? 'Zoom GIF' : 'GIF Zoom';
  String get gifPanYLabel => isVi ? 'Dịch lên / xuống' : 'Vertical pan';
  String get gifPanXLabel => isVi ? 'Dịch trái / phải' : 'Horizontal pan';

  // Phase 3: Keychain Battery & Hardware Slide Switch (GPIO 1 & GPIO 3)
  String get keychainPowerTitle => isVi
      ? '🔋 PIN MÓC KHÓA & CÔNG TẮC GẠT (GPIO 1 / GPIO 3)'
      : '🔋 KEYCHAIN BATTERY & SLIDE SWITCH (GPIO 1 / 3)';
  String batteryStatusText(bool connected, int pct, int mv) {
    if (!connected || mv <= 0) {
      return isVi
          ? 'Pin LiPo (GPIO 1): Chưa gắn cầu phân áp (nhấn 1 lần BOOT để xem trên khung)'
          : 'LiPo Battery (GPIO 1): Divider not detected (1-click BOOT on frame)';
    }
    final vStr = (mv / 1000.0).toStringAsFixed(2);
    return isVi
        ? 'Pin LiPo: $pct% ($vStr V) • Nhấn 1 lần BOOT hiện 5s'
        : 'LiPo Battery: $pct% ($vStr V) • 1-click BOOT for 5s OSD';
  }

  String get pwrSwitchToggleTitle => isVi
      ? '🔌 Công tắc gạt Ngủ sâu (GPIO 3 ↔ GND)'
      : '🔌 Deep-Sleep Slide Switch (GPIO 3 ↔ GND)';
  String pwrSwitchSubText(bool pinLow, bool armed) {
    if (pinLow) {
      return isVi
          ? 'Chân GPIO 3: Đang nối GND (ON) — Gạt hở mạch sẽ ngủ sâu vài chục µA'
          : 'GPIO 3: Grounded (ON) — Opening switch enters µA Deep Sleep';
    }
    return armed
        ? (isVi
              ? 'Chân GPIO 3: Đang hở (Chuẩn bị ngủ sâu)'
              : 'GPIO 3: Open (Entering Deep Sleep)')
        : (isVi
              ? 'Chân GPIO 3: Đang hở — Tự động kích hoạt ngay khi gạt nối GND'
              : 'GPIO 3: Open — Auto-arms automatically once shorted to GND');
  }

  String get pwrSwitchOpenWarnTitle => isVi
      ? 'Chân GPIO 3 hiện đang hở!'
      : 'GPIO 3 is currently open!';
  String get pwrSwitchOpenWarnBody => isVi
      ? 'Chân GPIO 3 chưa nối xuống GND. Nếu bật chế độ công tắc gạt ngay bây giờ, khung sẽ hiểu công tắc đang TẮT và ngủ sâu luôn cho đến khi bạn nối GPIO 3 với GND (hoặc bấm RST + giữ BOOT để mở khóa).\n\nBạn vẫn muốn bật ngay chứ?'
      : 'GPIO 3 is not shorted to GND right now. Enabling slide-switch mode now will immediately put the Frame into Deep Sleep until GPIO 3 is connected to GND (or press RST + hold BOOT to disarm).\n\nEnable anyway?';
  String get enableNowBtn => isVi ? 'Bật & Ngủ ngay' : 'Enable & Sleep';

  // Phase 4: Eco Wi-Fi Auto-Off, Battery Calibration, Low Battery Alert
  String get ecoModeTitle => isVi
      ? '🍃 Tự tắt Wi-Fi khi rảnh (Eco Mode)'
      : '🍃 Wi-Fi Auto-Off When Idle (Eco Mode)';
  String ecoModeSub(int mins, bool telegramEnabled) {
    if (telegramEnabled) {
      return isVi
          ? 'Đang bật nhận ảnh Telegram từ xa nên Wi-Fi luôn thức. Tắt Telegram để tự ngắt Wi-Fi sau ${mins}p rảnh (nhấn đúp BOOT để bật lại).'
          : 'Remote Telegram relay is ON so Wi-Fi stays awake. Turn off Telegram to sleep Wi-Fi after ${mins}m idle (double-click BOOT to wake).';
    }
    return isVi
        ? 'Tắt Wi-Fi & hạ CPU 80MHz sau ${mins}p không thao tác (tăng gấp 2-3x pin). Nhấn đúp nút BOOT để bật lại.'
        : 'Turns off Wi-Fi & drops CPU to 80MHz after ${mins}m idle (2-3x battery). Double-click BOOT to wake Wi-Fi.';
  }

  String get ecoTimeoutLabel =>
      isVi ? 'Thời gian chờ tắt Wi-Fi' : 'Idle timeout';
  String ecoMinutesOpt(int m) => isVi ? '${m}p' : '${m}m';

  String get batCalibBtn => isVi ? 'Calib' : 'Calib';
  String get batCalibTitle =>
      isVi ? '📏 Hiệu chuẩn điện áp Pin (ADC)' : '📏 Calibrate Battery Voltage (ADC)';
  String batCalibHint(String currentV) => isVi
      ? 'Khung đang đọc: $currentV V.\nĐo thực tế 2 cực pin bằng đồng hồ VOM rồi nhập vào đây (3.00 – 4.50 V), hoặc bấm "Mặc định" để dùng hệ số gốc.'
      : 'Frame reads: $currentV V.\nMeasure battery terminals with a multimeter (3.00 – 4.50 V), or tap "Default" to reset.';
  String get batCalibFieldLabel =>
      isVi ? 'Điện áp thực tế (Volt)' : 'Measured voltage (Volt)';
  String get batCalibResetBtn => isVi ? 'Mặc định' : 'Default';
  String get batCalibInvalidMsg => isVi
      ? 'Vui lòng nhập điện áp từ 3.00 đến 4.50 V!'
      : 'Please enter a voltage between 3.00 and 4.50 V!';
  String get batCalibSuccessToast => isVi
      ? '✅ Đã hiệu chuẩn lại thông số đọc pin!'
      : '✅ Battery voltage calibration updated!';
  String get batCalibErrorPrefix =>
      isVi ? 'Lỗi hiệu chuẩn pin' : 'Battery calibration failed';

  String lowBatteryBanner(int pct, String vStr) => isVi
      ? '⚠️ Pin yếu ($pct% • $vStr V) — Hãy cắm sạc USB-C cho móc khóa!'
      : '⚠️ Low battery ($pct% • $vStr V) — Please plug in USB-C charger!';
}
