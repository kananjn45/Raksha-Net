import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';
import '../../data/local/hive_storage_service.dart';
import '../../data/models/emergency_alert.dart';
import '../../services/firebase_sync_service.dart';
import '../../services/hybrid_network_service.dart';
import '../../services/iot_device_service.dart';
import '../../services/mesh_network_service.dart';
import '../../services/notification_service.dart';
import '../dialogs/hackathon_demo_dialog.dart';
import '../dialogs/responder_alert_dialog.dart';
import '../dialogs/sos_countdown_dialog.dart';
import '../widgets/hybrid_status_bar.dart';
import '../widgets/iot_hardware_card.dart';
import '../widgets/mesh_devices_section.dart';
import '../widgets/mesh_messenger_box.dart';
import '../widgets/mesh_topology_card.dart';
import '../widgets/saved_alerts_list.dart';
import '../widgets/tactical_radar_compass_card.dart';

class HomeDashboardScreen extends StatefulWidget {
  final String title;
  const HomeDashboardScreen({super.key, required this.title});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen>
    with SingleTickerProviderStateMixin {
  bool _permissionsGranted = false;
  String _permissionStatus = "Initializing...";

  final MeshNetworkService _meshService = MeshNetworkService();
  final IotDeviceService _iotService = IotDeviceService();
  final HybridNetworkService _hybridService = HybridNetworkService();
  final TextEditingController _msgController = TextEditingController();

  late AnimationController _pulseController;

  List<EmergencyAlert> _savedAlerts = [];
  List<Map<String, String>> _chatMessages = [];
  bool _isAlertModalOpen = false;
  DateTime? _lastAlertBroadcastTime;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _loadLocalData();
    _initIotService();
    _initHybridService();
    _requestPermissionsAndInitMesh();
  }

