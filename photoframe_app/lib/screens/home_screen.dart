import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import '../services/frame_api.dart';
import '../services/telegram_relay.dart';
import '../services/wifi_connector.dart';
import '../utils/sticky_note_renderer.dart';
import '../widgets/device_settings_card.dart';
import '../widgets/story_editor_card.dart';
import 'qr_scanner_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _prefKeyLang = 'pf_lang';

  final FrameApiService _api = FrameApiService();
  final TelegramRelayService _telegram = TelegramRelayService();
  final WifiConnector _wifi = WifiConnector();

  final TextEditingController _pinCtrl = TextEditingController();
  final TextEditingController _wifiSsidCtrl = TextEditingController();
  final TextEditingController _wifiPassCtrl = TextEditingController();
  final TextEditingController _tgTokenCtrl = TextEditingController();
  final TextEditingController _tgChatIdCtrl = TextEditingController();
  final TextEditingController _quickNoteCtrl = TextEditingController();

  int _tabIndex = 0;
  AppStrings _s = AppStrings.vi;

  bool _loading = true;
  bool _refreshingGallery = false;
  bool _connected = false;
  bool _unauthorized = false;
  bool _busy = false;
  bool _uploading = false;
  bool _sendingRemote = false;
  String? _errorMsg;
  GalleryData? _gallery;

  // Brightness & Slideshow state
  double _brightness = 80;
  Timer? _brightThrottle;
  Timer? _slideshowPollTimer;

  // Device / Wi-Fi / Remote Telegram tab state
  List<Map<String, dynamic>> _scannedWifi = [];
  bool _scanningWifi = false;
  bool _savingWifi = false;
  bool _pairingPin = false;

  bool _remoteEnabled = false;
  bool _obscureTgToken = true;
  bool _detectingChat = false;
  bool _savingRemote = false;
  bool _sendingQuickNote = false;
  StickyNoteTheme _stickyTheme = StickyNoteTheme.warmYellow;
  String _remoteFrameStatusText = '';
  bool _studioScrollLocked = false;

  // Phase 2: Display Orientation, NTP Night Mode, Corner Clock & Wi-Fi OTA
  int _frameRotation = 0;
  bool _clockOverlay = false;
  bool _nightMode = false;
  int _nightStartMin = 1380; // 23:00
  int _nightEndMin = 390; // 06:30
  int _nightBright = 0;
  bool _pwrSwitch = false;
  bool _savingDisplaySettings = false;
  bool _otaUploading = false;
  double _otaProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _initAll();
    _slideshowPollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      final g = _gallery;
      if (g != null &&
          g.slideshow &&
          _connected &&
          !_unauthorized &&
          !_busy &&
          !_uploading &&
          !_refreshingGallery) {
        _refreshGallery(includeRemoteStatus: false);
      }
    });
  }

  @override
  void dispose() {
    _brightThrottle?.cancel();
    _slideshowPollTimer?.cancel();
    _pinCtrl.dispose();
    _wifiSsidCtrl.dispose();
    _wifiPassCtrl.dispose();
    _tgTokenCtrl.dispose();
    _tgChatIdCtrl.dispose();
    _quickNoteCtrl.dispose();
    _telegram.dispose();
    _api.dispose();
    super.dispose();
  }

  Future<void> _initAll() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString(_prefKeyLang) ?? 'vi';
    final langStrings = savedLang == 'en' ? AppStrings.en : AppStrings.vi;
    _api.s = langStrings;
    _telegram.s = langStrings;
    await _telegram.init();
    if (mounted) {
      setState(() {
        _s = langStrings;
        _tgTokenCtrl.text = _telegram.botToken;
        _tgChatIdCtrl.text = _telegram.chatId;
      });
    }
    await _api.init();
    await _refreshGallery();
  }

  Future<void> _toggleLanguage() async {
    final next = _s.isVi ? AppStrings.en : AppStrings.vi;
    _api.s = next;
    _telegram.s = next;
    setState(() {
      _s = next;
      if (_unauthorized) {
        _errorMsg = next.lockedMsg;
      } else if (!_connected && _errorMsg != null) {
        _errorMsg = next.disconnectedFrom(_api.host);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyLang, next.code);
  }

  void _showToast(String msg, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.red.shade700 : const Color(0xFF0088CC),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _applyUnauthorizedState([String? msg]) {
    if (!mounted) return;
    setState(() {
      _connected = true;
      _unauthorized = true;
      _errorMsg = msg ?? _s.lockedMsg;
      _loading = false;
    });
  }

  void _applyDisconnectedState(String msg) {
    if (!mounted) return;
    setState(() {
      _connected = false;
      _unauthorized = false;
      _errorMsg = msg;
      _loading = false;
    });
  }

  Future<T?> _guard<T>(
    Future<T> Function() action, {
    Duration timeout = const Duration(seconds: 15),
    String? errorPrefix,
    bool trackBusy = false,
  }) async {
    if (trackBusy && mounted) {
      setState(() => _busy = true);
    }
    try {
      return await action().timeout(timeout);
    } on FrameUnauthorizedException catch (e) {
      _applyUnauthorizedState(e.message);
      _showToast(e.message, error: true);
      return null;
    } on TimeoutException {
      final msg = _s.frameTimeout(_api.host);
      _applyDisconnectedState(_s.disconnectedFrom(_api.host));
      _showToast(
        errorPrefix != null ? '$errorPrefix: $msg' : msg,
        error: true,
      );
      return null;
    } on FrameApiException catch (e) {
      if (e.isConnectionError) {
        _applyDisconnectedState(_s.disconnectedFrom(_api.host));
      }
      _showToast(
        errorPrefix != null ? '$errorPrefix: ${e.message}' : e.message,
        error: true,
      );
      return null;
    } catch (e) {
      _showToast(
        errorPrefix != null ? '$errorPrefix: $e' : _s.genericError(e),
        error: true,
      );
      return null;
    } finally {
      if (trackBusy && mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _refreshRemoteStatusQuietly() async {
    try {
      final info = await _api.fetchRemoteConfig();
      if (!mounted) return;
      setState(() {
        _remoteEnabled = info.enabled;
        _remoteFrameStatusText = info.status;
        if (_tgChatIdCtrl.text.trim().isEmpty && info.chatId.isNotEmpty) {
          _tgChatIdCtrl.text = info.chatId;
        }
      });
    } catch (_) {}
  }

  Future<void> _refreshGallery({
    bool showToastOnError = false,
    bool includeRemoteStatus = true,
  }) async {
    if (_refreshingGallery) return;
    _refreshingGallery = true;
    if (mounted) {
      setState(() {
        _loading = _gallery == null;
        _errorMsg = null;
        _unauthorized = false;
      });
    }
    try {
      final data = await _api
          .fetchGallery()
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() {
        _gallery = data;
        _connected = true;
        _unauthorized = false;
        _brightness = data.brightness.toDouble();
        _frameRotation = data.rotation;
        _clockOverlay = data.clockOverlay;
        _nightMode = data.nightMode;
        _nightStartMin = data.nightStartMin;
        _nightEndMin = data.nightEndMin;
        _nightBright = data.nightBright;
        _pwrSwitch = data.pwrSwitch;
        if (_wifiSsidCtrl.text.isEmpty && data.staSsid.isNotEmpty) {
          _wifiSsidCtrl.text = data.staSsid;
        }
        _loading = false;
      });
      if (includeRemoteStatus) {
        unawaited(_refreshRemoteStatusQuietly());
      }
    } on FrameUnauthorizedException catch (e) {
      _applyUnauthorizedState(e.message);
      if (showToastOnError) _showToast(e.message, error: true);
    } on FrameApiException catch (e) {
      _applyDisconnectedState(_s.disconnectedFrom(_api.host));
      if (showToastOnError) _showToast(e.message, error: true);
    } catch (e) {
      _applyDisconnectedState(_s.disconnectedFrom(_api.host));
      if (showToastOnError) {
        _showToast(_s.cannotConnectFrame(e), error: true);
      }
    } finally {
      _refreshingGallery = false;
    }
  }

  Future<bool> _connectToFrameAp(String ssid, String pass) async {
    if (!_wifi.isSupported || ssid.isEmpty) return false;
    _showToast(_s.connectingPhoneWifi(ssid));
    final ok = await _wifi.connectToAp(ssid: ssid, password: pass);
    if (ok) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    return ok;
  }

  Future<void> _pairWithRetry(
    String ip,
    String pin, {
    int attempts = 2,
  }) async {
    Object? lastErr;
    for (int i = 0; i < attempts; i++) {
      try {
        await _api.pairWithPin(ip, pin).timeout(const Duration(seconds: 7));
        return;
      } catch (e) {
        lastErr = e;
        if (i + 1 < attempts) {
          await Future<void>.delayed(const Duration(milliseconds: 750));
        }
      }
    }
    throw lastErr ?? FrameApiException(_s.pairFailedGeneric);
  }

  Future<void> _showApPairFallbackDialog({
    required String ip,
    required String pin,
    required String ap,
    required String pw,
    required String reason,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131721),
        title: Text(_s.apPairDialogTitle),
        content: SelectableText(_s.apPairDialogBody(reason, ap, pw)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_s.close),
          ),
          if (_wifi.isSupported)
            OutlinedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final joined = await _connectToFrameAp(ap, pw);
                if (joined) {
                  final ok = await _guard(
                    () async {
                      await _pairWithRetry(ip, pin, attempts: 3);
                      return true;
                    },
                    errorPrefix: _s.pairErrorPrefix,
                  );
                  if (ok == true) {
                    _showToast(_s.pairedWifiSuccess(ap));
                    await _refreshGallery();
                  }
                }
              },
              child: Text(_s.autoReconnectBtn),
            ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final ok = await _guard(
                () async {
                  await _pairWithRetry(ip, pin, attempts: 2);
                  return true;
                },
                errorPrefix: _s.pairErrorPrefix,
              );
              if (ok == true) {
                _showToast(_s.pairSuccessToast);
                await _refreshGallery();
              }
            },
            child: Text(_s.pairNowBtn),
          ),
        ],
      ),
    );
  }

  Future<void> _scanQr() async {
    final raw = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => QrScannerScreen(s: _s)));
    if (raw == null || raw.isEmpty || !mounted) return;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (decoded['t'] == 'pf') {
        final ip = (decoded['ip'] ?? '192.168.4.1').toString();
        final pin = (decoded['pin'] ?? '').toString();
        final ap = (decoded['ap'] ?? '').toString();
        final pw = (decoded['pw'] ?? '').toString();

        if (ap.isEmpty) {
          await _wifi.unbindAp();
          _showToast(_s.connectingFrameIp(ip));
          try {
            await _pairWithRetry(ip, pin, attempts: 2);
            _showToast(_s.pairedLanSuccess);
            await _refreshGallery();
          } catch (err) {
            if (!mounted) return;
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: const Color(0xFF131721),
                title: Text(_s.unreachableFrameTitle),
                content: SelectableText(_s.unreachableFrameBody(err, ip)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(_s.close),
                  ),
                ],
              ),
            );
          }
          return;
        } else {
          if (_wifi.isSupported) {
            final joined = await _connectToFrameAp(ap, pw);
            try {
              await _pairWithRetry(ip, pin, attempts: joined ? 3 : 1);
              _showToast(_s.pairedWifiSuccess(ap));
              await _refreshGallery();
              return;
            } catch (err) {
              await _showApPairFallbackDialog(
                ip: ip,
                pin: pin,
                ap: ap,
                pw: pw,
                reason: '$err',
              );
              return;
            }
          } else {
            try {
              await _pairWithRetry(ip, pin, attempts: 1);
              _showToast(_s.pairSuccessToast);
              await _refreshGallery();
            } catch (_) {
              await _showApPairFallbackDialog(
                ip: ip,
                pin: pin,
                ap: ap,
                pw: pw,
                reason: _s.frameInApModeReason(ap),
              );
            }
            return;
          }
        }
      }
    } catch (_) {}

    final wifiCreds = WifiConnector.parseWifiQr(raw);
    if (wifiCreds != null) {
      if (_wifi.isSupported) {
        final ok = await _connectToFrameAp(
          wifiCreds.ssid,
          wifiCreds.password,
        );
        if (ok) {
          await _api.setHost('192.168.4.1');
          _showToast(_s.joinedWifiToast(wifiCreds.ssid));
          await _refreshGallery(showToastOnError: true);
          return;
        }
      }
      _showToast(
        _s.joinWifiManualHint(wifiCreds.ssid, wifiCreds.password),
        error: true,
      );
      return;
    }

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      final uri = Uri.tryParse(raw);
      if (uri != null && uri.host.isNotEmpty) {
        await _api.setHost(uri.host);
        _showToast(_s.hostChangedTo(uri.host));
        await _refreshGallery(showToastOnError: true);
        return;
      }
    }

    _showToast(_s.invalidQrPayload(raw), error: true);
  }

  Future<void> _submitManualPin() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length != 6) {
      _showToast(_s.enterSixDigitPin, error: true);
      return;
    }
    setState(() => _pairingPin = true);
    try {
      final res = await _guard(
        () => _api.pairWithPin(_api.host, pin),
        errorPrefix: _s.pairFailedPrefix,
      );
      if (res != null) {
        _pinCtrl.clear();
        _showToast(_s.pinPairSuccess);
        await _refreshGallery();
      }
    } finally {
      if (mounted) setState(() => _pairingPin = false);
    }
  }

  Future<void> _uploadMediaToFrame(
    Uint8List mediaBytes, {
    required String filename,
  }) async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final msg = await _guard(
        () => _api.uploadPhoto(mediaBytes, filename: filename),
        timeout: const Duration(seconds: 22),
        errorPrefix: _s.uploadFailedPrefix,
      );
      if (msg != null) {
        _showToast(msg);
        await _refreshGallery(includeRemoteStatus: false);
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _sendMediaOverInternet(
    Uint8List mediaBytes, {
    required String filename,
  }) async {
    if (_sendingRemote) return;
    await _telegram.saveLocalCredentials(
      token: _tgTokenCtrl.text,
      targetChatId: _tgChatIdCtrl.text,
    );
    if (!_telegram.isConfigured) {
      _showToast(_s.configureTelegramFirst, error: true);
      setState(() => _tabIndex = 2);
      return;
    }

    setState(() => _sendingRemote = true);
    try {
      await _telegram.sendMediaRemotely(mediaBytes, filename: filename);
      // Nếu điện thoại cũng đang cùng LAN với khung -> báo khung kéo ảnh về ngay tức thì
      if (_connected && !_unauthorized) {
        unawaited(_api.triggerRemoteCheckNow().catchError((_) {}));
      }
      _showToast(
        _s.isVi
            ? '☁️ Đã gửi qua Internet! Khung ảnh ở nhà sẽ tự tải về trong ít giây.'
            : '☁️ Sent over Internet! Your Frame will display it shortly.',
      );
    } catch (e) {
      _showToast('$e', error: true);
    } finally {
      if (mounted) setState(() => _sendingRemote = false);
    }
  }

  Future<void> _detectTelegramChatId() async {
    setState(() => _detectingChat = true);
    final shouldPauseFrame =
        _connected && !_unauthorized && _gallery != null && _remoteEnabled;
    if (shouldPauseFrame) {
      // Tạm dừng auto-poll trên khung ảnh (nếu đang chung mạng LAN) để khung không đọc mất tin nhắn test
      await _api
          .saveRemoteConfig(enabled: false, chatId: _tgChatIdCtrl.text.trim())
          .catchError((_) {});
    }
    try {
      final found = await _telegram.detectLatestChatId(
        _tgTokenCtrl.text,
        longPollSec: 8,
        onWaitingForMessage: () => _showToast(_s.detectingChatWaitToast),
      );
      if (!mounted) return;
      setState(() {
        _tgChatIdCtrl.text = found.chatId;
      });
      await _telegram.saveLocalCredentials(
        token: _tgTokenCtrl.text,
        targetChatId: found.chatId,
      );
      _showToast(_s.chatIdFoundToast(found.chatId, found.title));
    } catch (e) {
      _showToast('$e', error: true);
    } finally {
      if (shouldPauseFrame && _tgChatIdCtrl.text.trim().isNotEmpty) {
        final tok = _tgTokenCtrl.text.trim();
        await _api
            .saveRemoteConfig(
              enabled: true,
              token: tok.isNotEmpty ? tok : null,
              chatId: _tgChatIdCtrl.text.trim(),
            )
            .catchError((_) {});
      }
      if (mounted) setState(() => _detectingChat = false);
    }
  }

  Future<void> _saveRemoteRelaySettings() async {
    final tok = _tgTokenCtrl.text.trim();
    final cid = _tgChatIdCtrl.text.trim();
    await _telegram.saveLocalCredentials(token: tok, targetChatId: cid);
    setState(() {});

    if (_remoteEnabled && _telegram.primaryChatId.isEmpty) {
      _showToast(_s.enterChatIdRequired, error: true);
      return;
    }

    final ready = _connected && !_unauthorized && _gallery != null;
    if (!ready) {
      _showToast(_s.savedRemoteLocalOnly);
      return;
    }

    setState(() => _savingRemote = true);
    try {
      var ok = false;
      await _guard(() async {
        await _api.saveRemoteConfig(
          enabled: _remoteEnabled,
          token: tok.isNotEmpty ? tok : null,
          chatId: cid,
        );
        ok = true;
      }, errorPrefix: _s.syncRemoteErrorPrefix);
      if (ok) {
        _showToast(_s.syncedRemoteToFrameToast);
        await Future<void>.delayed(const Duration(seconds: 2));
        await _refreshRemoteStatusQuietly();
      }
    } finally {
      if (mounted) setState(() => _savingRemote = false);
    }
  }

  Future<void> _sendStickyNoteCard({required bool viaCloud}) async {
    final note = _quickNoteCtrl.text.trim();
    if (note.isEmpty) return;

    if (viaCloud) {
      await _telegram.saveLocalCredentials(
        token: _tgTokenCtrl.text,
        targetChatId: _tgChatIdCtrl.text,
      );
      if (!_telegram.isConfigured) {
        _showToast(_s.configureTelegramFirst, error: true);
        return;
      }
    } else if (!(_connected && !_unauthorized && _gallery != null)) {
      _showToast(_s.disconnectedFrom(_api.host), error: true);
      return;
    }

    setState(() => _sendingQuickNote = true);
    try {
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      final jpegBytes = await renderStickyNoteJpeg240(
        message: note,
        theme: _stickyTheme,
        footer: '💌 $hh:$mm',
      );
      if (viaCloud) {
        await _telegram.sendMediaRemotely(
          jpegBytes,
          filename: 'sticky_note.jpg',
        );
        if (_connected && !_unauthorized) {
          unawaited(_api.triggerRemoteCheckNow().catchError((_) {}));
        }
        _showToast(_s.sentQuickNoteToast);
      } else {
        await _guard(
          () => _api.uploadPhoto(jpegBytes, filename: 'sticky_note.jpg'),
          timeout: const Duration(seconds: 20),
          errorPrefix: _s.uploadFailedPrefix,
        );
        _showToast(_s.sentStickyLanToast);
        await _refreshGallery(includeRemoteStatus: false);
      }
      _quickNoteCtrl.clear();
    } catch (e) {
      _showToast('$e', error: true);
    } finally {
      if (mounted) setState(() => _sendingQuickNote = false);
    }
  }

  Future<void> _saveDisplayAndNight({
    int? rotation,
    bool? clockOverlay,
    bool? nightMode,
    bool? pwrSwitch,
    bool showToastOnSuccess = true,
  }) async {
    setState(() => _savingDisplaySettings = true);
    var ok = false;
    await _guard(() async {
      await _api.saveDisplayAndNightSettings(
        rotation: rotation ?? _frameRotation,
        clockOverlay: clockOverlay ?? _clockOverlay,
        nightMode: nightMode ?? _nightMode,
        nightStartMin: _nightStartMin,
        nightEndMin: _nightEndMin,
        nightBright: _nightBright,
        pwrSwitch: pwrSwitch ?? _pwrSwitch,
      );
      ok = true;
    }, errorPrefix: _s.saveDisplaySettingsErrorPrefix);
    if (mounted) setState(() => _savingDisplaySettings = false);
    if (ok) {
      if (showToastOnSuccess) _showToast(_s.savedDisplaySettingsToast);
      await _refreshGallery(includeRemoteStatus: false);
    }
  }

  Future<void> _handleTogglePwrSwitch(bool wantOn) async {
    final pinLow = _gallery?.pwrPinLow ?? false;
    if (wantOn && !pinLow) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF131721),
          title: Text(_s.pwrSwitchOpenWarnTitle),
          content: Text(_s.pwrSwitchOpenWarnBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_s.enableNowBtn),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    setState(() => _pwrSwitch = wantOn);
    await _saveDisplayAndNight(pwrSwitch: wantOn, showToastOnSuccess: false);
  }

  Future<void> _handlePickAndUploadOta() async {
    if (!_wifi.isSupported) {
      _showToast(_s.otaAndroidOnlyMsg, error: true);
      return;
    }
    try {
      final picked = await _wifi.pickFirmwareBinFile();
      if (picked == null || !mounted) return;
      final bytes = picked.bytes;
      if (bytes.length < 256 || bytes[0] != 0xE9) {
        _showToast(_s.invalidOtaBinMsg, error: true);
        return;
      }

      final kb = (bytes.length / 1024).toStringAsFixed(0);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF131721),
          title: Text(_s.otaConfirmTitle),
          content: Text(_s.otaConfirmBody(picked.name, kb)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_s.otaStartBtn),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      setState(() {
        _otaUploading = true;
        _otaProgress = 0.0;
      });

      await _guard(
        () => _api.uploadOtaFirmware(
          bytes,
          filename: picked.name,
          onProgress: (p) {
            if (mounted && (p - _otaProgress).abs() >= 0.02 || p >= 0.99) {
              setState(() => _otaProgress = p);
            }
          },
        ),
        timeout: const Duration(seconds: 95),
        errorPrefix: _s.otaErrorPrefix,
      ).then((res) {
        if (res != null) {
          _showToast(_s.otaSuccessToast);
          Future<void>.delayed(
            const Duration(seconds: 8),
            () => _refreshGallery(),
          );
        }
      });
    } catch (e) {
      _showToast('${_s.otaErrorPrefix}: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _otaUploading = false;
          _otaProgress = 0.0;
        });
      }
    }
  }

  Future<void> _editHostDialog() async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _HostEditDialog(initialHost: _api.host, s: _s),
    );
    if (saved != null && saved.trim().isNotEmpty) {
      if (!saved.contains('192.168.4.1')) {
        await _wifi.unbindAp();
      }
      await _api.setHost(saved);
      await _refreshGallery(showToastOnError: true);
    }
  }

  Future<void> _confirmAndDeletePhoto(PhotoItem item) async {
    final shortName = item.name.replaceFirst('/photo_', '');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131721),
        title: Text(_s.deleteConfirmTitle(shortName)),
        content: Text(_s.deleteConfirmBody(shortName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_s.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    var ok = false;
    await _guard(() async {
      await _api.deletePhoto(item.name);
      ok = true;
    }, errorPrefix: _s.deletePhotoErrorPrefix, trackBusy: true);
    if (ok) await _refreshGallery(includeRemoteStatus: false);
  }

  Future<void> _inspectPhotoDialog(PhotoItem item) async {
    try {
      final bytes = await _api.fetchPhotoThumb(item.name, item.size);
      if (!mounted) return;
      final kb = (item.size / 1024).toStringAsFixed(1);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF131721),
          title: Text(
            item.name.replaceFirst('/', ''),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(bytes, width: 240, height: 240),
              ),
              const SizedBox(height: 8),
              Text(
                '$kb KB • ${item.anim ? '240×240 Mini GIF (.pfa)' : '240×240 JPEG'}',
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_s.close),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                var ok = false;
                await _guard(() async {
                  await _api.selectPhoto(item.name);
                  ok = true;
                }, errorPrefix: _s.selectPhotoErrorPrefix, trackBusy: true);
                if (ok) await _refreshGallery(includeRemoteStatus: false);
              },
              child: Text(_s.showOnFrameBtn),
            ),
          ],
        ),
      );
    } catch (e) {
      _showToast('$e', error: true);
    }
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131721),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: child,
    );
  }

  Widget _buildCompactConnectionBanner(bool ready, GalleryData? g) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ready
                    ? Icons.check_circle
                    : (_unauthorized ? Icons.lock_outline : Icons.error_outline),
                color: ready
                    ? Colors.greenAccent
                    : (_unauthorized ? Colors.amber : Colors.redAccent),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ready
                      ? (g!.staConnected
                            ? _s.onlineStatus(g.staSsid, g.staIp)
                            : _s.apStatus(g.apSsid))
                      : (_errorMsg ?? _s.checkingConn),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              TextButton(
                onPressed: _editHostDialog,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(_api.host, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
          if (!ready) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _scanQr,
                    icon: const Icon(Icons.qr_code_scanner, size: 18),
                    label: Text(_s.scanQrBtn),
                  ),
                ),
                const SizedBox(width: 8),
                if (_unauthorized && _tabIndex != 2)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _tabIndex = 2),
                    icon: const Icon(Icons.pin_outlined, size: 18),
                    label: const Text('PIN'),
                  ),
                if (_unauthorized && _tabIndex != 2) const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _refreshGallery(showToastOnError: true),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(_s.retryBtn),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStudioTab(bool ready, GalleryData? g) {
    return RefreshIndicator(
      notificationPredicate: _studioScrollLocked
          ? (_) => false
          : defaultScrollNotificationPredicate,
      onRefresh: () => _refreshGallery(showToastOnError: true),
      child: ListView(
        physics: _studioScrollLocked
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [
          if (!ready) ...[
            _buildCompactConnectionBanner(ready, g),
            const SizedBox(height: 12),
          ],
          StoryEditorCard(
            s: _s,
            canUpload: ready,
            canSendRemote: _telegram.isConfigured,
            uploading: _uploading,
            sendingRemote: _sendingRemote,
            onUpload: _uploadMediaToFrame,
            onSendRemote: _sendMediaOverInternet,
            onToast: _showToast,
            onScrollLockChanged: (locked) {
              if (_studioScrollLocked != locked && mounted) {
                setState(() => _studioScrollLocked = locked);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGalleryTab(bool ready, GalleryData? g) {
    final usedKB = g != null ? (g.used / 1024).round() : 0;
    final totalKB = g != null ? (g.total / 1024).round() : 1;
    final freeKB = max(0, totalKB - usedKB);
    final estSlots = (freeKB / 28).floor();
    final pct = g != null && g.total > 0
        ? (g.used / g.total).clamp(0.0, 1.0)
        : 0.0;

    return RefreshIndicator(
      onRefresh: () => _refreshGallery(showToastOnError: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [
          if (!ready) ...[
            _buildCompactConnectionBanner(ready, g),
            const SizedBox(height: 12),
          ],
          if (g == null && _loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (g != null) ...[
            Opacity(
              opacity: ready ? 1.0 : 0.55,
              child: AbsorbPointer(
                absorbing: !ready || _busy,
                child: _buildCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.wb_sunny_outlined,
                            size: 18,
                            color: Colors.amber,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${_s.brightnessLabel}: ${_brightness.round()}%',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          ...[25, 60, 100].map((preset) {
                            final isCur =
                                (_brightness.round() - preset).abs() <= 2;
                            return Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () async {
                                  setState(
                                    () => _brightness = preset.toDouble(),
                                  );
                                  await _guard(
                                    () =>
                                        _api.setBrightness(preset, save: true),
                                    errorPrefix: _s.saveBrightnessErrorPrefix,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isCur
                                        ? const Color(
                                            0xFF00C2FF,
                                          ).withValues(alpha: 0.18)
                                        : Colors.white.withValues(alpha: 0.04),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isCur
                                          ? const Color(0xFF00C2FF)
                                          : Colors.white12,
                                    ),
                                  ),
                                  child: Text(
                                    '$preset%',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isCur
                                          ? const Color(0xFF00C2FF)
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                      Slider(
                        value: _brightness.clamp(10, 100),
                        min: 10,
                        max: 100,
                        onChanged: (v) {
                          setState(() => _brightness = v);
                          if (_brightThrottle?.isActive ?? false) return;
                          _brightThrottle = Timer(
                            const Duration(milliseconds: 100),
                            () {},
                          );
                          _api
                              .setBrightness(v.round(), save: false)
                              .catchError((Object err) {
                                if (err is FrameUnauthorizedException) {
                                  _applyUnauthorizedState(err.message);
                                }
                              });
                        },
                        onChangeEnd: (v) async {
                          await _guard(
                            () => _api.setBrightness(v.round(), save: true),
                            errorPrefix: _s.saveBrightnessErrorPrefix,
                          );
                        },
                      ),
                      const Divider(color: Colors.white10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: (!g.slideshow && g.items.length < 2)
                                  ? null
                                  : () async {
                                      var ok = false;
                                      await _guard(
                                        () async {
                                          await _api.setSlideshow(
                                            state: !g.slideshow,
                                            sec: g.slideSec,
                                            random: g.slideRandom,
                                          );
                                          ok = true;
                                        },
                                        errorPrefix: _s.slideshowErrorPrefix,
                                        trackBusy: true,
                                      );
                                      if (ok) {
                                        await _refreshGallery(
                                          includeRemoteStatus: false,
                                        );
                                      }
                                    },
                              icon: Icon(
                                g.slideshow ? Icons.stop : Icons.play_arrow,
                              ),
                              label: Text(
                                g.slideshow
                                    ? _s.slideshowStop
                                    : _s.slideshowStart,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DropdownButton<int>(
                            value: [3, 5, 10, 30, 60, 300].contains(g.slideSec)
                                ? g.slideSec
                                : 5,
                            dropdownColor: const Color(0xFF131721),
                            items: const [
                              DropdownMenuItem(value: 3, child: Text('3s')),
                              DropdownMenuItem(value: 5, child: Text('5s')),
                              DropdownMenuItem(value: 10, child: Text('10s')),
                              DropdownMenuItem(value: 30, child: Text('30s')),
                              DropdownMenuItem(value: 60, child: Text('1m')),
                              DropdownMenuItem(value: 300, child: Text('5m')),
                            ],
                            onChanged: (v) async {
                              if (v == null) return;
                              var ok = false;
                              await _guard(
                                () async {
                                  await _api.setSlideshow(sec: v);
                                  ok = true;
                                },
                                errorPrefix: _s.slideIntervalErrorPrefix,
                                trackBusy: true,
                              );
                              if (ok) {
                                await _refreshGallery(
                                  includeRemoteStatus: false,
                                );
                              }
                            },
                          ),
                          const SizedBox(width: 4),
                          IconButton.filledTonal(
                            isSelected: g.slideRandom,
                            icon: const Icon(Icons.shuffle),
                            tooltip: _s.shuffleTip,
                            onPressed: () async {
                              var ok = false;
                              await _guard(
                                () async {
                                  await _api.setSlideshow(
                                    random: !g.slideRandom,
                                  );
                                  ok = true;
                                },
                                errorPrefix: _s.shuffleErrorPrefix,
                                trackBusy: true,
                              );
                              if (ok) {
                                await _refreshGallery(
                                  includeRemoteStatus: false,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                      if (g.items.length < 2)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _s.needTwoPhotos,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.white54,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Opacity(
              opacity: ready ? 1.0 : 0.55,
              child: AbsorbPointer(
                absorbing: !ready || _busy,
                child: _buildCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _s.galleryHeader(g.items.length),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white60,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$usedKB / $totalKB KB (~+$estSlots)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: pct,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      const SizedBox(height: 12),
                      if (g.items.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            vertical: 24,
                            horizontal: 16,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 36,
                                color: Colors.white38,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _s.emptyGalleryTitle,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _s.emptyGallerySub,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => setState(() => _tabIndex = 0),
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: Text(_s.tabStudio),
                              ),
                            ],
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                              ),
                          itemCount: g.items.length,
                          itemBuilder: (ctx, idx) {
                            final item = g.items[idx];
                            final shortCaption = item.name.replaceFirst(
                              '/photo_',
                              '',
                            );
                            return GestureDetector(
                              onTap: () async {
                                var ok = false;
                                await _guard(
                                  () async {
                                    await _api.selectPhoto(item.name);
                                    ok = true;
                                  },
                                  errorPrefix: _s.selectPhotoErrorPrefix,
                                  trackBusy: true,
                                );
                                if (ok) {
                                  await _refreshGallery(
                                    includeRemoteStatus: false,
                                  );
                                }
                              },
                              onLongPress: () => _inspectPhotoDialog(item),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: item.active
                                        ? const Color(0xFF00C2FF)
                                        : Colors.white12,
                                    width: item.active ? 2.5 : 1,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    _SerialPhotoThumb(
                                      key: ValueKey(
                                        '${item.name}:${item.size}',
                                      ),
                                      api: _api,
                                      name: item.name,
                                      size: item.size,
                                    ),
                                    if (item.anim)
                                      Positioned(
                                        bottom: 20,
                                        right: 4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF00C2FF),
                                            borderRadius: BorderRadius.circular(
                                              5,
                                            ),
                                          ),
                                          child: const Text(
                                            'GIF',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.black,
                                            ),
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        color: Colors.black54,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                          horizontal: 4,
                                        ),
                                        child: Text(
                                          shortCaption,
                                          textAlign: TextAlign.center,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 4,
                                      left: 4,
                                      child: GestureDetector(
                                        onTap: () => _inspectPhotoDialog(item),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: const BoxDecoration(
                                            color: Colors.black54,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.zoom_in,
                                            size: 13,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 4,
                                      right: 4,
                                      child: GestureDetector(
                                        onTap: () =>
                                            _confirmAndDeletePhoto(item),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: const BoxDecoration(
                                            color: Colors.black54,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.close,
                                            size: 14,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeviceTab(bool ready, GalleryData? g) {
    return RefreshIndicator(
      onRefresh: () => _refreshGallery(showToastOnError: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [
          // 1. Connection & Address Card
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _s.connSectionTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white60,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      ready
                          ? Icons.check_circle
                          : (_unauthorized
                                ? Icons.lock_outline
                                : Icons.error_outline),
                      color: ready
                          ? Colors.greenAccent
                          : (_unauthorized ? Colors.amber : Colors.redAccent),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ready
                                ? (g!.staConnected
                                      ? _s.onlineStatus(g.staSsid, g.staIp)
                                      : _s.apStatus(g.apSsid))
                                : (_errorMsg ?? _s.checkingConn),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            'Host: ${_api.host}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: _editHostDialog,
                      child: Text(_s.changeHostBtn),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. Remote Internet Relay (Telegram Bot) Card — Works from ANYWHERE!
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _s.remoteCloudTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF00C2FF),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _s.remoteCloudGuide,
                  style: const TextStyle(fontSize: 11.5, color: Colors.white60),
                ),
                if (_remoteFrameStatusText.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    _s.frameRemoteStatusLine(_remoteFrameStatusText),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.greenAccent,
                    ),
                  ),
                ],
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _s.remoteEnableToggle,
                    style: const TextStyle(fontSize: 13),
                  ),
                  value: _remoteEnabled,
                  onChanged: (v) => setState(() => _remoteEnabled = v),
                ),
                TextField(
                  controller: _tgTokenCtrl,
                  obscureText: _obscureTgToken,
                  decoration: InputDecoration(
                    labelText: _s.botTokenLabel,
                    hintText: '123456789:AAH...',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureTgToken
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          setState(() => _obscureTgToken = !_obscureTgToken),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _tgChatIdCtrl,
                        keyboardType: TextInputType.text,
                        decoration: InputDecoration(
                          labelText: _s.chatIdLabel,
                          hintText: _s.chatIdHint,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: _detectingChat ? null : _detectTelegramChatId,
                      child: _detectingChat
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _s.detectChatIdBtn,
                              style: const TextStyle(fontSize: 12),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _savingRemote
                          ? null
                          : _saveRemoteRelaySettings,
                      icon: _savingRemote
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(Icons.cloud_done_outlined, size: 18),
                      label: Text(_s.syncRemoteToFrameBtn),
                    ),
                    if (ready)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _guard(
                            () => _api.triggerRemoteCheckNow(),
                            errorPrefix: _s.remoteCheckErrorPrefix,
                          );
                          await Future<void>.delayed(
                            const Duration(seconds: 2),
                          );
                          await _refreshGallery();
                        },
                        icon: const Icon(Icons.sync, size: 18),
                        label: Text(_s.checkRemoteNowBtn),
                      ),
                  ],
                ),
                const Divider(color: Colors.white10, height: 22),
                Text(
                  _s.stickyThemeLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    (StickyNoteTheme.warmYellow, _s.stickyThemeYellow),
                    (StickyNoteTheme.sakuraPink, _s.stickyThemePink),
                    (StickyNoteTheme.skyBlue, _s.stickyThemeBlue),
                    (StickyNoteTheme.midnightNeon, _s.stickyThemeDark),
                  ].map((entry) {
                    return ChoiceChip(
                      label: Text(entry.$2, style: const TextStyle(fontSize: 11.5)),
                      selected: _stickyTheme == entry.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) =>
                          setState(() => _stickyTheme = entry.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _quickNoteCtrl,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: _s.quickNoteHint,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (ready)
                      OutlinedButton.icon(
                        onPressed: _sendingQuickNote
                            ? null
                            : () => _sendStickyNoteCard(viaCloud: false),
                        icon: const Icon(Icons.bolt, size: 17),
                        label: Text(_s.sendNoteLanBtn),
                      ),
                    FilledButton.tonalIcon(
                      onPressed: _sendingQuickNote
                          ? null
                          : () => _sendStickyNoteCard(viaCloud: true),
                      icon: _sendingQuickNote
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_upload_outlined, size: 17),
                      label: Text(_s.sendNoteCloudBtn),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          DeviceSettingsCard(
            s: _s,
            gallery: g,
            ready: ready,
            busy: _busy,
            rotation: _frameRotation,
            clockOverlay: _clockOverlay,
            nightMode: _nightMode,
            nightStartMin: _nightStartMin,
            nightEndMin: _nightEndMin,
            nightBright: _nightBright,
            pwrSwitch: _pwrSwitch,
            savingSettings: _savingDisplaySettings,
            otaUploading: _otaUploading,
            otaProgress: _otaProgress,
            onRotationSelected: (deg) {
              setState(() => _frameRotation = deg);
              _saveDisplayAndNight(rotation: deg, showToastOnSuccess: false);
            },
            onClockOverlayChanged: (val) {
              setState(() => _clockOverlay = val);
              _saveDisplayAndNight(clockOverlay: val, showToastOnSuccess: false);
            },
            onNightModeChanged: (val) {
              setState(() => _nightMode = val);
              _saveDisplayAndNight(nightMode: val, showToastOnSuccess: false);
            },
            onNightStartChanged: (m) => setState(() => _nightStartMin = m),
            onNightEndChanged: (m) => setState(() => _nightEndMin = m),
            onNightBrightChanged: (b) => setState(() => _nightBright = b),
            onPwrSwitchChanged: _handleTogglePwrSwitch,
            onSaveDisplayNight: () => _saveDisplayAndNight(),
            onPickAndUploadOta: _handlePickAndUploadOta,
          ),

          const SizedBox(height: 12),

          // 3. QR & Manual PIN Pairing Card
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _s.pairSectionTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white60,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _s.pairHint,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _scanQr,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(_s.scanQrBtn),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _pinCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: InputDecoration(
                          labelText: _s.pinInputHint,
                          counterText: '',
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _pairingPin ? null : _submitManualPin,
                      icon: _pairingPin
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.vpn_key_outlined, size: 18),
                      label: Text(_s.verifyPinBtn),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 4. Remote Frame QR Display Controls (/api/qr)
          Opacity(
            opacity: ready ? 1.0 : 0.5,
            child: AbsorbPointer(
              absorbing: !ready || _busy,
              child: _buildCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _s.remoteQrTitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _guard(
                            () => _api.triggerFrameQr('app'),
                            errorPrefix: _s.openQrErrorPrefix,
                          ),
                          icon: const Icon(Icons.qr_code_2, size: 18),
                          label: Text(_s.showAppQr),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _guard(
                            () => _api.triggerFrameQr('off'),
                            errorPrefix: _s.closeQrErrorPrefix,
                          ),
                          icon: const Icon(Icons.close, size: 18),
                          label: Text(_s.hideQr),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 5. Inline Home Wi-Fi (STA + mDNS) Card
          Opacity(
            opacity: ready ? 1.0 : 0.5,
            child: AbsorbPointer(
              absorbing: !ready || _busy,
              child: _buildCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _s.homeWifiTitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: (_scanningWifi || _savingWifi)
                            ? null
                            : () async {
                                setState(() => _scanningWifi = true);
                                final list = await _guard(
                                  () => _api.scanWifi(),
                                  errorPrefix: _s.scanWifiErrorPrefix,
                                );
                                if (mounted) {
                                  setState(() {
                                    _scanningWifi = false;
                                    if (list != null) _scannedWifi = list;
                                  });
                                }
                              },
                        icon: _scanningWifi
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.wifi_find, size: 18),
                        label: Text(_s.scanWifiBtn),
                      ),
                    ),
                    if (_scannedWifi.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        dropdownColor: const Color(0xFF131721),
                        decoration: InputDecoration(
                          labelText: _s.selectScannedWifi,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                        items: _scannedWifi
                            .map(
                              (e) => DropdownMenuItem<String>(
                                value: e['ssid'].toString(),
                                child: Text('${e['ssid']} (${e['rssi']} dBm)'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) _wifiSsidCtrl.text = v;
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _wifiSsidCtrl,
                      decoration: InputDecoration(
                        labelText: _s.ssidLabel,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _wifiPassCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: _s.passLabel,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _savingWifi
                                ? null
                                : () async {
                                    final ssid = _wifiSsidCtrl.text.trim();
                                    if (ssid.isEmpty) {
                                      _showToast(
                                        _s.enterWifiSsidToast,
                                        error: true,
                                      );
                                      return;
                                    }
                                    setState(() => _savingWifi = true);
                                    var savedOk = false;
                                    await _guard(() async {
                                      await _api.saveWifi(
                                        ssid,
                                        _wifiPassCtrl.text,
                                      );
                                      savedOk = true;
                                    }, errorPrefix: _s.saveWifiErrorPrefix);
                                    if (mounted) {
                                      setState(() => _savingWifi = false);
                                    }
                                    if (savedOk) {
                                      await _wifi.unbindAp();
                                      _showToast(_s.connectingHomeWifiToast);
                                      Future<void>.delayed(
                                        const Duration(seconds: 9),
                                        _refreshGallery,
                                      );
                                    }
                                  },
                            icon: const Icon(Icons.save_outlined, size: 18),
                            label: Text(_s.saveConnectBtn),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                          ),
                          onPressed: _savingWifi
                              ? null
                              : () async {
                                  setState(() => _savingWifi = true);
                                  var ok = false;
                                  await _guard(() async {
                                    await _api.clearWifi();
                                    ok = true;
                                  }, errorPrefix: _s.clearWifiErrorPrefix);
                                  if (mounted) {
                                    setState(() => _savingWifi = false);
                                  }
                                  if (ok) {
                                    _wifiSsidCtrl.clear();
                                    _wifiPassCtrl.clear();
                                    _showToast(_s.clearedHomeWifiToast);
                                    await _refreshGallery();
                                  }
                                },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: Text(_s.forgetWifiBtn),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = _gallery;
    final bool ready = _connected && !_unauthorized && g != null;
    final count = g?.items.length ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFF090B10),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E131F),
        titleSpacing: 12,
        title: Row(
          children: [
            const Icon(Icons.photo_library_rounded, color: Color(0xFF00C2FF)),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'PhotoFrame Studio',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => setState(() => _tabIndex = 2),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ready
                      ? Colors.greenAccent
                      : (_unauthorized ? Colors.amber : Colors.redAccent),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _toggleLanguage,
            style: TextButton.styleFrom(
              minimumSize: const Size(40, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              _s.isVi ? 'EN' : 'VI',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xFF00C2FF),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner, color: Color(0xFF00C2FF)),
            tooltip: _s.scanQrBtn,
            onPressed: _scanQr,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _refreshGallery(showToastOnError: true),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildStudioTab(ready, g),
          _buildGalleryTab(ready, g),
          _buildDeviceTab(ready, g),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0E131F),
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) {
          setState(() {
            _tabIndex = idx;
            _studioScrollLocked = false;
          });
          if (idx == 2 && _connected && !_unauthorized) {
            unawaited(_refreshRemoteStatusQuietly());
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.crop_rotate_outlined),
            selectedIcon: const Icon(Icons.crop_rotate),
            label: _s.tabStudio,
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.collections_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.collections),
            ),
            label: _s.tabGallery,
          ),
          NavigationDestination(
            icon: Icon(
              ready
                  ? Icons.wifi
                  : (_unauthorized ? Icons.lock_outline : Icons.wifi_off),
            ),
            selectedIcon: const Icon(Icons.tune),
            label: _s.tabDevice,
          ),
        ],
      ),
    );
  }
}

class _SerialPhotoThumb extends StatefulWidget {
  final FrameApiService api;
  final String name;
  final int size;

  const _SerialPhotoThumb({
    super.key,
    required this.api,
    required this.name,
    required this.size,
  });

  @override
  State<_SerialPhotoThumb> createState() => _SerialPhotoThumbState();
}

class _SerialPhotoThumbState extends State<_SerialPhotoThumb> {
  late Future<Uint8List> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.fetchPhotoThumb(widget.name, widget.size);
  }

  @override
  void didUpdateWidget(covariant _SerialPhotoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name || oldWidget.size != widget.size) {
      _future = widget.api.fetchPhotoThumb(widget.name, widget.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.hasData) {
          return Image.memory(snap.data!, fit: BoxFit.cover);
        }
        if (snap.hasError) {
          return const Center(
            child: Icon(Icons.broken_image, size: 20, color: Colors.white30),
          );
        }
        return const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }
}

class _HostEditDialog extends StatefulWidget {
  final String initialHost;
  final AppStrings s;

  const _HostEditDialog({required this.initialHost, required this.s});

  @override
  State<_HostEditDialog> createState() => _HostEditDialogState();
}

class _HostEditDialogState extends State<_HostEditDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialHost);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF131721),
      title: Text(widget.s.hostDialogTitle),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: InputDecoration(
          hintText: widget.s.hostDialogHint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (val) => Navigator.pop(context, val),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: Text(widget.s.connectBtn),
        ),
      ],
    );
  }
}
