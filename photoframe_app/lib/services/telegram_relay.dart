import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import 'frame_api.dart';

class DetectedTelegramChat {
  final String chatId;
  final String title;

  const DetectedTelegramChat({required this.chatId, required this.title});
}

class TelegramRelayService {
  static const _prefKeyBotToken = 'pf_tg_bot_token';
  static const _prefKeyChatId = 'pf_tg_chat_id';

  final http.Client _client;
  AppStrings s;

  String botToken = '';
  String chatId = '';

  TelegramRelayService({http.Client? client, this.s = AppStrings.vi})
      : _client = client ?? http.Client();

  void dispose() {
    _client.close();
  }

  /// Lấy Chat ID đầu tiên trong danh sách (hỗ trợ trường hợp nhập nhiều ID cách nhau dấu phẩy cho gia đình)
  String get primaryChatId {
    for (final part in chatId.split(RegExp(r'[,;\n]'))) {
      final trimmed = part.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }

  bool get isConfigured =>
      botToken.trim().length > 15 && primaryChatId.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    botToken = prefs.getString(_prefKeyBotToken) ?? '';
    chatId = prefs.getString(_prefKeyChatId) ?? '';
  }

  Future<void> saveLocalCredentials({
    required String token,
    required String targetChatId,
  }) async {
    botToken = token.trim();
    chatId = targetChatId.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyBotToken, botToken);
    await prefs.setString(_prefKeyChatId, chatId);
  }

  DetectedTelegramChat? _extractLatestChatFromUpdatesBody(String body) {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final results = (data['result'] as List?) ?? const [];
    for (int i = results.length - 1; i >= 0; i--) {
      final item = results[i] as Map<String, dynamic>;
      final msg =
          (item['message'] ?? item['channel_post']) as Map<String, dynamic>?;
      final chat = msg?['chat'] as Map<String, dynamic>?;
      if (chat != null && chat['id'] != null) {
        final idStr = chat['id'].toString();
        final name = (chat['title'] ??
                chat['username'] ??
                chat['first_name'] ??
                'Telegram')
            .toString();
        return DetectedTelegramChat(chatId: idStr, title: name);
      }
    }
    return null;
  }

  Future<DetectedTelegramChat> detectLatestChatId(
    String rawToken, {
    int longPollSec = 0,
    void Function()? onWaitingForMessage,
  }) async {
    final tok = rawToken.trim();
    if (tok.length < 15) {
      throw FrameApiException(s.invalidBotTokenMsg);
    }
    try {
      // Bước 1: Kiểm tra tức thì tin nhắn đang chờ trong hàng đợi
      final quickUri = Uri.https('api.telegram.org', '/bot$tok/getUpdates', {
        'limit': '10',
        'timeout': '0',
      });
      final quickRes =
          await _client.get(quickUri).timeout(const Duration(seconds: 10));
      if (quickRes.statusCode != 200) {
        throw FrameApiException(s.telegramRejectedToken(quickRes.statusCode));
      }
      final immediate = _extractLatestChatFromUpdatesBody(quickRes.body);
      if (immediate != null) return immediate;

      // Bước 2: Nếu hàng đợi trống (ví dụ Khung ảnh ở nhà vừa poll lấy mất tin cũ),
      // mở cửa sổ long-polling đón trực tiếp tin nhắn mới trước chu kỳ 20s của Khung!
      if (longPollSec > 0) {
        onWaitingForMessage?.call();
        final waitUri = Uri.https('api.telegram.org', '/bot$tok/getUpdates', {
          'limit': '5',
          'timeout': longPollSec.toString(),
        });
        final waitRes = await _client
            .get(waitUri)
            .timeout(Duration(seconds: longPollSec + 5));
        if (waitRes.statusCode == 200) {
          final caught = _extractLatestChatFromUpdatesBody(waitRes.body);
          if (caught != null) return caught;
        }
      }

      throw FrameApiException(s.noTelegramMsgConflictHint);
    } catch (e) {
      if (e is FrameApiException) rethrow;
      throw FrameApiException(s.telegramConnError(e));
    }
  }

  /// Gửi ảnh (.jpg 4:4:4, Polaroid viết tay) hoặc ảnh động (.pfa) nguyên bản không nén lại qua Internet
  Future<void> sendMediaRemotely(
    Uint8List bytes, {
    required String filename,
    String caption = '#pf',
  }) async {
    final targetChat = primaryChatId;
    if (botToken.trim().length <= 15 || targetChat.isEmpty) {
      throw FrameApiException(s.telegramNotConfiguredMsg);
    }
    try {
      final uri = Uri.https(
        'api.telegram.org',
        '/bot${botToken.trim()}/sendDocument',
      );
      final req = http.MultipartRequest('POST', uri);
      req.fields['chat_id'] = targetChat;
      req.fields['caption'] = caption.trim().isEmpty ? '#pf' : caption.trim();
      req.files.add(
        http.MultipartFile.fromBytes('document', bytes, filename: filename),
      );
      final streamed =
          await _client.send(req).timeout(const Duration(seconds: 20));
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode != 200) {
        throw FrameApiException(
          s.remoteSendFailedHttp(res.statusCode, res.body),
        );
      }
    } catch (e) {
      if (e is FrameApiException) rethrow;
      throw FrameApiException(s.remoteSendNetworkError(e));
    }
  }

  /// Gửi nhanh 1 lời nhắn chữ từ xa để hiện lên khung ảnh đang chiếu ở nhà
  Future<void> sendTextNoteRemotely(String textNote) async {
    final targetChat = primaryChatId;
    if (botToken.trim().length <= 15 || targetChat.isEmpty) {
      throw FrameApiException(s.telegramNotConfiguredMsg);
    }
    final clean = textNote.trim();
    if (clean.isEmpty) return;
    try {
      final uri = Uri.https(
        'api.telegram.org',
        '/bot${botToken.trim()}/sendMessage',
      );
      final res = await _client
          .post(uri, body: {'chat_id': targetChat, 'text': clean})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        throw FrameApiException(s.noteSendFailedHttp(res.statusCode));
      }
    } catch (e) {
      if (e is FrameApiException) rethrow;
      throw FrameApiException(s.noteSendNetworkError(e));
    }
  }
}
