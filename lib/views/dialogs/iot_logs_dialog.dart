import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/iot_device_service.dart';

class IotLogsDialog extends StatelessWidget {
  const IotLogsDialog({super.key});

  static void show(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const IotLogsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final iotService = IotDeviceService();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        color: Colors.white,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: AppTheme.slate900,
              ),
              child: Row(
                children: [
                  const Icon(Icons.terminal_rounded, color: AppTheme.meshGreen500, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      "IoT Telemetry & Serial Packet Log",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Log Console Body
            Container(
              width: double.infinity,
              height: 280,
              color: const Color(0xFF0F172A),
              padding: const EdgeInsets.all(12),
              child: iotService.eventLogs.isEmpty
                  ? const Center(
                      child: Text(
                        "No hardware event packets logged yet.\nReady for UART telemetry stream.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: iotService.eventLogs.length,
                      itemBuilder: (context, idx) {
                        final log = iotService.eventLogs[idx];
                        Color logColor = const Color(0xFFE2E8F0);
                        if (log.contains("SOS") || log.contains("ALERT")) {
                          logColor = const Color(0xFFF87171);
                        } else if (log.contains("OK") || log.contains("LINKED")) {
                          logColor = const Color(0xFF4ADE80);
                        } else if (log.contains("HOP") || log.contains("MODERATOR")) {
                          logColor = const Color(0xFF818CF8);
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.5),
                          child: Text(
                            log,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: logColor,
                              height: 1.3,
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppTheme.slate100,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Baud: 115200 • ESP32 UART",
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: AppTheme.slate500,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text("CLOSE", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
