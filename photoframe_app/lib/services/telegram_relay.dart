import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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

  String botToken = '';
  String chatId = '';

  TelegramRelayService({http.Client? client})
      : _client = client ?? http.Client();

  void dispose() {
    _client.close();
  }

  bool get isConfigured =>
      botToken.trim().length > 15 && chatId.trim().isNotEmpty;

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

  Future<DetectedTelegramChat> detectLatestChatId(String rawToken) async {
    final tok = rawToken.trim();
    if (tok.length < 15) {
      throw const FrameApiException('Vui lòng nhập Bot Token hợp lệ từ @BotFather!');
    }
    try {
      final uri = Uri.https('api.telegram.org', '/bot$tok/getUpdates', {
        'limit': '10',
        'timeout': '0',
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw FrameApiException(
          'Telegram từ chối Token (HTTP ${res.statusCode}). Kiểm tra lại Bot Token!',
        );
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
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
      throw const FrameApiException(
        'Chưa thấy tin nhắn nào! Hãy mở Telegram nhắn "hi" vào Bot của bạn rồi bấm lại.',
      );
    } catch (e) {
      if (e is FrameApiException) rethrow;
      throw FrameApiException('Lỗi kết nối tới Telegram: $e');
    }
  }

  /// Gửi ảnh (.jpg 4:4:4, Polaroid viết tay) hoặc ảnh động (.pfa) nguyên bản không nén lại qua Internet
  Future<void> sendMediaRemotely(
    Uint8List bytes, {
    required String filename,
    String caption = '#pf',
  }) async {
    if (!isConfigured) {
      throw const FrameApiException(
        'Chưa cấu hình Telegram Bot Token & Chat ID trong tab Thiết bị!',
      );
    }
    try {
      final uri = Uri.https(
        'api.telegram.org',
        '/bot${botToken.trim()}/sendDocument',
      );
      final req = http.MultipartRequest('POST', uri);
      req.fields['chat_id'] = chatId.trim();
      req.fields['caption'] = caption.trim().isEmpty ? '#pf' : caption.trim();
      req.files.add(
        http.MultipartFile.fromBytes('document', bytes, filename: filename),
      );
      final streamed =
          await _client.send(req).timeout(const Duration(seconds: 20));
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode != 200) {
        throw FrameApiException(
          'Gửi từ xa thất bại (HTTP ${res.statusCode}): ${res.body}',
        );
      }
    } catch (e) {
      if (e is FrameApiException) rethrow;
      throw FrameApiException('Lỗi mạng khi gửi từ xa: $e');
    }
  }

  /// Gửi nhanh 1 lời nhắn chữ từ xa để hiện lên khung ảnh đang chiếu ở nhà
  Future<void> sendTextNoteRemotely(String textNote) async {
    if (!isConfigured) {
      throw const FrameApiException(
        'Chưa cấu hình Telegram Bot Token & Chat ID trong tab Thiết bị!',
      );
    }
    final clean = textNote.trim();
    if (clean.isEmpty) return;
    try {
      final uri = Uri.https(
        'api.telegram.org',
        '/bot${botToken.trim()}/sendMessage',
      );
      final res = await _client
          .post(uri, body: {'chat_id': chatId.trim(), 'text': clean})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        throw FrameApiException('Gửi lời nhắn thất bại (HTTP ${res.statusCode})');
      }
    } catch (e) {
      if (e is FrameApiException) rethrow;
      throw FrameApiException('Lỗi mạng khi gửi lời nhắn: $e');
    }
  }
}
