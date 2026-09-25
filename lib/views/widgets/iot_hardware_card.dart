import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/iot_device_service.dart';
import '../dialogs/ble_scanner_dialog.dart';
import '../dialogs/iot_logs_dialog.dart';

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
        : (isConnected ? AppTheme.meshGreen500.withOpacity(0.5) : AppTheme.slate200);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorderColor, width: isAlert ? 2 : 1),
        boxShadow: [
          BoxShadow(
            color: isAlert
                ? AppTheme.crimson500.withOpacity(0.12)
                : const Color.fromRGBO(15, 23, 42, 0.04),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Bar Banner
            Container(
              color: isAlert
                  ? AppTheme.crimson50
                  : (isConnected ? AppTheme.meshGreen50 : AppTheme.tacticalIndigoTint),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        // Animated Pulse Beacon
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isAlert
                                ? AppTheme.crimson600
                                : (isConnected ? AppTheme.meshGreen600 : AppTheme.warningAmber),
                            boxShadow: [
                              BoxShadow(
                                color: (isAlert
                                        ? AppTheme.crimson600
                                        : (isConnected
                                            ? AppTheme.meshGreen600
                                            : AppTheme.warningAmber))
                                    .withOpacity(0.5),
                                blurRadius: 6,
                                spreadRadius: 1.5,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      isConnected
                                          ? iotService.deviceName
                                          : "ESP32-NODE-RAKSHA",
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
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
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: isAlert
                                            ? AppTheme.crimson600
                                            : (isConnected
                                                ? AppTheme.meshGreen600
                                                : AppTheme.slate300),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      isAlert
                                          ? "ALERT"
                                          : (isConnected
                                              ? "ONLINE"
                                              : (isScanning
                                                  ? "SCANNING"
                                                  : "OFFLINE")),
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                        color: isAlert
                                            ? AppTheme.crimson700
                                            : (isConnected
                                                ? AppTheme.meshGreen700
                                                : AppTheme.slate600),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                isConnected
                                    ? "BLE 5.0 Long Range • RF Mesh Synced"
                                    : "Wearable Node • ESP-NOW Moderator Active",
                                style: const TextStyle(
                                  fontSize: 10,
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
                  Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: const [
                          Text(
                            "UART BAUD",
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.slate500,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            "115200",
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              color: AppTheme.tacticalIndigo,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.history_rounded,
                            size: 18, color: AppTheme.tacticalIndigo),
                        tooltip: "Device Logs",
                        onPressed: () => IotLogsDialog.show(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Alert Banner if trigger is active
                  if (isAlert) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.crimson100.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.crimson600, width: 1.2),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: AppTheme.crimson700, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              iotService.triggerSourceDescription,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.crimson900,
                              ),
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.crimson700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: onSilencePressed,
                            child: const Text("SILENCE",
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Diagnostics Sub-header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppTheme.tacticalIndigoTint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.developer_board_rounded,
                              color: AppTheme.tacticalIndigo,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                "Smart Pendant Diagnostics",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.slate800,
                                ),
                              ),
                              Text(
                                "Discreet Hardware Node • ESP-NOW Hop",
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.slate500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      InkWell(
                        onTap: () => BleScannerDialog.show(context),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isConnected
                                ? AppTheme.meshGreen50
                                : AppTheme.slate100,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isConnected
                                  ? AppTheme.meshGreen500
                                  : AppTheme.slate300,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isConnected
                                    ? Icons.verified_rounded
                                    : Icons.bluetooth_searching_rounded,
                                size: 12,
                                color: isConnected
                                    ? AppTheme.meshGreen700
                                    : AppTheme.slate700,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isConnected ? "PAIRED" : "SCAN BLE",
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: isConnected
                                      ? AppTheme.meshGreen700
                                      : AppTheme.slate700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Battery & Link Gauges Grid (2-column Stitch layout)
                  Row(
                    children: [
                      // Cell 1: Wearable Battery
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.slate50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.slate200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: const [
                                  Text(
                                    "WEARABLE CELL",
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.slate500,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  Icon(Icons.battery_charging_full_rounded,
                                      size: 14, color: AppTheme.meshGreen600),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    "${iotService.batteryPercent}%",
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.slate900,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    "Healthy",
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.meshGreen600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: (iotService.batteryPercent / 100.0)
                                      .clamp(0.0, 1.0),
                                  backgroundColor: AppTheme.slate200,
                                  valueColor: const AlwaysStoppedAnimation<Color>(
                                      AppTheme.meshGreen600),
                                  minHeight: 4,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                "~18.4 hrs offline run",
                                style: TextStyle(
                                    fontSize: 9, color: AppTheme.slate500),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Cell 2: Signal / RF Mesh Link
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.slate50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.slate200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: const [
                                  Text(
                                    "RF LINK / MESH",
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.slate500,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  Icon(Icons.signal_cellular_alt_rounded,
                                      size: 14, color: AppTheme.tacticalIndigo),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    isConnected ? "-58" : "--",
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.slate900,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    "dBm",
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.slate500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: isConnected ? 0.78 : 0.0,
                                  backgroundColor: AppTheme.slate200,
                                  valueColor: const AlwaysStoppedAnimation<Color>(
                                      AppTheme.tacticalIndigo),
                                  minHeight: 4,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isConnected
                                    ? "BLE 5.0 High Fidelity"
                                    : "Disconnected",
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: isConnected
                                      ? AppTheme.meshGreen700
                                      : AppTheme.slate500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Real-time Hardware Pin Monitoring Array (2x2 Grid)
                  const Text(
                    "GPIO Pin Subsystem Array",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      // GPIO 04: Panic Button
                      Expanded(
                        child: _buildPinMonitoringCard(
                          pin: "GPIO 04",
                          name: "Hardware Panic",
                          subtext: "Double-Tap Mode",
                          statusText: isAlert &&
                                  iotService.lastTriggerSource ==
                                      IotTriggerSource.button
                              ? "TRIGGERED"
                              : "ARMED",
                          statusColor: isAlert &&
                                  iotService.lastTriggerSource ==
                                      IotTriggerSource.button
                              ? AppTheme.crimson600
                              : AppTheme.meshGreen600,
                          icon: Icons.radio_button_checked_rounded,
                          iconBg: AppTheme.crimson50,
                          iconColor: AppTheme.crimson600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // GPIO 18: Acoustic Guard (Mic)
                      Expanded(
                        child: _buildPinMonitoringCard(
                          pin: "GPIO 18",
                          name: "Acoustic Guard",
                          subtext: "Scream Spike Trig",
                          statusText: isAlert &&
                                  iotService.lastTriggerSource ==
                                      IotTriggerSource.scream
                              ? "DETECTED"
                              : "LISTEN",
                          statusColor: AppTheme.tacticalIndigo,
                          icon: Icons.mic_rounded,
                          iconBg: AppTheme.tacticalIndigoTint,
                          iconColor: AppTheme.tacticalIndigo,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      // GPIO 19: Piezo Siren
                      Expanded(
                        child: _buildPinMonitoringCard(
                          pin: "GPIO 19",
                          name: "Piezo Siren",
                          subtext: "110dB Resonant",
                          statusText: isAlert ? "ACTIVE" : "STANDBY",
                          statusColor: isAlert
                              ? AppTheme.crimson600
                              : AppTheme.warningAmber,
                          icon: Icons.volume_up_rounded,
                          iconBg: AppTheme.warningAmberTint,
                          iconColor: AppTheme.warningAmber,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // I2C 21/22: SSD1306 OLED
                      Expanded(
                        child: _buildPinMonitoringCard(
                          pin: "I2C (0x3C)",
                          name: "SSD1306 OLED",
                          subtext: "128x64 Telemetry",
                          statusText: "SYNCED",
                          statusColor: AppTheme.meshGreen600,
                          icon: Icons.tv_rounded,
                          iconBg: AppTheme.meshGreen50,
                          iconColor: AppTheme.meshGreen700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Action Buttons for Interactive Testing & Hop Moderation
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                vertical: 7, horizontal: 6),
                            side: const BorderSide(
                                color: AppTheme.crimson600, width: 1.2),
                            foregroundColor: AppTheme.crimson700,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => iotService
                              .simulateHardwareTrigger(IotTriggerSource.button),
                          icon: const Icon(Icons.touch_app_rounded, size: 14),
                          label: const Text(
                            "Test Button SOS",
                            style: TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                vertical: 7, horizontal: 6),
                            side: const BorderSide(
                                color: AppTheme.warningAmber, width: 1.2),
                            foregroundColor: AppTheme.warningAmber,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => iotService
                              .simulateHardwareTrigger(IotTriggerSource.scream),
                          icon: const Icon(Icons.mic_rounded, size: 14),
                          label: const Text(
                            "Test Scream Trig",
                            style: TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.tacticalIndigo,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                vertical: 8, horizontal: 6),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => iotService.triggerHardwareSiren(
                            source: "MODERATOR_TEST",
                            alertId: "ALT_MOD_DEMO",
                            ttlHops: 3,
                          ),
                          icon: const Icon(Icons.alt_route_rounded, size: 14),
                          label: const Text(
                            "Test Moderator Hop",
                            style: TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isConnected
                                ? (isAlert
                                    ? AppTheme.crimson700
                                    : AppTheme.slate700)
                                : const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                vertical: 8, horizontal: 6),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            if (isConnected) {
                              onSilencePressed();
                            } else {
                              BleScannerDialog.show(context);
                            }
                          },
                          icon: Icon(
                            isConnected
                                ? Icons.volume_off_rounded
                                : Icons.bluetooth_searching_rounded,
                            size: 14,
                          ),
                          label: Text(
                            isConnected ? "Silence Alarm" : "Scan & Link BLE",
                            style: const TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinMonitoringCard({
    required String pin,
    required String name,
    required String subtext,
    required String statusText,
    required Color statusColor,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppTheme.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: AppTheme.slate200,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  pin,
                  style: const TextStyle(
                    fontSize: 8.5,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppTheme.slate800,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: iconColor, size: 14),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.slate800,
                      ),
                    ),
                    Text(
                      subtext,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8.5,
                        color: AppTheme.slate500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
