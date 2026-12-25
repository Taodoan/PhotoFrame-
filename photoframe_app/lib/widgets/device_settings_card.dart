import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/frame_api.dart';
import 'glossy_surface.dart';

class DeviceSettingsCard extends StatelessWidget {
  final AppStrings s;
  final GalleryData? gallery;
  final bool ready;
  final bool busy;
  final int rotation;
  final bool clockOverlay;
  final bool nightMode;
  final int nightStartMin;
  final int nightEndMin;
  final int nightBright;
  final bool pwrSwitch;
  final bool ecoMode;
  final int ecoMin;
  final bool telegramEnabled;
  final bool savingSettings;
  final bool otaUploading;
  final double otaProgress;
  final ValueChanged<int> onRotationSelected;
  final ValueChanged<bool> onClockOverlayChanged;
  final ValueChanged<bool> onNightModeChanged;
  final ValueChanged<int> onNightStartChanged;
  final ValueChanged<int> onNightEndChanged;
  final ValueChanged<int> onNightBrightChanged;
  final ValueChanged<bool> onPwrSwitchChanged;
  final ValueChanged<bool> onEcoModeChanged;
  final ValueChanged<int> onEcoMinChanged;
  final VoidCallback onCalibrateBattery;
  final VoidCallback onSaveDisplayNight;
  final VoidCallback onPickAndUploadOta;

  const DeviceSettingsCard({
    super.key,
    required this.s,
    required this.gallery,
    required this.ready,
    required this.busy,
    required this.rotation,
    required this.clockOverlay,
    required this.nightMode,
    required this.nightStartMin,
    required this.nightEndMin,
    required this.nightBright,
    required this.pwrSwitch,
    required this.ecoMode,
    required this.ecoMin,
    required this.telegramEnabled,
    required this.savingSettings,
    required this.otaUploading,
    required this.otaProgress,
    required this.onRotationSelected,
    required this.onClockOverlayChanged,
    required this.onNightModeChanged,
    required this.onNightStartChanged,
    required this.onNightEndChanged,
    required this.onNightBrightChanged,
    required this.onPwrSwitchChanged,
    required this.onEcoModeChanged,
    required this.onEcoMinChanged,
    required this.onCalibrateBattery,
    required this.onSaveDisplayNight,
    required this.onPickAndUploadOta,
  });

