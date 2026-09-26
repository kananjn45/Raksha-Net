import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../services/iot_device_service.dart';

class BleScannerDialog extends StatefulWidget {
  final IotDeviceService iotService;

  const BleScannerDialog({super.key, required this.iotService});

  static Future<void> show(BuildContext context) {
    final iot = IotDeviceService();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BleScannerDialog(iotService: iot),
    );
  }

  @override
  State<BleScannerDialog> createState() => _BleScannerDialogState();
}

class _BleScannerDialogState extends State<BleScannerDialog> {
  String? _connectingDeviceId;
  StreamSubscription? _scanSub;

  @override
  void initState() {
    super.initState();
    // Start scanning immediately when sheet opens
    widget.iotService.addListener(_onServiceUpdate);
    _scanSub = FlutterBluePlus.scanResults.listen((_) {
      if (mounted) setState(() {});
    });
    widget.iotService.scanForBleDevices(autoConnect: false);
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    widget.iotService.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _handleConnect(ScanResult result) async {
    setState(() {
      _connectingDeviceId = result.device.remoteId.str;
    });

    final success = await widget.iotService.connectToBleDevice(result.device);

    if (mounted) {
      setState(() {
        _connectingDeviceId = null;
      });

      if (success) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                "✅ Linked to ${result.device.platformName.isNotEmpty ? result.device.platformName : 'ESP32'} via BLE!"),
            backgroundColor: AppTheme.meshGreen700,
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                "❌ Connection failed. Ensure ESP32 is nearby and powered ON."),
            backgroundColor: AppTheme.crimson700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = widget.iotService.discoveredBleDevices.isNotEmpty
        ? widget.iotService.discoveredBleDevices
        : FlutterBluePlus.lastScanResults;
    final isScanning = widget.iotService.isScanning;

    // Sort devices so Raksha / ESP32 candidates appear at the top
    final sortedDevices = List<ScanResult>.from(devices);
    sortedDevices.sort((a, b) {
      final aName =
          "${a.device.platformName} ${a.advertisementData.advName}".toLowerCase();
      final bName =
          "${b.device.platformName} ${b.advertisementData.advName}".toLowerCase();
      final aIsEsp = aName.contains("raksha") ||
          aName.contains("esp32") ||
          aName.contains("sos");
      final bIsEsp = bName.contains("raksha") ||
          bName.contains("esp32") ||
          bName.contains("sos");
      if (aIsEsp && !bIsEsp) return -1;
      if (!aIsEsp && bIsEsp) return 1;
      return b.rssi.compareTo(a.rssi);
    });

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        top: 14,
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag Handle
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.slate300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),

          // Header Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppTheme.violetPinkGradient,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.violet600.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(Icons.bluetooth_searching_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Link Raksha Wearable",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.slate900,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      isScanning
                          ? "Scanning 2.4GHz BLE spectrum..."
                          : "${sortedDevices.length} device(s) discovered nearby",
                      style: const TextStyle(
                          fontSize: 11.5, color: AppTheme.slate500),
                    ),
                  ],
                ),
              ),
              if (isScanning)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                        AppTheme.violet600),
                  ),
                )
              else
                IconButton(
                  icon: const Icon(Icons.refresh_rounded,
                      color: AppTheme.violet600),
                  tooltip: "Scan Again",
                  onPressed: () => widget.iotService
                      .scanForBleDevices(autoConnect: false),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 8),

          // Device List
          if (sortedDevices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppTheme.violet50,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isScanning
                          ? Icons.radar_rounded
                          : Icons.bluetooth_disabled_rounded,
                      size: 32,
                      color: AppTheme.violet600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    isScanning
                        ? "Searching for Raksha-IoT-SOS...\nKeep your ESP32 node within range."
                        : "No BLE devices discovered yet.\nCheck that Bluetooth and Location are ON.",
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.slate600, height: 1.3),
                  ),
                  const SizedBox(height: 16),
                  if (!isScanning)
                    InkWell(
                      onTap: () => widget.iotService.scanForBleDevices(autoConnect: false),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                        decoration: BoxDecoration(
                          gradient: AppTheme.violetPinkGradient,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.pink500.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.refresh_rounded, size: 16, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              "Scan Again",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: sortedDevices.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final result = sortedDevices[index];
                  final name = result.device.platformName.isNotEmpty
                      ? result.device.platformName
                      : (result.advertisementData.advName.isNotEmpty
                          ? result.advertisementData.advName
                          : "Unknown BLE Device");

                  final combined =
                      "$name ${result.advertisementData.advName}".toLowerCase();
                  final isEsp = combined.contains("raksha") ||
                      combined.contains("esp32") ||
                      combined.contains("sos") ||
                      result.advertisementData.serviceUuids.any(
                        (u) =>
                            u.toString().toLowerCase().contains("4fafc201"),
                      );

                  final isConnecting =
                      _connectingDeviceId == result.device.remoteId.str;

                  return Container(
                    decoration: BoxDecoration(
                      color: isEsp ? const Color(0xFFFAF5FF) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isEsp
                            ? AppTheme.violet300
                            : const Color(0xFFE2E8F0),
                        width: isEsp ? 1.5 : 1,
                      ),
                    ),
                    child: ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isEsp ? AppTheme.violet100 : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isEsp ? Icons.memory_rounded : Icons.bluetooth_rounded,
                          color: isEsp
                              ? AppTheme.violet700
                              : AppTheme.slate500,
                          size: 22,
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontWeight:
                                    isEsp ? FontWeight.w800 : FontWeight.w600,
                                fontSize: 13,
                                color: isEsp
                                    ? AppTheme.violet900
                                    : AppTheme.slate800,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isEsp)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                gradient: AppTheme.violetPinkGradient,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                "ESP32",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        "ID: ${result.device.remoteId.str} • RSSI: ${result.rssi} dBm",
                        style: const TextStyle(
                            fontSize: 10.5, color: AppTheme.slate500),
                      ),
                      trailing: isConnecting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    AppTheme.violet600),
                              ),
                            )
                          : InkWell(
                              onTap: () => _handleConnect(result),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                  gradient: isEsp ? AppTheme.violetPinkGradient : null,
                                  color: isEsp ? null : AppTheme.violet600,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: isEsp
                                      ? [
                                          BoxShadow(
                                            color: AppTheme.pink500.withValues(alpha: 0.3),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: const Text(
                                  "LINK",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  );
                },
              ),
            ),

          const SizedBox(height: 12),
          // Tip Footer
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF5FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE9D5FF)),
            ),
            child: Row(
              children: const [
                Icon(Icons.info_outline_rounded,
                    size: 15, color: AppTheme.violet600),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Tip: Turn ON Bluetooth & GPS on phone. ESP32 red power LED must be lit.",
                    style:
                        TextStyle(fontSize: 10.5, color: AppTheme.violet900, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
