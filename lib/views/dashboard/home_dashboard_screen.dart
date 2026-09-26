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
import '../../services/hybrid_network_service.dart';
import '../../services/iot_device_service.dart';
import '../../services/mesh_network_service.dart';
import '../../services/notification_service.dart';
import '../dialogs/responder_alert_dialog.dart';
import '../dialogs/sos_countdown_dialog.dart';
import '../widgets/iot_devices_section.dart';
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
  final HybridNetworkService _hybridService = HybridNetworkService();
  final IotDeviceService _iotService = IotDeviceService();

  List<EmergencyAlert> _savedAlerts = [];
  final List<Map<String, String>> _chatMessages = [];
  final TextEditingController _chatController = TextEditingController();
  bool _isAlertModalOpen = false;
  bool _isOutboundSosActive = false;
  final Set<String> _processedPacketIds = {};
  DateTime? _lastAlertBroadcastTime;

  void _onServiceUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _loadLocalData();
    _initHybridService();
    _requestPermissionsAndInitMesh();
    _triggerFirebaseSync();
  }

  void _initHybridService() {
    _hybridService.init(
      onSilenceAlarms: () {
        NotificationService.stopSirenSound();
        if (mounted) setState(() {});
      },
    );
    _hybridService.addListener(_onServiceUpdated);

    _iotService.init(
      onSos: (source, note) {
        triggerSosOutbound(
          type: AppConstants.typeSecurity,
          severity: AppConstants.severityCritical,
          note: "[IoT Alert] $note",
        );
      },
    );
    _iotService.addListener(_onServiceUpdated);
  }

  @override
  void dispose() {
    _hybridService.removeListener(_onServiceUpdated);
    _iotService.removeListener(_onServiceUpdated);
    _meshService.removeListener(_onServiceUpdated);
    _meshService.disposeService();
    _hybridService.disposeService();
    _iotService.dispose();
    _chatController.dispose();
    super.dispose();
  }

  void _loadLocalData() {
    setState(() {
      _savedAlerts = HiveStorageService.getSavedAlerts();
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
            : "Bluetooth active • Location optional for offline mesh.";
      });

      _meshService.init(onData: _handleReceivedPayload);
      _meshService.addListener(_onServiceUpdated);
      _iotService.scanForBleDevices(autoConnect: true);
    } catch (e) {
      debugPrint("Permission error: $e");
      setState(() {
        _permissionsGranted = true;
      });
      _meshService.init(onData: _handleReceivedPayload);
      _meshService.addListener(_onServiceUpdated);
      _iotService.scanForBleDevices(autoConnect: true);
    }
  }

  void _handleReceivedPayload(dynamic rawPayload) {
    try {
      String payloadStr = "";
      if (rawPayload is Map && rawPayload.containsKey('message')) {
        payloadStr = rawPayload['message'];
      } else {
        payloadStr = rawPayload is String ? rawPayload : jsonEncode(rawPayload);
      }
      final decoded = jsonDecode(payloadStr);

      // Handle chat messages
      if (decoded["type"] == "CHAT_MSG") {
        if (!mounted) return;
        setState(() {
          _chatMessages.add({
            "sender": decoded["senderId"] ?? "Node",
            "text": decoded["text"] ?? "",
            "time": TimeOfDay.now().format(context),
          });
        });
        return;
      }

      final alert = EmergencyAlert.fromJson(decoded);

      if (alert.originDeviceId == _meshService.nodeId) {
        return;
      }

      if (_processedPacketIds.contains(alert.alertId) || HiveStorageService.hasAlert(alert.alertId)) {
        return;
      }

      _processedPacketIds.add(alert.alertId);
      if (_processedPacketIds.length > 100) {
        _processedPacketIds.remove(_processedPacketIds.first);
      }

      handleInboundSosAlert(alert);
    } catch (e) {
      debugPrint("Error handling payload: $e");
    }
  }

  void handleInboundSosAlert(EmergencyAlert alert) {
    HiveStorageService.saveAlert(alert);
    _loadLocalData();

    NotificationService.showLocalAlert(
      title: "🚨 SOS Alert: ${alert.alertType}",
      body: "${alert.description} (Hops: ${alert.ttlHops})",
    );

    if (_hybridService.isOnline) {
      _hybridService.syncPendingAlertsToCloud();
    }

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
          NotificationService.stopSirenSound();
        },
        onRespond: (_) {
          // Send automated response over mesh without typing
          _sendCustomChatMessage("Hold on, I am coming to help!");
          NotificationService.stopSirenSound();

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  "Response sent to the victim over Mesh!",
                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 13),
                ),
                backgroundColor: const Color(0xFF2E7D32),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        },
      ).then((_) {
        if (mounted) {
          setState(() {
            _isAlertModalOpen = false;
          });
        }
      });
    }
  }

  void _sendCustomChatMessage(String text) {
    if (text.isEmpty) return;

    setState(() {
      _chatMessages.add({
        "sender": "Me",
        "text": text,
        "time": TimeOfDay.now().format(context),
      });
    });

    final payload = {
      "type": "CHAT_MSG",
      "senderId": _meshService.nodeId.length > 4 ? _meshService.nodeId.substring(0, 4) : _meshService.nodeId,
      "text": text,
    };
    _meshService.broadcastData(jsonEncode(payload));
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
      senderId: _meshService.nodeId,
      timestamp: DateTime.now().toIso8601String(),
      location: {"lat": lat, "lng": lng},
      alertType: type,
      severity: severity,
      description: note.isEmpty ? "Distress SOS Triggered!" : note,
      ttlHops: AppConstants.defaultTtlHops,
      isSynced: false,
    );

    _processedPacketIds.add(alert.alertId);

    await HiveStorageService.saveAlert(alert);
    _loadLocalData();

    // Broadcast via offline Mesh
    _meshService.broadcastData(jsonEncode(alert.toJson()));

    // Opportunistic Hybrid mode: sync if online
    if (_hybridService.isOnline) {
      await _hybridService.syncPendingAlertsToCloud();
    }

    // Start background multi-hop escalation
    _hybridService.startEmergencyEscalation(alert);

    setState(() {
      _isOutboundSosActive = true;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "🆘 SOS Active: Broadcast sent to nearby mesh nodes!",
            style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: const Color(0xFFD32F2F),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF5F7), // Soft pinkish background
      appBar: AppBar(
        backgroundColor: const Color(0xFFD32F2F), // Bold Red app bar
        elevation: 0,
        centerTitle: false,
        title: GestureDetector(
          onDoubleTap: () {
            // Hidden feature to test Inbound SOS popup on a single device
            final dummyAlert = EmergencyAlert(
              alertId: "test-alert-123",
              senderId: "TEST_NODE_B",
              timestamp: DateTime.now().toIso8601String(),
              location: {"lat": 28.6139, "lng": 77.2090}, // e.g. Delhi
              alertType: AppConstants.typeMedical,
              severity: AppConstants.severityHigh,
              description: "Test Inbound SOS Alert!",
              ttlHops: 3,
              isSynced: false,
            );
            handleInboundSosAlert(dummyAlert);
          },
          child: Text(
            "Emergency Mesh Network",
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: Colors.white,
            ),
          ),
        ),
        actions: [
          // Quick Emergency Dial 112 Action Button
          IconButton(
            icon: const Icon(Icons.phone_in_talk_rounded, color: Colors.white),
            tooltip: "Call Police (112)",
            onPressed: () => EmergencyServicesDispatcher.dialNumber('112'),
          ),
          // Cloud Sync Status Action Button
          IconButton(
            icon: Icon(
              _hybridService.isOnline ? Icons.cloud_done : Icons.cloud_off,
              color: Colors.white,
            ),
            tooltip: _hybridService.isOnline ? "Online (Tap to sync)" : "Offline Mesh Mode",
            onPressed: () {
              if (_hybridService.isOnline) {
                _triggerFirebaseSync();
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: !_permissionsGranted
            ? _buildPermissionDeniedScreen()
            : _buildSingleScreenInterface(),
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
              style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF757575)),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBerry,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => _requestPermissionsAndInitMesh(),
              child: Text("Grant Permissions", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSingleScreenInterface() {
    return Column(
      children: [
        // Top Mesh & IoT Status Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: const Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Text("Status: 🚀 ", style: TextStyle(fontSize: 14)),
                        Expanded(
                          child: Text(
                            "Advertising & Scanning active",
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppTheme.textDark,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        _iotService.isConnected ? Icons.watch : Icons.watch_off_outlined,
                        color: _iotService.isConnected ? const Color(0xFF4CAF50) : const Color(0xFF9E9E9E),
                        size: 18,
                      ),
                      if (_iotService.isConnected) ...[
                        const SizedBox(width: 4),
                        Text(
                          _iotService.deviceName.length > 12
                              ? "${_iotService.deviceName.substring(0, 10)}.."
                              : _iotService.deviceName,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF4CAF50),
                          ),
                        ),
                      ],
                      if (!_iotService.isConnected) ...[
                        const SizedBox(width: 4),
                        TextButton(
                          onPressed: () {
                            _iotService.scanAndConnect();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  "Scanning for nearby Raksha IoT wearables...",
                                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                                ),
                                backgroundColor: AppTheme.primaryBerry,
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                            minimumSize: const Size(40, 20),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            "Connect IoT",
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: AppTheme.primaryBerry,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4CAF50),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "Advertising",
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4CAF50),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "Discovering",
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "Connected: ${_meshService.connectedCount}",
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1976D2),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Scrollable Lists
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const BouncingScrollPhysics(),
            children: [
              MeshDevicesSection(
                devices: _meshService.devices,
                onDeviceAction: (device) => _meshService.inviteOrDisconnect(device),
                onRefresh: () {
                  _meshService.restartDiscovery();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "Re-scanning for nearby offline mesh phones...",
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                      ),
                      backgroundColor: const Color(0xFF1976D2),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),
              IotDevicesSection(
                devices: _iotService.discoveredBleDevices,
                isScanning: _iotService.isScanning,
                isConnecting: _iotService.isConnecting,
                connectingDeviceId: _iotService.connectingDeviceId,
                isConnected: _iotService.isConnected,
                connectedDeviceName: _iotService.deviceName,
                batteryLevel: _iotService.batteryPercent,
                triggerDescription: _iotService.triggerSourceDescription,
                onConnect: (device) async {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "Connecting to ${device.platformName.isNotEmpty ? device.platformName : 'Raksha IoT Device'}...",
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                      ),
                      backgroundColor: AppTheme.primaryBerry,
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  final success = await _iotService.connectToBleDevice(device);
                  if (!success && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          "Could not connect to ${device.platformName.isNotEmpty ? device.platformName : 'device'}. Ensure ESP32 is powered ON.",
                          style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                        ),
                        backgroundColor: const Color(0xFFD32F2F),
                        duration: const Duration(seconds: 3),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                onDisconnect: () => _iotService.disconnect(),
                onScan: () {
                  _iotService.scanAndConnect();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "Scanning for nearby Raksha IoT wearables...",
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                      ),
                      backgroundColor: AppTheme.primaryBerry,
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                onSimulate: () {
                  _iotService.linkSimulatedWearable();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "🛡️ Raksha IoT Band Linked & Armed!",
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                      ),
                      backgroundColor: const Color(0xFF2E7D32),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                onTestTrigger: () {
                  _iotService.handleHardwareTrigger(
                    IotTriggerSource.button,
                    "Wearable emergency push button pressed by user",
                  );
                },
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 300,
                child: MeshMessengerBox(
                  chatMessages: _chatMessages,
                  controller: _chatController,
                  onSend: _sendCustomChatMessage,
                ),
              ),
              const SizedBox(height: 24),
              SavedAlertsList(
                savedAlerts: _savedAlerts,
                onClear: () async {
                  await HiveStorageService.clearAlerts();
                  _loadLocalData();
                },
              ),
              const SizedBox(height: 40), // Padding before the SOS button
            ],
          ),
        ),

        // Bottom Fixed SOS Section
        Container(
          padding: const EdgeInsets.only(top: 16, bottom: 28, left: 24, right: 24),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 20,
                offset: const Offset(0, -5),
              ),
            ],
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "GLOBAL EMERGENCY SOS",
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFD32F2F),
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),

              // Essential Quick Action Buttons Strip (Immediate Deterrent & Dispatch)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ListenableBuilder(
                    listenable: _iotService,
                    builder: (context, _) {
                      final isAlert = _iotService.isAlertActive;
                      return _buildQuickActionButton(
                        icon: isAlert ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                        label: isAlert ? "Silence Band" : "Band Siren",
                        color: const Color(0xFFD32F2F),
                        onTap: () {
                          if (isAlert) {
                            _iotService.silenceHardware();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  "Wearable physical siren silenced.",
                                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                                ),
                                backgroundColor: const Color(0xFF2E7D32),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          } else {
                            _iotService.triggerHardwareSiren();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  "Command sent: Sounding 110dB Siren on Wearable Hardware...",
                                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
                                ),
                                backgroundColor: const Color(0xFFD32F2F),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
                  _buildQuickActionButton(
                    icon: Icons.phone_in_talk_rounded,
                    label: "Call 112",
                    color: const Color(0xFF1976D2),
                    onTap: () => EmergencyServicesDispatcher.dialNumber('112'),
                  ),
                  _buildQuickActionButton(
                    icon: Icons.share_location_rounded,
                    label: "Share GPS",
                    color: const Color(0xFF2E7D32),
                    onTap: () async {
                      var (lat, lng) = await LocationHelper.getCurrentLocation();
                      EmergencyServicesDispatcher.sendEmergencySms(
                        recipient: "",
                        lat: lat,
                        lng: lng,
                        emergencyType: "Distress / Rapid GPS Alert",
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Concentric Distress Button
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
                  width: 170,
                  height: 170,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFFFEBEE),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD32F2F).withValues(alpha: 0.18),
                        blurRadius: 20,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Container(
                    width: 132,
                    height: 132,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFFFCDD2),
                    ),
                    child: Container(
                      width: 96,
                      height: 96,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE53935), Color(0xFFB71C1C)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFD32F2F).withValues(alpha: 0.45),
                            blurRadius: 14,
                            spreadRadius: 2,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.warning_rounded,
                        color: Colors.white,
                        size: 46,
                      ),
                    ),
                  ),
                ),
              ),

              if (_isOutboundSosActive) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFD32F2F)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.podcasts, color: Color(0xFFD32F2F), size: 18),
                      const SizedBox(width: 8),
                      Text(
                        "SOS Broadcast Active",
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFFB71C1C),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
