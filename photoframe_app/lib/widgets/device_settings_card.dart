import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/frame_api.dart';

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
    final fwVer = gallery?.fwVersion ?? '2.3.0';
    final ntpSynced = gallery?.ntpSynced ?? false;
    final timeStr = gallery?.timeStr ?? '';
    final nightActive = gallery?.nightActive ?? false;
    final batConnected = gallery?.batConnected ?? false;
    final batPct = gallery?.batPct ?? 0;
    final batMv = gallery?.batMv ?? 0;
    final pwrPinLow = gallery?.pwrPinLow ?? false;
    final disabled = !ready || busy || savingSettings || otaUploading;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131721),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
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
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [0, 90, 180, 270].map((deg) {
              return ChoiceChip(
                label: Text('$deg°', style: const TextStyle(fontSize: 12)),
                selected: rotation == deg,
                visualDensity: VisualDensity.compact,
                onSelected: disabled ? null : (_) => onRotationSelected(deg),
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
              ],
            ),
          ),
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
