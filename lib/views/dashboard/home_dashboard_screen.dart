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
import '../../services/hybrid_engine_service.dart';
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
  final HybridEngineService _hybridService = HybridEngineService();
  final TextEditingController _msgController = TextEditingController();

  List<EmergencyAlert> _savedAlerts = [];
  List<Map<String, String>> _chatMessages = [];
  bool _isAlertModalOpen = false;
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
            initialNote: "[IoT Wearable] $note",
            initialType: AppConstants.typeSecurity,
            onCancelled: () {
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
            onConfirmed: (type, severity, userNote) {
              _triggerSOSBroadcast(
                type: type,
                severity: severity,
                note: userNote,
              );
            },
          );
        } else {
          _triggerSOSBroadcast(
            type: AppConstants.typeSecurity,
            severity: AppConstants.severityCritical,
            note: "[IoT Wearable] $note",
          );
        }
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

      // Trigger physical deterrent siren & strobe on Raksha IoT Wearable Node
      _iotService.triggerHardwareSiren(source: "REMOTE_MESH");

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

      final String alertJson = jsonEncode(alert.toJson());

      // Execute Dual-Engine Hybrid Broadcast (Simultaneous Cloud + Local P2P Mesh + IoT Siren)
      await _hybridService.dispatchEmergencyAlert(
        alert: alert,
        alertJsonString: alertJson,
      );

      _loadLocalData();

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
    final isOnline = _hybridService.isOnline;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.shield, color: Colors.redAccent, size: 24),
            const SizedBox(width: 8),
            Text(
              widget.title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        actions: [
          // Online / Offline Status Badge
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isOnline ? Colors.green[700] : Colors.amber[800],
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isOnline ? Icons.cloud_done : Icons.cloud_off, size: 14, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  isOnline ? "ONLINE" : "OFFLINE",
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: "Sync Cloud DB",
            icon: const Icon(Icons.sync_rounded),
            onPressed: () async {
              int synced = await _hybridService.syncPendingAlertsToCloud();
              _loadLocalData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(synced > 0
                        ? "☁️ Synced $synced alerts to Firebase Cloud!"
                        : "✅ All alerts are already synced with Cloud!"),
                    backgroundColor: Colors.green[700],
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: !_permissionsGranted
            ? _buildPermissionDeniedScreen()
            : _buildTabContent(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTabIndex,
        onDestinationSelected: (idx) => setState(() => _currentTabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield, color: Colors.red),
            label: "SOS Hub",
          ),
          NavigationDestination(
            icon: Icon(Icons.cell_tower_outlined),
            selectedIcon: Icon(Icons.cell_tower, color: Colors.indigo),
            label: "Mesh Radar",
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble, color: Colors.blue),
            label: "Mesh Chat",
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history, color: Colors.deepOrange),
            label: "Alert Log",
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

  Widget _buildTabContent() {
    switch (_currentTabIndex) {
      case 0:
        return _buildSimpleSosHub();
      case 1:
        return _buildMeshRadarTab();
      case 2:
        return _buildMessengerTab();
      case 3:
        return _buildAlertsTab();
      default:
        return _buildSimpleSosHub();
    }
  }

  Widget _buildSimpleSosHub() {
    final isAlertActive = _iotService.isAlertActive;
    final isOnline = _hybridService.isOnline;
    final isOfflineSimulated = _hybridService.isForceOfflineSimulated;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Simple Network Mode Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isOnline ? Colors.indigo[50] : Colors.amber[50],
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isOnline ? Colors.indigo[200]! : Colors.amber[300]!,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isOnline ? Icons.cell_tower : Icons.wifi_off_rounded,
                  color: isOnline ? Colors.indigo[700] : Colors.amber[900],
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isOnline ? "🌐 Hybrid Mode (Cloud + P2P Mesh)" : "📡 100% Offline P2P Mesh",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isOnline ? Colors.indigo[900] : Colors.amber[950],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isOnline
                            ? "Alerts dispatch to Firebase & nearby peer phones simultaneously."
                            : "No internet. Relaying directly across nearby phone radios.",
                        style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _hybridService.toggleForceOfflineSimulation(!isOfflineSimulated),
                  child: Text(
                    isOfflineSimulated ? "Go Online" : "Test Offline",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isOfflineSimulated ? Colors.green[800] : Colors.red[800],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 2. The Big Prominent Emergency SOS Button
          Text(
            isAlertActive ? "🚨 EMERGENCY ALERT BROADCASTING!" : "🆘 Tap For Emergency SOS",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isAlertActive ? Colors.red[800] : Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Broadcasts GPS coordinates, triggers ESP32 siren & alerts all nearby responders",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 18),

          // Glowing circular button
          Center(
            child: GestureDetector(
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
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red[600],
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withAlpha(isAlertActive ? 180 : 100),
                      blurRadius: isAlertActive ? 28 : 20,
                      spreadRadius: isAlertActive ? 10 : 5,
                    ),
                  ],
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 60,
                      color: Colors.white,
                    ),
                    SizedBox(height: 4),
                    Text(
                      "SOS",
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 3. System Status Overview (3 Clean Feature Cards)
          Row(
            children: [
              // Card 1: ESP32 Band
              Expanded(
                child: _buildSimpleFeatureTile(
                  icon: Icons.watch_outlined,
                  title: "ESP32 Band",
                  status: _iotService.isConnected ? "Armed" : "Scanning",
                  statusColor: _iotService.isConnected ? Colors.green[700]! : Colors.orange[800]!,
                  subtitle: _iotService.isConnected ? "${_iotService.batteryPercent}% Batt" : "Tap to link",
                  onTap: () => setState(() => _currentTabIndex = 1),
                ),
              ),
              const SizedBox(width: 8),
              // Card 2: Mesh Radar
              Expanded(
                child: _buildSimpleFeatureTile(
                  icon: Icons.radar_rounded,
                  title: "Mesh Nodes",
                  status: "${_meshService.connectedCount} Connected",
                  statusColor: _meshService.connectedCount > 0 ? Colors.blue[700]! : Colors.grey[700]!,
                  subtitle: "Nearby Phones",
                  onTap: () => setState(() => _currentTabIndex = 1),
                ),
              ),
              const SizedBox(width: 8),
              // Card 3: Cloud Sync
              Expanded(
                child: _buildSimpleFeatureTile(
                  icon: Icons.cloud_done_outlined,
                  title: "Cloud Sync",
                  status: _hybridService.pendingSyncCount == 0 ? "Synced" : "${_hybridService.pendingSyncCount} Pending",
                  statusColor: _hybridService.pendingSyncCount == 0 ? Colors.green[700]! : Colors.amber[800]!,
                  subtitle: "Firebase DB",
                  onTap: () => setState(() => _currentTabIndex = 3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 4. Quick Presentation & Test Action Controls
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "⚡ Quick Feature Tests & Controls",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        ),
                        onPressed: () {
                          _iotService.simulateHardwareTrigger(IotTriggerSource.button);
                        },
                        icon: const Icon(Icons.touch_app, size: 16),
                        label: const Text("Test Button SOS", style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        ),
                        onPressed: () {
                          _iotService.simulateHardwareTrigger(IotTriggerSource.scream);
                        },
                        icon: const Icon(Icons.mic, size: 16),
                        label: const Text("Test Scream Sensor", style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                ),
                if (isAlertActive) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red[700],
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        NotificationService.stopSirenSound();
                        _iotService.silenceHardware();
                      },
                      icon: const Icon(Icons.volume_off),
                      label: const Text("🔕 SILENCE ACTIVE ALARM & SIREN"),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleFeatureTile({
    required IconData icon,
    required String title,
    required String status,
    required Color statusColor,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(8),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, size: 24, color: statusColor),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              status,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(fontSize: 9, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeshRadarTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IotHardwareCard(
            iotService: _iotService,
            onSilencePressed: () {
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
          ),
          const SizedBox(height: 12),
          MeshDevicesSection(
            devices: _meshService.devices,
            onDeviceAction: (device) => _meshService.inviteOrDisconnect(device),
          ),
        ],
      ),
    );
  }

  Widget _buildMessengerTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: MeshMessengerBox(
        chatMessages: _chatMessages,
        controller: _msgController,
        onSend: _sendCustomChatMessage,
      ),
    );
  }

  Widget _buildAlertsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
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
        ],
      ),
    );
  }
}
