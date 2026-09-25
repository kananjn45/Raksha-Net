import 'package:flutter/material.dart';
import '../../services/iot_device_service.dart';
import '../dialogs/iot_logs_dialog.dart';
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

    Color cardBorderColor = Colors.grey[300]!;
    Color headerBg = Colors.blueGrey[50]!;
    if (isAlert) {
      cardBorderColor = Colors.red[400]!;
      headerBg = Colors.red[50]!;
    } else if (isConnected) {
      cardBorderColor = Colors.green[300]!;
      headerBg = Colors.green[50]!;
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cardBorderColor, width: isAlert ? 2 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Title & Connection Status Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.memory,
                      color: isAlert ? Colors.red[700] : (isConnected ? Colors.green[700] : Colors.grey[700]),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      "🛡️ Raksha IoT Hardware Node",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () => BleScannerDialog.show(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isAlert
                          ? Colors.red[700]
                          : (isConnected
                              ? Colors.green[700]
                              : (isScanning ? Colors.blue[700] : Colors.orange[800])),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isScanning)
                          const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white),
                            ),
                          ),
                        Text(
                          isAlert
                              ? "🚨 ALERT ACTIVE"
                              : (isConnected
                                  ? "LINKED (BLE)"
                                  : (isScanning ? "SCANNING..." : "DISCONNECTED")),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Hardware Device Details & Battery
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: headerBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isConnected
                          ? "${iotService.deviceName} • BLE Linked"
                          : "ESP32 Wearable Node • BLE 2.4GHz",
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey[800],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.battery_std, size: 14, color: Colors.green),
                      Text(
                        "${iotService.batteryPercent}%",
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => IotLogsDialog.show(context),
                        child: const Icon(Icons.history, size: 16, color: Colors.indigo),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Status State Alert Banner
            if (isAlert)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.red[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red[400]!),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, color: Colors.red, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        iotService.triggerSourceDescription,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red[700],
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onSilencePressed,
                      child: const Text("SILENCE", style: TextStyle(fontSize: 10)),
                    ),
                  ],
                ),
              )
            else if (!isConnected)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.amber[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber[300]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bluetooth_searching, color: Colors.amber[900], size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "ESP32 not linked yet. Tap 'Scan & Link BLE' to connect.",
                        style: TextStyle(fontSize: 11, color: Colors.amber[900], fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  "Status: ${iotService.triggerSourceDescription}",
                  style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                ),
              ),

            // Hardware Pinout Chips
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _buildSensorChip("🔘 SOS Button", "GPIO 4", isAlert && iotService.lastTriggerSource == IotTriggerSource.button),
                _buildSensorChip("🎙️ Scream Sensor", "GPIO 18", isAlert && iotService.lastTriggerSource == IotTriggerSource.scream),
                _buildSensorChip("📢 Siren Buzzer", "GPIO 19", isAlert),
                _buildSensorChip("📺 SSD1306 OLED", "I2C 21/22", false),
              ],
            ),
            const SizedBox(height: 10),

            // Interactive Controls for Testing & Demonstration
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      side: BorderSide(color: Colors.red[700]!),
                      foregroundColor: Colors.red[700],
                    ),
                    onPressed: () => iotService.simulateHardwareTrigger(IotTriggerSource.button),
                    icon: const Icon(Icons.touch_app, size: 14),
                    label: const Text("Test Button SOS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      side: BorderSide(color: Colors.amber[800]!),
                      foregroundColor: Colors.amber[900],
                    ),
                    onPressed: () => iotService.simulateHardwareTrigger(IotTriggerSource.scream),
                    icon: const Icon(Icons.mic, size: 14),
                    label: const Text("Test Scream Sensor", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.indigo[700],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    ),
                    onPressed: () => iotService.triggerHardwareSiren(
                      source: "MODERATOR_TEST",
                      alertId: "ALT_MOD_DEMO",
                      ttlHops: 3,
                    ),
                    icon: const Icon(Icons.alt_route, size: 14),
                    label: const Text("Test Moderator Hop", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isConnected ? Colors.grey[700] : Colors.blue[700],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    ),
                    onPressed: () {
                      if (isConnected) {
                        onSilencePressed();
                      } else {
                        BleScannerDialog.show(context);
                      }
                    },
                    icon: Icon(isConnected ? Icons.volume_off : Icons.bluetooth_searching, size: 14),
                    label: Text(
                      isConnected ? "Silence Hardware" : "Scan & Link BLE",
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSensorChip(String label, String pin, bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: isActive ? Colors.red[100] : Colors.grey[100],
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isActive ? Colors.red : Colors.grey[300]!,
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: Text(
        "$label ($pin)",
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
          color: isActive ? Colors.red[900] : Colors.black87,
        ),
      ),
    );
  }
}