  @override
  void dispose() {
    _pulseController.dispose();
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

  void _initHybridService() {
    _hybridService.init();
    _hybridService.addListener(() {
      if (mounted) setState(() {});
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
    int synced = await _hybridService.triggerReconnectionFlush();
    if (mounted) {
      _loadLocalData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            synced > 0
                ? "☁️ Successfully synced $synced alert(s) to Firebase Cloud DB!"
                : "☁️ Cloud Database is fully synchronized with offline cache!",
          ),
          backgroundColor: AppTheme.meshGreen700,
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
          _permissionStatus =
              "❌ Permissions Denied. Please enable Location & Bluetooth in settings.";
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
        NotificationService.showEmergencyNotification(
            "💬 Mesh Text Message Received", rawMessage);
        return;
      }

      // Check if it's a Chat Message JSON or Emergency Alert JSON
      if (jsonMap.containsKey('chat_text')) {
        String msg = jsonMap['chat_text'] ?? '';
        String sender = jsonMap['sender_name'] ?? senderId;
        await HiveStorageService.saveChatMessage(sender, msg);
        _loadLocalData();
        NotificationService.showEmergencyNotification(
            "💬 Mesh Message from $sender", msg);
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

      // EDGE CASE 3: Autonomous Mesh-to-Cloud Gateway Bridge
      // If THIS device has internet, it automatically bridges the remote offline victim's packet to Firebase!
      await _hybridService.handleInboundMeshAlertAsGateway(alert);
      _loadLocalData();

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
        alert.relayPath.add("Node_Local");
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
    // Debounce rapid repeat broadcasts (ignore if within 4 seconds)
    final now = DateTime.now();
    if (_lastAlertBroadcastTime != null &&
        now.difference(_lastAlertBroadcastTime!) < const Duration(seconds: 4)) {
      return;
    }
    _lastAlertBroadcastTime = now;

    try {
      final loc = await LocationHelper.getCurrentCoordinates();
      final alertId = "ALERT_${const Uuid().v4().substring(0, 8).toUpperCase()}";
      final isOnline = _hybridService.effectiveOnline;

      final alert = EmergencyAlert(
        alertId: alertId,
        senderId: Platform.isAndroid ? "Android_Node" : "Mobile_Node",
        alertType: type,
        severity: severity,
        location: loc,
        description: note.isEmpty
            ? "🆘 Emergency! Help needed immediately!"
            : "🆘 $note",
        timestamp: DateTime.now()
            .toIso8601String()
            .substring(0, 19)
            .replaceAll('T', ' '),
        ttlHops: AppConstants.defaultTtlHops,
        isSyncedToCloud: isOnline,
        syncTimestamp: isOnline ? DateTime.now().toIso8601String().substring(11, 19) : null,
        gatewayNodeId: isOnline ? "Self_Gateway" : null,
        relayPath: [Platform.isAndroid ? "Android_Node" : "Mobile_Node"],
      );

      // Save locally in Hive
      await HiveStorageService.saveAlert(alert);

      // EDGE CASE 1 & 2: HYBRID QUEUE vs DIRECT CLOUD
      if (isOnline) {
        await FirebaseSyncService.uploadSingleAlert(alert);
        _hybridService.logEvent("☁️ [ONLINE DIRECT] Alert ${alert.alertId} uploaded to Firebase Realtime DB.");
      } else {
        await HiveStorageService.enqueueOfflineAlert(alert);
        _hybridService.logEvent("📦 [OFFLINE MESH] Alert ${alert.alertId} queued in Outbox for future Cloud Hop.");
      }

      _loadLocalData();

      // Activate hardware siren on wearable and hop ahead to other IoT nodes
      _iotService.triggerHardwareSiren(
        source: "PHONE_APP",
        alertId: alert.alertId,
        ttlHops: alert.ttlHops,
      );

      // Trigger local phone siren audio and heads-up notification
      NotificationService.showEmergencyNotification(
        "🆘 EMERGENCY ALERT: ${alert.alertType} (${alert.severity})",
        "${alert.description} | Location: ${alert.location['lat']?.toStringAsFixed(3)}, ${alert.location['lng']?.toStringAsFixed(3)}",
      );
      NotificationService.playSirenSound();

      final String alertJson = jsonEncode(alert.toJson());
      _meshService.broadcastMessage(alertJson);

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
      HiveStorageService.saveChatMessage(
          "Peer (Simulated)", "Message received over mesh!");
      _loadLocalData();
    } else {
      _meshService.broadcastMessage(jsonStr);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.slate100,
      body: !_permissionsGranted
          ? SafeArea(child: _buildPermissionDeniedScreen())
          : Column(
              children: [
                // TopBar with Gradient & Judge Demo Action
                _buildTopBar(),

                // Tactical Hybrid Engine Banner
                HybridStatusBar(
                  hybridService: _hybridService,
                  onOpenDemo: () => HackathonDemoDialog.show(
                    context,
                    hybridService: _hybridService,
                    onTriggerDemoAlert: () {
                      _triggerSOSBroadcast(
                        type: AppConstants.typeSecurity,
                        severity: AppConstants.severityCritical,
                        note: "Hackathon Judge Live Demo Incident Broadcast",
                      );
                    },
                  ),
                ),

                // Mesh Quick Status Ribbon
                _buildMeshQuickStatusRibbon(),

                // Content Area & Fixed SOS Action Footer
                Expanded(
                  child: Stack(
                    children: [
                      // Scrollable Body Content
                      Positioned.fill(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 150),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 1. Interactive P2P Hybrid Mesh Topology Visualizer
                              MeshTopologyCard(hybridService: _hybridService),
                              const SizedBox(height: 14),

                              // 2. Raksha IoT Hardware Node Diagnostics
                              IotHardwareCard(
                                iotService: _iotService,
                                onSilencePressed: () {
                                  NotificationService.stopSirenSound();
                                  _iotService.silenceHardware();
                                },
                              ),
                              const SizedBox(height: 14),

                              // 3. Tactical GIS Incident Map & Compass HUD
                              const TacticalRadarCompassCard(),
                              const SizedBox(height: 14),

                              // 4. Discovered Mesh Devices
                              MeshDevicesSection(
                                devices: _meshService.devices,
                                onDeviceAction: (device) =>
                                    _meshService.inviteOrDisconnect(device),
                              ),
                              const SizedBox(height: 14),

                              // 5. Mesh Offline Messenger
                              MeshMessengerBox(
                                chatMessages: _chatMessages,
                                controller: _msgController,
                                onSend: _sendCustomChatMessage,
                              ),
                              const SizedBox(height: 14),

                              // 6. Saved SOS Alerts (Hive DB) with Hybrid Cloud Indicators
                              SavedAlertsList(
                                savedAlerts: _savedAlerts,
                                onPreloadDemo: () async {
                                  await HiveStorageService.preloadDemoDataset();
                                  _loadLocalData();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                            "⚡ Pre-loaded 4 Sample Emergency Alerts for Demo!"),
                                        backgroundColor:
                                            AppTheme.tacticalIndigo,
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
                        ),
                      ),

                      // Fixed Global SOS Action Footer
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _buildFixedSosFooter(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFFB91C1C),
            Color(0xFFDC2626),
            Color(0xFFEF4444),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Color.fromRGBO(0, 0, 0, 0.12),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        bottom: 10,
        left: 14,
        right: 14,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: Colors.white.withOpacity(0.25), width: 1.2),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Raksha - Women Safety Mesh",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF34D399),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF34D399).withOpacity(0.6),
                              blurRadius: 6,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _hybridService.effectiveOnline
                            ? "Police 112 Gateway • Signal Active"
                            : "P2P Guardian Relay • Deadzone Mesh",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          Row(
            children: [
              // Dedicated Hackathon Judge Pitch Demo Button
              InkWell(
                onTap: () => HackathonDemoDialog.show(
                  context,
                  hybridService: _hybridService,
                  onTriggerDemoAlert: () {
                    _triggerSOSBroadcast(
                      type: AppConstants.typeSecurity,
                      severity: AppConstants.severityCritical,
                      note: "Hackathon Pitch Live Multi-Hop Broadcast",
                    );
                  },
                ),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.amber[400],
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.military_tech_rounded,
                          color: Color(0xFF78350F), size: 14),
                      SizedBox(width: 3),
                      Text(
                        "Demo",
                        style: TextStyle(
                          color: Color(0xFF78350F),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // Firebase Sync Pill
              InkWell(
                onTap: _triggerFirebaseSync,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.25)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _hybridService.isSyncing
                            ? Icons.sync_rounded
                            : Icons.cloud_done_rounded,
                        color: const Color(0xFF6EE7B7),
                        size: 14,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _hybridService.isSyncing ? "Syncing..." : "Synced",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMeshQuickStatusRibbon() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.slate200, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          // Broadcasting Chip
          _buildQuickStatusChip(
            label: "Broadcasting",
            dotColor: const Color(0xFFF59E0B),
            bg: const Color(0xFFFFFBEB),
            borderColor: const Color(0xFFFDE68A),
            textColor: const Color(0xFF92400E),
            isActive: _meshService.isAdvertising,
          ),
          const SizedBox(width: 6),
          // Listening Chip
          _buildQuickStatusChip(
            label: "Listening",
            dotColor: const Color(0xFF0EA5E9),
            bg: const Color(0xFFF0F9FF),
            borderColor: const Color(0xFFBAE6FD),
            textColor: const Color(0xFF0369A1),
            isActive: _meshService.isDiscovering,
          ),
          const Spacer(),
          // Peers Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
            decoration: BoxDecoration(
              color: AppTheme.slate100,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.slate200),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.people_alt_rounded,
                    size: 12, color: AppTheme.meshGreen600),
                const SizedBox(width: 4),
                const Text(
                  "Peers: ",
                  style: TextStyle(
                    fontSize: 10,
                    color: AppTheme.slate600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  "${_meshService.connectedCount} Online",
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.meshGreen700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStatusChip({
    required String label,
    required Color dotColor,
    required Color bg,
    required Color borderColor,
    required Color textColor,
    required bool isActive,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dotColor,
              boxShadow: [
                BoxShadow(
                  color: dotColor.withOpacity(0.5),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFixedSosFooter() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.96),
        border: const Border(
          top: BorderSide(color: AppTheme.slate200, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Elevated Big SOS Button with Concentric Animated Rings
          Transform.translate(
            offset: const Offset(0, -28),
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final val = _pulseController.value;
                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Outer concentric ring 2
                    Transform.scale(
                      scale: 1.0 + (val * 0.45),
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.crimson500
                              .withOpacity((1.0 - val) * 0.25),
                        ),
                      ),
                    ),
                    // Outer concentric ring 1
                    Transform.scale(
                      scale: 0.95 + (((val + 0.35) % 1.0) * 0.35),
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.crimson500.withOpacity(
                              (1.0 - ((val + 0.35) % 1.0)) * 0.32),
                        ),
                      ),
                    ),
                    // The Main SOS Button
                    Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFB91C1C),
                            Color(0xFFDC2626),
                            Color(0xFFEF4444),
                          ],
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                        ),
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFDC2626).withOpacity(0.45),
                            blurRadius: 28,
                            spreadRadius: 2,
                            offset: const Offset(0, 6),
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
                          onLongPress: () {
                            _triggerSOSBroadcast(
                              type: AppConstants.typeSecurity,
                              severity: AppConstants.severityCritical,
                              note: "Direct 2s Global SOS Hold Broadcast!",
                            );
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 32,
                                color: Colors.white,
                              ),
                              SizedBox(height: 1),
                              Text(
                                "EMERGENCY",
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // Prompt Label & Subtext
          Transform.translate(
            offset: const Offset(0, -18),
            child: Column(
              children: [
                const Text(
                  "TAP OR HOLD 2S FOR GLOBAL SOS",
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.crimson700,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Text("💡", style: TextStyle(fontSize: 10)),
                    SizedBox(width: 4),
                    Text(
                      "Keep Bluetooth and Location ",
                      style: TextStyle(fontSize: 9.5, color: AppTheme.slate500),
                    ),
                    Text(
                      "ON",
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.slate700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(Icons.check_circle_rounded,
                        size: 11, color: AppTheme.meshGreen600),
                    SizedBox(width: 4),
                    Text(
                      "Guardian Mesh Hopping & Police 112 Dispatch Active",
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.meshGreen700,
                      ),
                    ),
                  ],
                ),
              ],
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
            const Icon(Icons.warning_amber_rounded,
                size: 64, color: AppTheme.crimson600),
            const SizedBox(height: 16),
            const Text(
              "Permissions Required",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _permissionStatus,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.slate600, fontSize: 13),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.crimson700,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
}
