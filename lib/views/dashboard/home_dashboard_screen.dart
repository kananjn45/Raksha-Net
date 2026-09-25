import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/location_helper.dart';
import '../../data/local/hive_storage_service.dart';
import '../../data/models/emergency_alert.dart';
import '../../services/firebase_sync_service.dart';
import '../../services/iot_device_service.dart';
import '../../services/mesh_network_service.dart';
import '../../services/notification_service.dart';
import '../dialogs/responder_alert_dialog.dart';
import '../dialogs/sos_countdown_dialog.dart';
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
  final TextEditingController _msgController = TextEditingController();

  List<EmergencyAlert> _savedAlerts = [];
  List<Map<String, String>> _chatMessages = [];
  bool _isAlertModalOpen = false;
  DateTime? _lastAlertBroadcastTime;

  @override
  void initState() {
    super.initState();
    _loadLocalData();
    _initIotService();
    _requestPermissionsAndInitMesh();
    _triggerFirebaseSync();
  }

  @override
  void dispose() {
    _msgController.dispose();
    _meshService.disposeService();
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
        _triggerSOSBroadcast(
          type: AppConstants.typeSecurity,
          severity: AppConstants.severityCritical,
          note: "[IoT Wearable] $note",
        );
      },
      onReset: () {
        NotificationService.stopSirenSound();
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
          content: Text("☁️ Synced $synced offline alerts to Firebase Realtime DB!"),
          backgroundColor: Colors.green[700],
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
      bool locationOk = statuses[Permission.location]?.isGranted == true ||
          statuses[Permission.location]?.isLimited == true;
      bool btOk = (statuses[Permission.bluetoothScan]?.isGranted == true ||
              statuses[Permission.bluetoothScan]?.isLimited == true) ||
          (statuses[Permission.bluetoothConnect]?.isGranted == true);

      if (locationOk || btOk) {
        setState(() {
          _permissionsGranted = true;
        });
        _meshService.init(onData: _handleReceivedPayload);
        _meshService.addListener(() {
          if (mounted) setState(() {});
        });
        // Connect to IoT wearable device once permissions are granted
        _iotService.scanAndConnect();
      } else {
        setState(() {
          _permissionStatus = "❌ Permissions Denied. Please enable Location & Bluetooth in settings.";
        });
      }
    } catch (e) {
      setState(() {
        _permissionStatus = "❌ Error requesting permissions: $e";
      });
    }
  }

  // Handle incoming mesh data
  Future<void> _handleReceivedPayload(dynamic data) async {
    try {
      final String rawMessage = data['message'] ?? '';
      final String senderId = data['deviceId'] ?? '';

      Map<String, dynamic> jsonMap;
      try {
        jsonMap = jsonDecode(rawMessage);
      } catch (_) {
        // Plain text message received
        await HiveStorageService.saveChatMessage("Peer ($senderId)", rawMessage);
        _loadLocalData();
        NotificationService.showEmergencyNotification("💬 Mesh Text Message Received", rawMessage);
        return;
      }

      // Check if it's a Chat Message JSON or Emergency Alert JSON
      if (jsonMap.containsKey('chat_text')) {
        String msg = jsonMap['chat_text'] ?? '';
        String sender = jsonMap['sender_name'] ?? senderId;
        await HiveStorageService.saveChatMessage(sender, msg);
        _loadLocalData();
        NotificationService.showEmergencyNotification("💬 Mesh Message from $sender", msg);
        return;
      }

      // Emergency Alert JSON
      EmergencyAlert alert = EmergencyAlert.fromJson(jsonMap);

      // Duplicate tracking via local relay log
      if (HiveStorageService.isAlertRelayed(alert.alertId)) {
        return;
      }

      // Save locally
      await HiveStorageService.saveAlert(alert);
      _loadLocalData();

      // Trigger Firebase auto-sync when online
      _triggerFirebaseSync();

      // Trigger heads-up notification and audio siren
      NotificationService.showEmergencyNotification(
        "🆘 EMERGENCY ALERT: ${alert.alertType} (${alert.severity})",
        "${alert.description} | Location: ${alert.location['lat']?.toStringAsFixed(3)}, ${alert.location['lng']?.toStringAsFixed(3)}",
      );
      NotificationService.playSirenSound();

      // Trigger physical deterrent siren & strobe on Raksha IoT Wearable Node and hop ahead via ESP-NOW
      _iotService.triggerHardwareSiren(
        source: "REMOTE_MESH",
        alertId: alert.alertId,
        ttlHops: alert.ttlHops,
      );

      // Show Responder Dialog Screen if not already showing
      if (mounted && !_isAlertModalOpen) {
        _isAlertModalOpen = true;
        ResponderAlertDialog.show(
          context,
          alert: alert,
          onDismiss: () {
            _isAlertModalOpen = false;
            NotificationService.stopSirenSound();
            _iotService.silenceHardware();
          },
          onRespond: (responseText) {
            _isAlertModalOpen = false;
            NotificationService.stopSirenSound();
            _iotService.silenceHardware();
            _sendCustomChatMessage(responseText);
          },
        );
      }

      // Multi-Hop Relay to other peers if TTL > 0
      if (alert.ttlHops > 0) {
        alert.ttlHops -= 1;
        final String relayedJson = jsonEncode(alert.toJson());
        _meshService.broadcastMessage(relayedJson, excludeDeviceId: senderId);
      }
    } catch (_) {}
  }

  Future<void> _triggerSOSBroadcast({
    String type = AppConstants.typeMedical,
    String severity = AppConstants.severityCritical,
    String note = "",
  }) async {
    // 1. Debounce rapid repeat broadcasts (ignore if within 4 seconds)
    final now = DateTime.now();
    if (_lastAlertBroadcastTime != null &&
        now.difference(_lastAlertBroadcastTime!) < const Duration(seconds: 4)) {
      return;
    }
    _lastAlertBroadcastTime = now;

    try {
      final loc = await LocationHelper.getCurrentCoordinates();
      final alertId = "ALERT_${const Uuid().v4().substring(0, 8).toUpperCase()}";

      final alert = EmergencyAlert(
        alertId: alertId,
        senderId: Platform.isAndroid ? "Android_Node" : "Mobile_Node",
        alertType: type,
        severity: severity,
        location: loc,
        description: note.isEmpty ? "🆘 Emergency! Help needed immediately!" : "🆘 $note",
        timestamp: DateTime.now().toIso8601String().substring(0, 19).replaceAll('T', ' '),
        ttlHops: AppConstants.defaultTtlHops,
      );

      await HiveStorageService.saveAlert(alert);
      _loadLocalData();

      // Activate hardware siren on wearable and hop ahead to other IoT nodes
      _iotService.triggerHardwareSiren(
        source: "PHONE_APP",
        alertId: alert.alertId,
        ttlHops: alert.ttlHops,
      );

      // Trigger cloud sync
      _triggerFirebaseSync();

      // Trigger local phone siren audio and heads-up notification
      NotificationService.showEmergencyNotification(
        "🆘 EMERGENCY ALERT: ${alert.alertType} (${alert.severity})",
        "${alert.description} | Location: ${alert.location['lat']?.toStringAsFixed(3)}, ${alert.location['lng']?.toStringAsFixed(3)}",
      );
      NotificationService.playSirenSound();

      final String alertJson = jsonEncode(alert.toJson());
      int sentCount = _meshService.broadcastMessage(alertJson);

      if (mounted && !_isAlertModalOpen) {
        _isAlertModalOpen = true;
        // Prominently display full-screen Emergency Responder Alert Dialog
        ResponderAlertDialog.show(
          context,
          alert: alert,
          onDismiss: () {
            _isAlertModalOpen = false;
            NotificationService.stopSirenSound();
            _iotService.silenceHardware();
          },
          onRespond: (responseText) {
            _isAlertModalOpen = false;
            NotificationService.stopSirenSound();
            _iotService.silenceHardware();
            _sendCustomChatMessage(responseText);
          },
        );
      }
    } catch (_) {}
  }

  void _sendCustomChatMessage(String text) {
    if (text.trim().isEmpty) return;
    final msgObj = {
      'sender_name': Platform.isAndroid ? "My Phone" : "Web User",
      'chat_text': text.trim(),
    };
    final jsonStr = jsonEncode(msgObj);

    HiveStorageService.saveChatMessage("Me", text.trim());
    _loadLocalData();

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      HiveStorageService.saveChatMessage("Peer (Simulated)", "Message received over mesh!");
      _loadLocalData();
    } else {
      _meshService.broadcastMessage(jsonStr);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: "Sync Cloud DB",
            icon: const Icon(Icons.cloud_upload),
            onPressed: _triggerFirebaseSync,
          ),
        ],
      ),
      body: SafeArea(
        child: !_permissionsGranted
            ? _buildPermissionDeniedScreen()
            : _buildMainDashboard(),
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
            const Icon(Icons.warning_amber_rounded, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            const Text(
              "Permissions Required",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _permissionStatus,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red[700],
                foregroundColor: Colors.white,
              ),
              onPressed: _requestPermissionsAndInitMesh,
              icon: const Icon(Icons.refresh),
              label: const Text("Retry Permissions"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainDashboard() {
    return Column(
      children: [
        // Status Ribbon
        Container(
          color: Colors.grey[100],
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Status: ${_meshService.statusMessage}",
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _buildStatusBadge("Advertising", _meshService.isAdvertising),
                  const SizedBox(width: 6),
                  _buildStatusBadge("Discovering", _meshService.isDiscovering),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue[50],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "Connected: ${_meshService.connectedCount}",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.blue[900]),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Scrollable Body Content
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Raksha IoT Hardware Node Section
                IotHardwareCard(
                  iotService: _iotService,
                  onSilencePressed: () {
                    NotificationService.stopSirenSound();
                    _iotService.silenceHardware();
                  },
                ),
                const SizedBox(height: 12),

                // Discovered Mesh Devices Section
                MeshDevicesSection(
                  devices: _meshService.devices,
                  onDeviceAction: (device) => _meshService.inviteOrDisconnect(device),
                ),
                const SizedBox(height: 12),
                const Divider(),

                // Mesh Offline Text Messenger Section
                MeshMessengerBox(
                  chatMessages: _chatMessages,
                  controller: _msgController,
                  onSend: _sendCustomChatMessage,
                ),
                const SizedBox(height: 12),
                const Divider(),

                // Saved SOS Alerts History Section
                SavedAlertsList(
                  savedAlerts: _savedAlerts,
                  onPreloadDemo: () async {
                    await HiveStorageService.preloadDemoDataset();
                    _loadLocalData();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("⚡ Pre-loaded 4 Sample Emergency Alerts for Demo Presentation!"),
                          backgroundColor: Colors.indigo,
                        ),
                      );
                    }
                  },
                  onClear: () async {
                    await HiveStorageService.clearAlerts();
                    _loadLocalData();
                  },
                ),
                const SizedBox(height: 16),

                // Global Emergency SOS Button
                Center(
                  child: Column(
                    children: [
                      const Text(
                        "🆘 Global Emergency SOS",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 105,
                        height: 105,
                        decoration: BoxDecoration(
                          color: Colors.red[700],
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withAlpha(128),
                              blurRadius: 18,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              SosCountdownDialog.show(
                                context,
                                onConfirmed: (type, severity, note) {
                                  _triggerSOSBroadcast(
                                    type: type,
                                    severity: severity,
                                    note: note,
                                  );
                                },
                              );
                            },
                            child: const Icon(
                              Icons.warning_amber_rounded,
                              size: 52,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),

        // Footer
        Container(
          color: Colors.grey[200],
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: const Text(
            "💡 Keep Bluetooth and Location ON\n"
            "✅ P2P Multi-Device Mesh & Firebase Offline Sync Active",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.black54),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(String label, bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? Colors.green : Colors.orange,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
