import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';
import '../../data/local/hive_storage_service.dart';
import '../../data/models/emergency_alert.dart';
import '../../services/emergency_services_dispatcher.dart';
import '../../services/firebase_sync_service.dart';
import '../../services/hybrid_engine_service.dart';
import '../../services/iot_device_service.dart';
import '../../services/mesh_network_service.dart';
import '../../services/notification_service.dart';
import '../dialogs/ble_scanner_dialog.dart';
import '../dialogs/iot_logs_dialog.dart';
import '../dialogs/responder_alert_dialog.dart';
import '../dialogs/sos_countdown_dialog.dart';
import '../iot/iot_node_screen.dart';
import '../widgets/iot_hardware_card.dart';
import '../widgets/mesh_devices_section.dart';
import '../widgets/mesh_messenger_box.dart';
import '../widgets/saved_alerts_list.dart';

class HomeDashboardScreen extends StatefulWidget {
  final String title;
  const HomeDashboardScreen({super.key, required this.title});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  bool _permissionsGranted = false;
  String _permissionStatus = "Initializing...";

  final MeshNetworkService _meshService = MeshNetworkService();
  final IotDeviceService _iotService = IotDeviceService();
  final HybridEngineService _hybridService = HybridEngineService();
  final TextEditingController _msgController = TextEditingController();

