import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/iot_device_service.dart';
import '../dialogs/ble_scanner_dialog.dart';

class IotHardwareCard extends StatelessWidget {
  final IotDeviceService iotService;
  final VoidCallback onSilencePressed;

  const IotHardwareCard({
    super.key,
    required this.iotService,
    required this.onSilencePressed,
  });

  @override
  Widget build(BuildContext context) {
    final isConnected = iotService.isConnected;
    final isScanning = iotService.isScanning;
    final isAlert = iotService.isAlertActive;

    final Color cardBorderColor = isAlert
        ? AppTheme.crimson500
        : (isConnected ? AppTheme.meshGreen500.withValues(alpha: 0.4) : AppTheme.slate200);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorderColor, width: isAlert ? 2 : 1),
        boxShadow: [
          BoxShadow(
            color: isAlert
                ? AppTheme.pink500.withValues(alpha: 0.18)
                : AppTheme.violet600.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Status Header Bar
            Container(
              color: isAlert
                  ? AppTheme.crimson50
                  : (isConnected ? const Color(0xFFF0FDF4) : const Color(0xFFFAF5FF)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left: Pendant Icon & Identity
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: isAlert
                                ? null
                                : (isConnected ? null : AppTheme.violetPinkGradient),
                            color: isAlert
                                ? AppTheme.crimson100
                                : (isConnected
                                    ? AppTheme.meshGreen100
                                    : null),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: !isConnected && !isAlert
                                ? [
                                    BoxShadow(
                                      color: AppTheme.violet600.withValues(alpha: 0.25),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Icon(
                            Icons.watch_rounded,
                            size: 22,
                            color: isAlert
                                ? AppTheme.crimson700
                                : (isConnected
                                    ? AppTheme.meshGreen700
                                    : Colors.white),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      isConnected
                                          ? "Raksha Smart Pendant"
                                          : "Raksha Smart Pendant",
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: isAlert
                                            ? AppTheme.crimson900
                                            : AppTheme.slate800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isAlert
                                            ? AppTheme.crimson500
                                            : (isConnected
                                                ? AppTheme.meshGreen500
                                                : AppTheme.violet300),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Text(
                                      isAlert
                                          ? "ALERT TRIGGERED"
                                          : (isConnected
                                              ? "PAIRED"
                                              : (isScanning
                                                  ? "SEARCHING..."
                                                  : "STANDBY")),
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.4,
                                        color: isAlert
                                            ? AppTheme.crimson700
                                            : (isConnected
                                                ? AppTheme.meshGreen700
                                                : AppTheme.violet700),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isConnected
                                    ? "BLE 5.0 Active • Discreet Acoustic Monitoring"
                                    : "Carry in pocket/keychain for 1-click silent panic",
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppTheme.slate500,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Right: Battery Indicator or Connect Action
                  if (isConnected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.meshGreen500.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.battery_charging_full_rounded,
                              size: 15, color: AppTheme.meshGreen600),
                          const SizedBox(width: 3),
                          Text(
                            "${iotService.batteryPercent}%",
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.meshGreen700,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    InkWell(
                      onTap: () => BleScannerDialog.show(context),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: AppTheme.violetPinkGradient,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.pink500.withValues(alpha: 0.28),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bluetooth_searching_rounded,
                                size: 14, color: Colors.white),
                            SizedBox(width: 5),
                            Text(
                              "Pair",
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Main Body Content
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Active Alert Alarm Banner (if siren/panic is triggered)
                  if (isAlert) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.crimson100,
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: AppTheme.crimson600, width: 1.2),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: AppTheme.crimson700, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "EMERGENCY ACTIVE",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.crimson900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                Text(
                                  iotService.triggerSourceDescription,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.crimson800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.crimson700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: onSilencePressed,
                            child: const Text(
                              "SILENCE",
                              style: TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  // 3 Safety Sensor Protections Row
                  Row(
                    children: [
                      Expanded(
                        child: _buildProtectionChip(
                          icon: Icons.touch_app_rounded,
                          label: "SOS Button",
                          status: isConnected ? "Armed" : "Standby",
                          isActive: isConnected,
                          color: AppTheme.pink600,
                          bg: const Color(0xFFFFF1F2),
                          borderColor: const Color(0xFFFECDD3),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildProtectionChip(
                          icon: Icons.mic_rounded,
                          label: "Scream Sensor",
                          status: isConnected ? "Active" : "Standby",
                          isActive: isConnected,
                          color: AppTheme.violet600,
                          bg: const Color(0xFFFAF5FF),
                          borderColor: const Color(0xFFE9D5FF),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildProtectionChip(
                          icon: Icons.campaign_rounded,
                          label: "105dB Siren",
                          status: isConnected ? "Ready" : "Standby",
                          isActive: isConnected,
                          color: AppTheme.meshGreen600,
                          bg: const Color(0xFFF0FDF4),
                          borderColor: const Color(0xFFBBF7D0),
                        ),
                      ),
                    ],
                  ),

                  // Bottom Action Buttons
                  if (isConnected) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              side: BorderSide(
                                  color: isAlert
                                      ? AppTheme.crimson600
                                      : AppTheme.slate300),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: isAlert
                                ? onSilencePressed
                                : () => iotService.triggerHardwareSiren(
                                      source: "TEST_DETERRENT",
                                      alertId: "LOCAL_TEST",
                                      ttlHops: 0,
                                    ),
                            icon: Icon(
                              isAlert
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              size: 16,
                              color: isAlert
                                  ? AppTheme.crimson700
                                  : AppTheme.slate700,
                            ),
                            label: Text(
                              isAlert ? "Silence Pendant" : "Test Siren Deterrent",
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isAlert
                                    ? AppTheme.crimson700
                                    : AppTheme.slate700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => BleScannerDialog.show(context),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.violet50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.violet200),
                            ),
                            child: const Icon(
                              Icons.settings_bluetooth_rounded,
                              size: 18,
                              color: AppTheme.violet700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProtectionChip({
    required IconData icon,
    required String label,
    required String status,
    required bool isActive,
    required Color color,
    required Color bg,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.12),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.slate800,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            status,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

