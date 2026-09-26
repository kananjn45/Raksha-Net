import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../../core/theme/app_theme.dart';

class IotDevicesSection extends StatelessWidget {
  final List<ScanResult> devices;
  final bool isScanning;
  final bool isConnecting;
  final String? connectingDeviceId;
  final bool isConnected;
  final String? connectedDeviceName;
  final int batteryLevel;
  final String? triggerDescription;
  final Function(BluetoothDevice device) onConnect;
  final VoidCallback? onDisconnect;
  final VoidCallback? onScan;
  final VoidCallback? onSimulate;
  final VoidCallback? onTestTrigger;

  const IotDevicesSection({
    super.key,
    required this.devices,
    required this.isScanning,
    this.isConnecting = false,
    this.connectingDeviceId,
    this.isConnected = false,
    this.connectedDeviceName,
    this.batteryLevel = 98,
    this.triggerDescription,
    required this.onConnect,
    this.onDisconnect,
    this.onScan,
    this.onSimulate,
    this.onTestTrigger,
  });

  @override
  Widget build(BuildContext context) {
    // 1. If an IoT Wearable is connected, display the live active hardware card
    if (isConnected) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "IoT Wearable (Active)",
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textDark,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFA5D6A7)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2E7D32),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "ARMED & READY",
                      style: GoogleFonts.poppins(
                        color: const Color(0xFF2E7D32),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFA5D6A7)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2E7D32).withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.watch_rounded,
                        color: Color(0xFF2E7D32),
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            connectedDeviceName ?? "Raksha-IoT-Band (Connected)",
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppTheme.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            triggerDescription ?? "🛡️ Physical Button (GPIO 4) & Mic Armed",
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF558B2F),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F8E9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.battery_charging_full_rounded, size: 14, color: Color(0xFF2E7D32)),
                          const SizedBox(width: 3),
                          Text(
                            "$batteryLevel%",
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF2E7D32),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (onTestTrigger != null)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: onTestTrigger,
                          icon: const Icon(Icons.touch_app_rounded, size: 15),
                          label: Text(
                            "Test SOS Trigger",
                            style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryBerry,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                        ),
                      ),
                    if (onTestTrigger != null && onDisconnect != null)
                      const SizedBox(width: 10),
                    if (onDisconnect != null)
                      OutlinedButton(
                        onPressed: onDisconnect,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF757575),
                          side: const BorderSide(color: Color(0xFFE0E0E0)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(
                          "Unpair",
                          style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 2. Not connected: show scanning / discovered devices / empty state
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Nearby IoT Devices (${devices.length})",
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.textDark,
              ),
            ),
            Row(
              children: [
                if (onSimulate != null)
                  InkWell(
                    onTap: onSimulate,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFA5D6A7)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.flash_on_rounded, size: 12, color: Color(0xFF2E7D32)),
                          const SizedBox(width: 3),
                          Text(
                            "VIRTUAL BAND",
                            style: GoogleFonts.poppins(
                              color: const Color(0xFF2E7D32),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (isScanning) ...[
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.primaryBerry,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "SCANNING",
                    style: GoogleFonts.poppins(
                      color: AppTheme.primaryBerry,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ] else if (onScan != null) ...[
                  InkWell(
                    onTap: onScan,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.lightBlush,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.refresh_rounded, size: 13, color: AppTheme.primaryBerry),
                          const SizedBox(width: 4),
                          Text(
                            "SCAN",
                            style: GoogleFonts.poppins(
                              color: AppTheme.primaryBerry,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (devices.isEmpty && isScanning)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFEEEEEE)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: AppTheme.lightBlush,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.primaryBerry,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Scanning for Wearables...",
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: AppTheme.textDark,
                        ),
                      ),
                      Text(
                        "Searching for Raksha ESP32 SOS Band or Pendant",
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: const Color(0xFF757575),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else if (devices.isEmpty && !isScanning)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFEEEEEE)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: AppTheme.lightBlush,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.watch_outlined, color: AppTheme.primaryBerry, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "No Wearables Detected",
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: AppTheme.textDark,
                            ),
                          ),
                          Text(
                            "Turn on your Raksha ESP32 SOS Band or Pendant",
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (onScan != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onScan,
                          icon: const Icon(Icons.search_rounded, size: 14),
                          label: Text(
                            "Scan BLE",
                            style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primaryBerry,
                            side: const BorderSide(color: Color(0xFFF8BBD0)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    if (onScan != null && onSimulate != null)
                      const SizedBox(width: 10),
                    if (onSimulate != null)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: onSimulate,
                          icon: const Icon(Icons.link_rounded, size: 14),
                          label: Text(
                            "Pair Virtual Band",
                            style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2E7D32),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: devices.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final scanResult = devices[index];
              final device = scanResult.device;
              final isThisDeviceConnecting = isConnecting && (connectingDeviceId == device.remoteId.str);
              final isRakshaNode = device.platformName.toLowerCase().contains("raksha") ||
                  scanResult.advertisementData.advName.toLowerCase().contains("raksha") ||
                  device.remoteId.str.contains("00:70:07");

              final name = device.platformName.isNotEmpty
                  ? device.platformName
                  : (scanResult.advertisementData.advName.isNotEmpty
                      ? scanResult.advertisementData.advName
                      : "Raksha BLE Node (${device.remoteId.str.length > 5 ? device.remoteId.str.substring(device.remoteId.str.length - 5) : device.remoteId.str})");

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isRakshaNode ? const Color(0xFFA5D6A7) : const Color(0xFFEEEEEE),
                    width: isRakshaNode ? 1.5 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isRakshaNode
                          ? const Color(0xFF2E7D32).withValues(alpha: 0.04)
                          : Colors.black.withValues(alpha: 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.watch,
                      color: isRakshaNode ? const Color(0xFF2E7D32) : const Color(0xFF1976D2),
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: AppTheme.textDark,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isRakshaNode) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F5E9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    "HARDWARE",
                                    style: GoogleFonts.poppins(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF2E7D32),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            device.remoteId.str,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isRakshaNode ? const Color(0xFF2E7D32) : AppTheme.primaryBerry,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        minimumSize: const Size(0, 32),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        elevation: 0,
                      ),
                      onPressed: isConnecting ? null : () => onConnect(device),
                      child: isThisDeviceConnecting
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "Connecting...",
                                  style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            )
                          : Text(
                              "Connect",
                              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