  List<EmergencyAlert> _savedAlerts = [];
  List<Map<String, String>> _chatMessages = [];
  bool _isAlertModalOpen = false;
  bool _isOutboundSosActive = false;
  final Set<String> _processedPacketIds = {};
  DateTime? _lastAlertBroadcastTime;
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadLocalData();
    _initIotService();
    _initHybridService();
    _requestPermissionsAndInitMesh();
    _triggerFirebaseSync();
  }

  void _initHybridService() {
    _hybridService.init();
    _hybridService.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _msgController.dispose();
    _meshService.disposeService();
    _hybridService.disposeService();
    super.dispose();
  }

  void _loadLocalData() {
    setState(() {
      _savedAlerts = HiveStorageService.getSavedAlerts();
      _chatMessages = HiveStorageService.getChatMessages();
    });
  }

  void _initIotService() {
    _iotService.init(
      onSos: (source, note) {
        if (mounted && !_isAlertModalOpen) {
          SosCountdownDialog.show(
            context,
            initialNote: "[Wearable SOS] $note",
            initialType: AppConstants.typeSecurity,
            onCancelled: () {
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
            onConfirmed: (type, severity, userNote) {
              triggerSosOutbound(
                type: type,
                severity: severity,
                note: userNote,
              );
            },
          );
        } else {
          triggerSosOutbound(
            type: AppConstants.typeSecurity,
            severity: AppConstants.severityCritical,
            note: note,
          );
        }
      },
    );
    _iotService.addListener(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _triggerFirebaseSync() async {
    int synced = await FirebaseSyncService.syncOfflineAlerts();
    if (synced > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Auto-synced $synced alerts to Cloud",
            style: GoogleFonts.poppins(color: Colors.white, fontSize: 13),
          ),
          backgroundColor: const Color(0xFF2E7D32),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _requestPermissionsAndInitMesh() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      setState(() {
        _permissionsGranted = true;
      });
      _meshService.init(onData: _handleReceivedPayload);
      return;
    }

    try {
      List<Permission> permissions = [
        Permission.location,
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
        Permission.nearbyWifiDevices,
        Permission.notification,
      ];

      Map<Permission, PermissionStatus> statuses = await permissions.request();
      bool allEssentialGranted = true;

      if (statuses[Permission.location]?.isDenied == true ||
          statuses[Permission.location]?.isPermanentlyDenied == true) {
        allEssentialGranted = false;
      }

      setState(() {
        _permissionsGranted = allEssentialGranted;
        _permissionStatus = allEssentialGranted
            ? "Permissions Active"
            : "Bluetooth & Location are needed for offline mesh safety.";
      });

      if (allEssentialGranted) {
        _meshService.init(onData: _handleReceivedPayload);
        _meshService.addListener(() {
          if (mounted) setState(() {});
        });
      }
    } catch (e) {
      setState(() {
        _permissionsGranted = true;
      });
      _meshService.init(onData: _handleReceivedPayload);
    }
  }

  void _handleReceivedPayload(dynamic rawPayload) {
    try {
      final String payloadStr = rawPayload is String ? rawPayload : rawPayload.toString();
      final decoded = jsonDecode(payloadStr);

      if (decoded["type"] == "CHAT_MSG") {
        setState(() {
          _chatMessages.add({
            "sender": decoded["sender"] ?? "Nearby Peer",
            "text": decoded["text"] ?? "",
            "time": decoded["time"] ?? "",
          });
        });
        HiveStorageService.saveChatMessage(
          decoded["sender"] ?? "Nearby Peer",
          decoded["text"] ?? "",
        );
        return;
      }

      final alert = EmergencyAlert.fromJson(decoded);

      // GUARD 1: Originator Self-Packet Bypass
      // If packet originated from this device, drop silently (NO siren, NO dialog)
      if (alert.originDeviceId == _meshService.nodeId) {
        debugPrint("[MeshRouter] Bypassed self-originated alert: ${alert.alertId}");
        return;
      }

      // GUARD 2: Multi-Hop Deduplication / Echo Prevention
      if (_processedPacketIds.contains(alert.alertId) || HiveStorageService.hasAlert(alert.alertId)) {
        debugPrint("[MeshRouter] Dropping duplicate/echo packet: ${alert.alertId}");
        return;
      }
      _processedPacketIds.add(alert.alertId);
      if (_processedPacketIds.length > 100) {
        _processedPacketIds.remove(_processedPacketIds.first);
      }

      // Execute inbound alert handling for responders only
      handleInboundSosAlert(alert);
    } catch (e) {
      debugPrint("Error handling payload: $e");
    }
  }

  void handleInboundSosAlert(EmergencyAlert alert) {
    HiveStorageService.saveAlert(alert);
    _loadLocalData();

    // Trigger audible alarm and local notification ONLY on responder devices
    NotificationService.showLocalAlert(
      title: "🚨 SOS Alert: ${alert.alertType}",
      body: "${alert.description} (Hops: ${alert.ttlHops})",
    );

    // Opportunistic Hybrid forwarding to cloud if online
    if (_hybridService.isOnline) {
      _hybridService.syncPendingAlertsToCloud();
    }

    // Re-broadcast / hop to adjacent mesh peers if hops remaining
    if (alert.ttlHops > 1) {
      alert.decrementHop();
      _meshService.broadcastData(jsonEncode(alert.toJson()));
    }

    if (!_isAlertModalOpen && mounted) {
      _isAlertModalOpen = true;
      ResponderAlertDialog.show(
        context,
        alert: alert,
        onDismiss: () {
          _isAlertModalOpen = false;
          NotificationService.stopSirenSound();
        },
        onRespond: (msg) {
          _isAlertModalOpen = false;
          NotificationService.stopSirenSound();
          _sendCustomChatMessage("Responder responding to ${alert.alertId}: $msg");
        },
      );
    }
  }

  void _sendCustomChatMessage(String text) {
    if (text.isEmpty) return;
    final now = DateTime.now();
    final timeStr = "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";

    final payload = {
      "type": "CHAT_MSG",
      "sender": "Me",
      "text": text,
      "time": timeStr,
    };

    _meshService.broadcastData(jsonEncode(payload));
    setState(() {
      _chatMessages.add({
        "sender": "Me",
        "text": text,
        "time": timeStr,
      });
    });
    HiveStorageService.saveChatMessage("Me", text);
  }

  Future<void> triggerSosOutbound({
    required String type,
    required String severity,
    required String note,
  }) async {
    final now = DateTime.now();
    if (_lastAlertBroadcastTime != null &&
        now.difference(_lastAlertBroadcastTime!).inSeconds < 3) {
      return;
    }
    _lastAlertBroadcastTime = now;

    var (lat, lng) = await LocationHelper.getCurrentLocation();
    final alertId = const Uuid().v4().substring(0, 8);

    final alert = EmergencyAlert(
      alertId: alertId,
      senderId: _meshService.nodeId, // immutable originDeviceId
      timestamp: DateTime.now().toIso8601String(),
      location: {"lat": lat, "lng": lng},
      alertType: type,
      severity: severity,
      description: note.isEmpty ? "Distress SOS Triggered!" : note,
      ttlHops: AppConstants.defaultTtlHops,
      isSynced: false,
    );

    // Register into local echo prevention cache
    _processedPacketIds.add(alert.alertId);

    // 1. Save locally
    await HiveStorageService.saveAlert(alert);
    _loadLocalData();

    // 2. Broadcast via offline Mesh to all nearby peer phones
    _meshService.broadcastData(jsonEncode(alert.toJson()));

    // 3. Opportunistic Hybrid mode: upload to Firebase if online
    if (_hybridService.isOnline) {
      await _hybridService.syncPendingAlertsToCloud();
    }

    // 4. Update UI to Outbound Active State without self-alarming
    setState(() {
      _isOutboundSosActive = true;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "🆘 SOS Active: Broadcast sent to nearby responders!",
            style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: const Color(0xFFD32F2F),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showLocationSheet() async {
    try {
      var (lat, lng) = await LocationHelper.getCurrentLocation();
      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.lightBlush,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.location_on, color: AppTheme.primaryBerry, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    "Your Live Location",
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFAFB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFEEEEEE)),
                ),
                child: Text(
                  "Latitude: ${lat.toStringAsFixed(6)}\nLongitude: ${lng.toStringAsFixed(6)}",
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textDark,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryBerry,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        EmergencyServicesDispatcher.sendEmergencySms(
                          recipient: '112',
                          lat: lat,
                          lng: lng,
                        );
                      },
                      icon: const Icon(Icons.sms_outlined, size: 18),
                      label: Text("SMS to 112", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryBerry,
                        side: const BorderSide(color: AppTheme.primaryBerry, width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        EmergencyServicesDispatcher.openLocationInMaps(lat: lat, lng: lng);
                      },
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: Text("Open Maps", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error fetching location: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: AppTheme.primaryBerry, size: 28),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: Text(
          _getTabTitle(),
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: const Color(0xFF1E1E2E),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: AppTheme.lightBlush,
              child: const Icon(Icons.person, color: AppTheme.primaryBerry, size: 20),
            ),
          ),
        ],
      ),
      drawer: _buildDrawer(),
      body: SafeArea(
        child: !_permissionsGranted
            ? _buildPermissionDeniedScreen()
            : _buildTabContent(),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  String _getTabTitle() {
    switch (_currentTabIndex) {
      case 0:
        return "Home";
      case 1:
        return "IoT Hardware Node";
      case 2:
        return "Emergency Helplines";
      case 3:
        return "Safety Circle";
      default:
        return "Home";
    }
  }

  // Reference UI Bottom Navigation Bar matching screenshot
  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF9E0B3F),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavTabItem(0, Icons.home_rounded, "Home"),
              _buildNavTabItem(1, Icons.watch_outlined, "IoT Node"),
              _buildNavTabItem(2, Icons.warning_amber_rounded, "Emergency"),
              _buildNavTabItem(3, Icons.groups_rounded, "Circle"),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavTabItem(int index, IconData icon, String label) {
    final isSelected = _currentTabIndex == index;
    return InkWell(
      onTap: () => setState(() => _currentTabIndex = index),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.white : Colors.white60,
              size: 24,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? Colors.white : Colors.white60,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      backgroundColor: Colors.white,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFB80046), Color(0xFF880E4F)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Icon(Icons.shield_rounded, color: Colors.white, size: 36),
                const SizedBox(height: 8),
                Text(
                  "Raksha-Net",
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  "Offline Mesh Women Safety",
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.volume_up_outlined, color: AppTheme.primaryBerry),
            title: Text("Test Siren Alarm", style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
            onTap: () {
              Navigator.pop(context);
              NotificationService.playSirenSound();
              Future.delayed(const Duration(seconds: 3), () {
                NotificationService.stopSirenSound();
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.watch_outlined, color: AppTheme.primaryBerry),
            title: Text("Raksha IoT Wearable (ESP32)", style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
            subtitle: Text(
              _iotService.isConnected ? "${_iotService.deviceName} (Linked)" : "Configure & Monitor ESP32",
              style: GoogleFonts.poppins(fontSize: 11, color: _iotService.isConnected ? const Color(0xFF2E7D32) : Colors.grey),
            ),
            onTap: () {
              Navigator.pop(context);
              setState(() => _currentTabIndex = 1);
            },
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined, color: AppTheme.primaryBerry),
            title: Text("IoT Device Logs", style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
            onTap: () {
              Navigator.pop(context);
              IotLogsDialog.show(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.cloud_sync_outlined, color: AppTheme.primaryBerry),
            title: Text("Sync Pending Alerts", style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
            subtitle: Text(
              _hybridService.isOnline ? "Online (Auto-sync active)" : "Offline (Queued)",
              style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey),
            ),
            onTap: () async {
              Navigator.pop(context);
              int count = await _hybridService.syncPendingAlertsToCloud();
              _loadLocalData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      count > 0 ? "Synced $count alerts to Cloud" : "All alerts are up-to-date",
                      style: GoogleFonts.poppins(),
                    ),
                    backgroundColor: const Color(0xFF2E7D32),
                  ),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.dataset_outlined, color: AppTheme.primaryBerry),
            title: Text("Load Demo Data", style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
            onTap: () async {
              Navigator.pop(context);
              await HiveStorageService.preloadDemoDataset();
              _loadLocalData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Demo alerts loaded", style: GoogleFonts.poppins()),
                    backgroundColor: AppTheme.primaryBerry,
                  ),
                );
              }
            },
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              "Raksha-Net v2.1 • Hybrid Mesh Engine",
              style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF9E9E9E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionDeniedScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.warning_amber_rounded, size: 56, color: AppTheme.primaryBerry),
            const SizedBox(height: 16),
            Text(
              "Permissions Required",
              style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _permissionStatus,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBerry,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _requestPermissionsAndInitMesh,
              icon: const Icon(Icons.refresh),
              label: Text("Enable Permissions", style: GoogleFonts.poppins()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    switch (_currentTabIndex) {
      case 0:
        return _buildCleanSosHub();
      case 1:
        return IotNodeScreen(
          iotService: _iotService,
          onHardwareSosTriggered: () {
            triggerSosOutbound(
              type: "IOT_EMERGENCY",
              severity: "CRITICAL",
              note: "Wearable distress trigger from Raksha IoT Node",
            );
          },
        );
      case 2:
        return _buildEmergencyTab();
      case 3:
        return _buildCircleTab();
      default:
        return _buildCleanSosHub();
    }
  }

  // Tab 0: Clean Women Safety SOS Home matching reference image (no fake call)
  Widget _buildCleanSosHub() {
    final isOnline = _hybridService.isOnline;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 14),

          // 1. Reference Headline
          Text(
            "Are you in emergency ?",
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E1E2E),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              "Press the SOS button below and help will reach you shortly",
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF757575),
              ),
            ),
          ),
          const SizedBox(height: 36),

          // 2. Solid Vibrant Emergency Red SOS Button
          GestureDetector(
            onTap: () {
              SosCountdownDialog.show(
                context,
                onConfirmed: (type, severity, note) {
                  triggerSosOutbound(
                    type: type,
                    severity: severity,
                    note: note,
                  );
                },
              );
            },
            child: Container(
              width: 250,
              height: 250,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFFEBEE), // Outer emergency red tint ring
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFD32F2F).withOpacity(0.18),
                    blurRadius: 28,
                    spreadRadius: 6,
                  ),
                ],
              ),
              child: Container(
                width: 205,
                height: 205,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFFFCDD2), // Intermediate ring 1
                ),
                child: Container(
                  width: 160,
                  height: 160,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFEF9A9A).withOpacity(0.55), // Intermediate ring 2
                  ),
                  child: Container(
                    width: 122,
                    height: 122,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE53935), Color(0xFFB71C1C)], // Solid Vibrant Red
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD32F2F).withOpacity(0.48),
                          blurRadius: 18,
                          spreadRadius: 3,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      _isOutboundSosActive ? "ACTIVE" : "SOS",
                      style: GoogleFonts.poppins(
                        fontSize: _isOutboundSosActive ? 20 : 28,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Outbound Emergency Active Banner (if user pressed SOS)
          if (_isOutboundSosActive) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD32F2F)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.emergency_share, color: Color(0xFFD32F2F), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Outbound SOS Active: Alerting nearby responders",
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFB71C1C),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _isOutboundSosActive = false);
                    },
                    child: Text(
                      "Dismiss",
                      style: GoogleFonts.poppins(color: const Color(0xFFD32F2F), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ] else ...[
            const SizedBox(height: 18),
          ],

          // 3. Quick Action Pills: Location & Emergency 112
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildReferencePill(
                icon: Icons.location_on_rounded,
                label: "Location",
                onTap: _showLocationSheet,
              ),
              const SizedBox(width: 16),
              _buildReferencePill(
                icon: Icons.local_police_rounded,
                label: "Call 112",
                onTap: () => EmergencyServicesDispatcher.dialNumber('112'),
              ),
            ],
          ),

          const SizedBox(height: 32),

          // 4. Subtle Automatic Hybrid Status Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEEEEEE)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSimpleStatusItem(
                  icon: Icons.cell_tower,
                  title: "${_meshService.connectedCount} Nearby",
                  subtitle: "Mesh Phones",
                  color: _meshService.connectedCount > 0 ? const Color(0xFF2E7D32) : const Color(0xFF757575),
                  onTap: () => setState(() => _currentTabIndex = 3),
                ),
                Container(height: 32, width: 1, color: const Color(0xFFE0E0E0)),
                _buildSimpleStatusItem(
                  icon: isOnline ? Icons.cloud_done : Icons.wifi_off_rounded,
                  title: isOnline ? "Hybrid (Cloud)" : "Offline Mesh",
                  subtitle: isOnline ? "Auto-Syncing" : "Direct P2P",
                  color: isOnline ? const Color(0xFF2E7D32) : AppTheme.primaryBerry,
                  onTap: () => _triggerFirebaseSync(),
                ),
                Container(height: 32, width: 1, color: const Color(0xFFE0E0E0)),
                _buildSimpleStatusItem(
                  icon: Icons.watch_outlined,
                  title: _iotService.isConnected ? "${_iotService.batteryPercent}%" : "IoT Node",
                  subtitle: _iotService.isConnected ? "Linked" : "Tap to Open",
                  color: _iotService.isConnected ? const Color(0xFF2E7D32) : AppTheme.primaryBerry,
                  onTap: () => setState(() => _currentTabIndex = 1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 5. Raksha IoT Wearable Node (ESP32 Bluetooth Band / Scream Sensor)
          IotHardwareCard(
            iotService: _iotService,
            onSilencePressed: () {
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
            onOpenHub: () => setState(() => _currentTabIndex = 1),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildReferencePill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF9E0B3F),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9E0B3F).withOpacity(0.22),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimpleStatusItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 4),
            Text(
              title,
              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold, color: color),
            ),
            Text(
              subtitle,
              style: GoogleFonts.poppins(fontSize: 10, color: const Color(0xFF757575)),
            ),
          ],
        ),
      ),
    );
  }

  // Tab 1: Emergency Quick Dialers & Hotlines
  Widget _buildEmergencyTab() {
    final helplines = [
      {
        "title": "National Emergency Helpline",
        "number": "112",
        "desc": "Single emergency number for Police, Fire & Ambulance",
        "icon": Icons.local_police_rounded,
        "color": const Color(0xFF1E3A8A),
      },
      {
        "title": "Women Helpline (24x7)",
        "number": "1091",
        "desc": "Toll-free dedicated women distress response",
        "icon": Icons.shield_rounded,
        "color": AppTheme.primaryBerry,
      },
      {
        "title": "Women in Distress",
        "number": "181",
        "desc": "Support for domestic violence, street harassment",
        "icon": Icons.support_agent_rounded,
        "color": const Color(0xFF7C3AED),
      },
      {
        "title": "Emergency Medical / Ambulance",
        "number": "108",
        "desc": "Immediate paramedic and trauma dispatch",
        "icon": Icons.medical_services_rounded,
        "color": const Color(0xFFDC2626),
      },
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          "Direct Emergency Dispatch",
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
        ),
        const SizedBox(height: 6),
        Text(
          "Tap any helpline to call immediately. Works on all mobile networks.",
          style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF757575)),
        ),
        const SizedBox(height: 16),
        ...helplines.map((item) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEEEEEE)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (item["color"] as Color).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(item["icon"] as IconData, color: item["color"] as Color, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item["title"] as String,
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppTheme.textDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item["desc"] as String,
                        style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF757575)),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: item["color"] as Color,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => EmergencyServicesDispatcher.dialNumber(item["number"] as String),
                  icon: const Icon(Icons.call, size: 16),
                  label: Text(
                    item["number"] as String,
                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 24),
        Text(
          "Safety Precautions & Offline Tips",
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
        ),
        const SizedBox(height: 12),
        ...[
          {
            "title": "Offline Mesh Protection",
            "tip": "Raksha-Net does not need internet. If you are in a basement, underground metro, or forest, your SOS hops phone-to-phone via Bluetooth and Wi-Fi Direct until it reaches help.",
            "icon": Icons.wifi_tethering,
          },
          {
            "title": "Automatic Hybrid Mode",
            "tip": "Whenever any phone in the mesh reaches internet or cellular coverage, all pending distress alerts are automatically uploaded to Cloud and emergency services.",
            "icon": Icons.cloud_done_rounded,
          },
          {
            "title": "IoT Hardware SOS Trigger",
            "tip": "Pressing the red button on your ESP32 wearable band (GPIO 4) or screaming loudly near the sensor (GPIO 18) instantly triggers the distress sequence.",
            "icon": Icons.watch_outlined,
          },
          {
            "title": "5-Second False Alarm Grace",
            "tip": "If you press SOS accidentally, you have 5 seconds to tap Cancel. This prevents false dispatches while ensuring immediate response.",
            "icon": Icons.timer_outlined,
          },
        ].map((t) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEEEEEE)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: AppTheme.lightBlush,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(t["icon"] as IconData, color: AppTheme.primaryBerry, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t["title"] as String,
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppTheme.textDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t["tip"] as String,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF616161),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 24),
      ],
    );
  }



  // Tab 3: Safety Circle (Mesh Devices & Offline Chat)
  Widget _buildCircleTab() {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            indicatorColor: AppTheme.primaryBerry,
            labelColor: AppTheme.primaryBerry,
            unselectedLabelColor: const Color(0xFF757575),
            labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13),
            tabs: const [
              Tab(text: "Mesh Phones"),
              Tab(text: "IoT Band"),
              Tab(text: "Offline Chat"),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      MeshDevicesSection(
                        devices: _meshService.devices,
                        onDeviceAction: (device) => _meshService.inviteOrDisconnect(device),
                      ),
                      const SizedBox(height: 20),
                      SavedAlertsList(
                        savedAlerts: _savedAlerts,
                        onPreloadDemo: () async {
                          await HiveStorageService.preloadDemoDataset();
                          _loadLocalData();
                        },
                        onClear: () async {
                          await HiveStorageService.clearAlerts();
                          _loadLocalData();
                        },
                      ),
                    ],
                  ),
                ),
                SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      IotHardwareCard(
                        iotService: _iotService,
                        onSilencePressed: () {
                          NotificationService.stopSirenSound();
                          _iotService.silenceHardware();
                        },
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAFAFB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFEEEEEE)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.info_outline_rounded, color: AppTheme.primaryBerry, size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  "ESP32 IoT Integration",
                                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              "The Raksha IoT Node (ESP32) links over Bluetooth Low Energy. If you press the physical SOS button on the band or shout/scream loudly near the acoustic microphone, it transmits an emergency trigger to this phone and broadcasts across the offline mesh.",
                              style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF616161), height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: MeshMessengerBox(
                    chatMessages: _chatMessages,
                    controller: _msgController,
                    onSend: _sendCustomChatMessage,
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