  static String _formatMin(int mins) {
    final m = mins.clamp(0, 1439);
    final hh = (m ~/ 60).toString().padLeft(2, '0');
    final mm = (m % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _pickTime(
    BuildContext context,
    int currentMin,
    ValueChanged<int> onChanged,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (currentMin ~/ 60) % 24,
        minute: currentMin % 60,
      ),
    );
    if (picked != null) {
      onChanged(picked.hour * 60 + picked.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fwVer = gallery?.fwVersion ?? '2.5.1';
    final ntpSynced = gallery?.ntpSynced ?? false;
    final timeStr = gallery?.timeStr ?? '';
    final nightActive = gallery?.nightActive ?? false;
    final batConnected = gallery?.batConnected ?? false;
    final batPct = gallery?.batPct ?? 0;
    final batMv = gallery?.batMv ?? 0;
    final pwrPinLow = gallery?.pwrPinLow ?? false;
    final disabled = !ready || busy || savingSettings || otaUploading;

    return GlossyCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Display Rotation, NTP Night Mode & Corner Clock
          Text(
            s.displayAndNightTitle,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white60,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.ntpStatusText(ntpSynced, timeStr, nightActive),
            style: TextStyle(
              fontSize: 11.5,
              color: ntpSynced ? const Color(0xFF7CE7FF) : Colors.white54,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            s.rotationLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
          const SizedBox(height: 8),
          Row(
            children: [0, 90, 180, 270].map((deg) {
              final selected = rotation == deg;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: deg == 270 ? 0 : 8),
                  child: _RotationOptionCard(
                    key: ValueKey('rot_$deg'),
                    deg: deg,
                    selected: selected,
                    disabled: disabled,
                    onTap: () => onRotationSelected(deg),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.cornerClockToggle,
              style: const TextStyle(fontSize: 13),
            ),
            value: clockOverlay,
            onChanged: disabled ? null : onClockOverlayChanged,
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.nightModeToggle,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            value: nightMode,
            onChanged: disabled ? null : onNightModeChanged,
          ),
          if (nightMode) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: disabled
                        ? null
                        : () => _pickTime(
                            context,
                            nightStartMin,
                            onNightStartChanged,
                          ),
                    icon: const Icon(Icons.bedtime_outlined, size: 17),
                    label: Text(
                      '${s.nightStartLabel}: ${_formatMin(nightStartMin)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: disabled
                        ? null
                        : () => _pickTime(
                            context,
                            nightEndMin,
                            onNightEndChanged,
                          ),
                    icon: const Icon(Icons.wb_sunny_outlined, size: 17),
                    label: Text(
                      '${s.nightEndLabel}: ${_formatMin(nightEndMin)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${s.nightBrightLabel}: $nightBright%',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
            Slider(
              value: nightBright.toDouble().clamp(0, 30),
              min: 0,
              max: 30,
              divisions: 6,
              onChanged: disabled ? null : (v) => onNightBrightChanged(v.round()),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: disabled ? null : onSaveDisplayNight,
                icon: savingSettings
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(s.saveDisplaySettingsBtn),
              ),
            ),
          ],

          const Divider(color: Colors.white12, height: 24),

          // 1.5 Keychain Battery (GPIO 1) & Deep-Sleep Slide Switch (GPIO 3)
          Text(
            s.keychainPowerTitle,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white60,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: batConnected
                    ? (batPct >= 25
                          ? Colors.greenAccent.withValues(alpha: 0.35)
                          : Colors.amber.withValues(alpha: 0.45))
                    : Colors.white12,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  batConnected
                      ? (batPct >= 80
                            ? Icons.battery_full_rounded
                            : (batPct >= 30
                                  ? Icons.battery_5_bar_rounded
                                  : Icons.battery_alert_rounded))
                      : Icons.battery_unknown_rounded,
                  size: 19,
                  color: batConnected
                      ? (batPct >= 25 ? Colors.greenAccent : Colors.amber)
                      : Colors.white54,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.batteryStatusText(batConnected, batPct, batMv),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: batConnected ? Colors.white : Colors.white70,
                    ),
                  ),
                ),
                if (ready && batConnected)
                  OutlinedButton.icon(
                    onPressed: disabled ? null : onCalibrateBattery,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                    icon: const Icon(Icons.tune, size: 15),
                    label: Text(
                      s.batCalibBtn,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ),
          if (batConnected && batPct <= 15) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.55),
                ),
              ),
              child: Text(
                s.lowBatteryBanner(batPct, (batMv / 1000.0).toStringAsFixed(2)),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.redAccent,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.pwrSwitchToggleTitle,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              s.pwrSwitchSubText(pwrPinLow, pwrSwitch),
              style: TextStyle(
                fontSize: 11.5,
                color: pwrPinLow ? Colors.greenAccent : Colors.white54,
              ),
            ),
            value: pwrSwitch,
            onChanged: disabled ? null : onPwrSwitchChanged,
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.ecoModeTitle,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              s.ecoModeSub(ecoMin, telegramEnabled),
              style: const TextStyle(fontSize: 11.5, color: Colors.white54),
            ),
            value: ecoMode,
            onChanged: disabled ? null : onEcoModeChanged,
          ),
          if (ecoMode) ...[
            const SizedBox(height: 2),
            Row(
              children: [
                Text(
                  '${s.ecoTimeoutLabel}:',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [3, 5, 10, 15].map((mins) {
                      return ChoiceChip(
                        label: Text(
                          s.ecoMinutesOpt(mins),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: ecoMin == mins,
                        visualDensity: VisualDensity.compact,
                        onSelected: disabled ? null : (_) => onEcoMinChanged(mins),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ],

          const Divider(color: Colors.white12, height: 24),

          // 2. Wi-Fi OTA Firmware Update
          Row(
            children: [
              Expanded(
                child: Text(
                  s.otaSectionTitle,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white60,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF00C2FF).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF00C2FF).withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  'v$fwVer',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF7CE7FF),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            s.otaHint,
            style: const TextStyle(fontSize: 11.5, color: Colors.white54),
          ),
          const SizedBox(height: 10),
          if (otaUploading) ...[
            Text(
              s.otaUploadingPct((otaProgress * 100).round().clamp(0, 100)),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF7CE7FF),
              ),
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: otaProgress.clamp(0.0, 1.0),
              minHeight: 7,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 10),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: (!ready || busy || otaUploading)
                  ? null
                  : onPickAndUploadOta,
              icon: const Icon(Icons.system_update_alt, size: 18),
              label: Text(s.pickOtaBtn),
            ),
          ),
        ],
      ),
    );
  }
}

