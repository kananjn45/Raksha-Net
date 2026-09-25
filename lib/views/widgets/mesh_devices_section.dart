import 'package:flutter/material.dart';
import 'package:flutter_nearby_connections/flutter_nearby_connections.dart';
import '../../core/theme/app_theme.dart';

class MeshDevicesSection extends StatelessWidget {
  final List<Device> devices;
  final Function(Device device) onDeviceAction;

  const MeshDevicesSection({
    super.key,
    required this.devices,
    required this.onDeviceAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: [
          BoxShadow(
            color: AppTheme.violet600.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.devices_rounded, size: 18, color: AppTheme.slate700),
                  const SizedBox(width: 8),
                  const Text(
                    "Discovered Mesh Devices",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.violet50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.violet200),
                    ),
                    child: Text(
                      "${devices.length} Active",
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.violet700,
                      ),
                    ),
                  ),
                ],
              ),
              // Radar Ping Dot with Pink Glow
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.pink500,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.pink500.withOpacity(0.55),
                      blurRadius: 6,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Device List or Empty State
          if (devices.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF5FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE9D5FF)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.violet600.withOpacity(0.12),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.wifi_tethering_rounded,
                        color: AppTheme.violet600, size: 24),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Listening for nearby offline mesh peers...",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    "Ensure other smartphones have Bluetooth & Location ON.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.slate500, fontSize: 10.5),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: devices.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final device = devices[index];
                final isConnected = device.state == SessionState.connected;
                final isConnecting = device.state == SessionState.connecting;

                final String badgeText = isConnected
                    ? "Mesh Linked"
                    : (isConnecting ? "Connecting" : "Relay Ready");

                final Color nodeColor = index % 2 == 0
                    ? AppTheme.meshGreen600
                    : AppTheme.violet600;
                final Color nodeBg = index % 2 == 0
                    ? AppTheme.meshGreen50
                    : AppTheme.violet50;

                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      // Node Avatar Badge (R1, R2...)
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: nodeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          "R${index + 1}",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: nodeColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Device Details
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              device.deviceName.isNotEmpty
                                  ? device.deviceName
                                  : "Volunteer Phone (Relay Node)",
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.slate800,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              "Signal: -${48 + (index * 8)}dBm • ${index + 1} hop away",
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: AppTheme.slate500,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Status Badge & Action
                      InkWell(
                        onTap: () => onDeviceAction(device),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: isConnected
                                ? AppTheme.meshGreen50
                                : (isConnecting
                                    ? AppTheme.pink50
                                    : AppTheme.violet50),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isConnected
                                  ? AppTheme.meshGreen500
                                  : (isConnecting
                                      ? AppTheme.pink500
                                      : AppTheme.violet200),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isConnected
                                  ? AppTheme.meshGreen700
                                  : (isConnecting
                                      ? AppTheme.pink600
                                      : AppTheme.violet700),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

          const SizedBox(height: 10),

          // Footnote info card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: BoxDecoration(
              color: AppTheme.slate50.withOpacity(0.9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.slate200.withOpacity(0.7)),
            ),
            child: const Text(
              "Background network active. Nearby devices route alerts automatically without cellular coverage.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: AppTheme.slate500,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