class _RotationOptionCard extends StatelessWidget {
  final int deg;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  const _RotationOptionCard({
    super.key,
    required this.deg,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = const Color(0xFF00C2FF);
    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: disabled ? null : onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: selected
                    ? [
                        accent.withValues(alpha: 0.24),
                        accent.withValues(alpha: 0.10),
                      ]
                    : [
                        const Color(0xFF1B2335),
                        const Color(0xFF121723),
                      ],
              ),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? accent : Colors.white.withValues(alpha: 0.13),
                width: selected ? 1.8 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
                if (selected)
                  BoxShadow(
                    color: accent.withValues(alpha: 0.32),
                    blurRadius: 14,
                    offset: const Offset(0, 2),
                  ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 38,
                  height: 38,
                  child: CustomPaint(
                    painter: _RotationFramePainter(
                      deg: deg,
                      selected: selected,
                      accent: accent,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$deg°',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? const Color(0xFF7CE7FF) : Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RotationFramePainter extends CustomPainter {
  final int deg;
  final bool selected;
  final Color accent;

  const _RotationFramePainter({
    required this.deg,
    required this.selected,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final boxSize = size.shortestSide * 0.62;
    final rect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: boxSize,
      height: boxSize,
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(5));

    // Inner square frame body rotated visually to show the top edge clearly.
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(deg * math.pi / 180.0);
    canvas.translate(-cx, -cy);

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = selected
            ? accent.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.04),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = selected ? accent : Colors.white38
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 1.8 : 1.3,
    );

    // Bold top-edge indicator bar so user immediately sees which side is "UP".
    final barPaint = Paint()
      ..color = selected ? const Color(0xFF7CE7FF) : Colors.white70
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.2;
    canvas.drawLine(
      Offset(rect.left + 4, rect.top + 3.5),
      Offset(rect.right - 4, rect.top + 3.5),
      barPaint,
    );

    // Small upward triangle chevron pointing to the top edge inside the frame.
    final triPath = Path()
      ..moveTo(cx, rect.top + 7.5)
      ..lineTo(cx - 3.5, rect.top + 12.5)
      ..lineTo(cx + 3.5, rect.top + 12.5)
      ..close();
    canvas.drawPath(
      triPath,
      Paint()..color = selected ? const Color(0xFF7CE7FF) : Colors.white60,
    );
    canvas.restore();

    // Subtle curved directional rotation arrow outside/around the frame.
    if (deg > 0) {
      final arrowColor = selected ? const Color(0xFF7CE7FF) : Colors.white54;
      final radius = size.shortestSide * 0.45;
      final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
      const startAngle = -math.pi / 2;
      final sweepAngle = deg * math.pi / 180.0;
      canvas.drawArc(
        arcRect,
        startAngle,
        sweepAngle,
        false,
        Paint()
          ..color = arrowColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );

      final endAngle = startAngle + sweepAngle;
      final tip = Offset(
        cx + radius * math.cos(endAngle),
        cy + radius * math.sin(endAngle),
      );
      // Tangent direction for clockwise arc.
      final tx = -math.sin(endAngle);
      final ty = math.cos(endAngle);
      final nx = -ty;
      final ny = tx;
      final head = Path()
        ..moveTo(tip.dx + tx * 2.5, tip.dy + ty * 2.5)
        ..lineTo(tip.dx - tx * 3.0 + nx * 2.8, tip.dy - ty * 3.0 + ny * 2.8)
        ..lineTo(tip.dx - tx * 3.0 - nx * 2.8, tip.dy - ty * 3.0 - ny * 2.8)
        ..close();
      canvas.drawPath(head, Paint()..color = arrowColor);
    }
  }

  @override
  bool shouldRepaint(covariant _RotationFramePainter oldDelegate) {
    return oldDelegate.deg != deg ||
        oldDelegate.selected != selected ||
        oldDelegate.accent != accent;
  }
}
