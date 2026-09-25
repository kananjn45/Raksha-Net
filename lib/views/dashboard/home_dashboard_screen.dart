import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../dialogs/responder_alert_dialog.dart';
import '../widgets/escalation_status_banner.dart';
import '../widgets/gnss_coordinate_card.dart';
import '../widgets/hybrid_status_bar.dart';
import '../widgets/iot_hardware_card.dart';
import '../widgets/mesh_devices_section.dart';
import '../widgets/mesh_messenger_box.dart';
import '../widgets/saved_alerts_list.dart';
import '../../core/utils/geodesic_engine.dart';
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
  String _permissionStatus = "Initializing Women Safety Mesh...";

  final MeshNetworkService _meshService = MeshNetworkService();
  final IotDeviceService _iotService = IotDeviceService();
  final HybridNetworkService _hybridService = HybridNetworkService();
  final TextEditingController _msgController = TextEditingController();

  late AnimationController _pulseController;

  List<EmergencyAlert> _savedAlerts = [];
  List<Map<String, String>> _chatMessages = [];
  bool _isAlertModalOpen = false;
  DateTime? _lastAlertBroadcastTime;
  EmergencyAlert? _activeTargetAlert;

  // GNSS Location State
  GnssLocationData? _currentGnss;
  Timer? _gnssRefreshTimer;
  StreamSubscription<GnssLocationData>? _gnssStreamSub;

  // Hold-to-SOS progress state
  Timer? _holdTimer;
  double _holdProgress = 0.0;
  bool _isHolding = false;

  // Active navigation tab (0: SOS Defense, 1: Radar HUD, 2: Mesh & IoT, 3: Logs)
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _loadLocalData();
    _initIotService();
    _initHybridService();
    _fetchLiveGnss();
    _requestPermissionsAndInitMesh();

    // Periodic GNSS refresh every 10 seconds
    _gnssRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _fetchLiveGnss();
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _holdTimer?.cancel();
    _gnssRefreshTimer?.cancel();
    _gnssStreamSub?.cancel();
    _msgController.dispose();
    _meshService.disposeService();
    _hybridService.disposeService();
    super.dispose();
  }

  void _loadLocalData() {
    setState(() {
      _savedAlerts = HiveStorageService.getSavedAlerts();
      _chatMessages = HiveStorageService.getChatMessages();
      if (_savedAlerts.isNotEmpty && _activeTargetAlert == null) {
        _activeTargetAlert = _savedAlerts.first;
      }
    });
  }

  Future<void> _fetchLiveGnss() async {
    final gnss = await LocationHelper.getCurrentGnssData();
    if (mounted) {
      setState(() {
        _currentGnss = gnss;
      });
    }
  }

  void _initHybridService() {
    _hybridService.init(
      onSilenceAlarms: () {
        _iotService.enterSilentStealthMode(alertId: _hybridService.activeAlertId);
      },
      onBroadcastSilentHop: (alert) {
        _meshService.broadcastSilentEscalatedAlert(alert);
      },
      onEmergencyAckConfirmed: (alertId) {
        _iotService.sendDispatchAckToHardware(alertId);
      },
    );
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
          note: "[Smart Wearable Pendant] $note",
        );
      },
      onReset: () {
        NotificationService.stopSirenSound();
      },
      onSilentMeshRelay: (alertId, hopsLeft) {
        _hybridService.forceImmediateSilentEscalation();
      },
      onEmergencyDispatchAck: (alertId) {
        _hybridService.handleInboundAck(alertId, "ESP32_Radio_Mesh");
        _loadLocalData();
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
                ? "☁️ Successfully dispatched $synced alert(s) to Police 112 Gateway!"
                : "☁️ All local distress records are synchronized with Cloud!",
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
        _iotService.scanAndConnect();

        // Dev 3: Continuous GNSS Satellite Positioning Stream
        if (locationOk) {
          _gnssStreamSub?.cancel();
          _gnssStreamSub = LocationHelper.getPositionStream().listen((gnss) {
            if (mounted) {
              setState(() {
                _currentGnss = gnss;
              });
            }
          });
        }
      } else {
        setState(() {
          _permissionStatus =
              "Please enable Location & Bluetooth permissions to activate the Women Safety Mesh.";
        });
      }
    } catch (e) {
      setState(() {
        _permissionStatus = "Permission check error: $e";
      });
    }
  }

  // Handle incoming mesh data from other phones
  Future<void> _handleReceivedPayload(dynamic data) async {
    try {
      final String rawMessage = data['message'] ?? '';
      final String senderId = data['deviceId'] ?? '';

      Map<String, dynamic> jsonMap;
      try {
        jsonMap = jsonDecode(rawMessage);
      } catch (_) {
        await HiveStorageService.saveChatMessage("Guardian ($senderId)", rawMessage);
        _loadLocalData();
        NotificationService.showEmergencyNotification(
            "💬 Mesh Message Received", rawMessage);
        return;
      }

      if (jsonMap.containsKey('chat_text')) {
        String msg = jsonMap['chat_text'] ?? '';
        String sender = jsonMap['sender_name'] ?? senderId;
        await HiveStorageService.saveChatMessage(sender, msg);
        _loadLocalData();
        NotificationService.showEmergencyNotification(
            "💬 Mesh Message from $sender", msg);
        return;
      }

      // Dev 2: Handle Emergency Dispatch ACK from Gateway Node
      if (jsonMap['type'] == 'EMERGENCY_DISPATCH_ACK') {
        final ackAlertId = jsonMap['ack_alert_id'] ?? '';
        final gatewayNodeId = jsonMap['gateway_node_id'] ?? 'Police_112_Gateway';
        _hybridService.handleInboundAck(ackAlertId, gatewayNodeId);
        _iotService.sendDispatchAckToHardware(ackAlertId);
        _loadLocalData();
        return;
      }

      // Emergency Alert Received via Mesh
      EmergencyAlert alert = EmergencyAlert.fromJson(jsonMap);

      if (HiveStorageService.isAlertRelayed(alert.alertId)) {
        return;
      }

      // --- MATHEMATICAL GEODESIC LOCATION & 3-TIER RADIUS ENGINE ---
      double victimLat = (alert.location['lat'] as num?)?.toDouble() ?? 0.0;
      double victimLng = (alert.location['lng'] as num?)?.toDouble() ?? 0.0;
      bool isCooperativeAnchor = false;

      // Handle victim GNSS failure (e.g. basement, tunnel, elevator)
      if (victimLat == 0.0 || victimLng == 0.0) {
        final refFix = _currentGnss ?? LocationHelper.lastKnownGnss;
        if (refFix != null) {
          final anchored = GeodesicEngine.anchorIndoorTelemetry(
            responderFix: refFix,
            victimPacket: alert.toJson(),
          );
          victimLat = anchored.latitude;
          victimLng = anchored.longitude;
          alert.location['lat'] = victimLat;
          alert.location['lng'] = victimLng;
          alert.gnssAccuracy = anchored.accuracy;
          isCooperativeAnchor = true;
          _hybridService.logEvent(
            "🛰️ [COOPERATIVE ANCHOR] Victim GNSS unavailable. Anchored to local sentinel at ±${anchored.accuracy.toInt()}m.",
          );
        }
      }

      // Compute WGS-84 Great-Circle Haversine Distance & Forward Azimuth Bearing
      GeodesicResult? triage;
      if (_currentGnss != null && victimLat != 0.0 && victimLng != 0.0) {
        triage = LocationHelper.computeTriage(
          responderLat: _currentGnss!.latitude,
          responderLng: _currentGnss!.longitude,
          victimLat: victimLat,
          victimLng: victimLng,
        );
      }

      // GEOFENCE ZONE CLASSIFICATION:
      final zone = triage?.zone ?? GeofenceZone.localResponder;

      // ZONE 3: OUT OF GEOFENCE BOUNDS (> 1500m Hard Boundary)
      if (zone == GeofenceZone.outOfBounds) {
        _hybridService.logEvent(
          "⛔ [GEOFENCE DROP] Alert ${alert.alertId} (${triage?.formattedDistance}) exceeds 1500m ceiling. Suppressing broadcast loop.",
        );
        return; // Drop packet immediately to prevent unbounded mesh storming
      }

      // Save alert to local database
      await HiveStorageService.saveAlert(alert);
      _loadLocalData();

      // HYBRID PRINCIPLE: If this node has internet, act as Police 112 Gateway
      final gatewayUploaded = await _hybridService.handleInboundMeshAlertAsGateway(alert);
      _loadLocalData();

      if (gatewayUploaded) {
        _meshService.broadcastEmergencyAck(
          alert.alertId,
          gatewayNodeId: Platform.isAndroid ? "Android_Gateway_112" : "Mobile_Gateway_112",
        );
      }

      // ZONE 2: SILENT SIPHON (500m - 1500m)
      if (zone == GeofenceZone.silentSiphon) {
        _hybridService.logEvent(
          "🔇 [SILENT SIPHON] Node at ${triage?.formattedDistance} siphoning distress to Police 112 Gateway without siren.",
        );
        NotificationService.showEmergencyNotification(
          "🔇 Silent Siphon Active (${triage?.formattedDistance})",
          "Discreetly relaying ${alert.alertType} to Police 112 Gateway.",
        );
        if (mounted) {
          setState(() {
            _activeTargetAlert = alert;
          });
        }
      }

      // ZONE 1: LOCAL RESPONDER RING (<= 500m)
      if (zone == GeofenceZone.localResponder) {
        if (mounted) {
          setState(() {
            _activeTargetAlert = alert;
          });
        }

        if (!alert.isSilentHop) {
          NotificationService.showEmergencyNotification(
            "🆘 LOCAL DISTRESS (${triage?.formattedDistance ?? 'Nearby'}): ${alert.alertType}",
            "${alert.description} | Bearing: ${triage?.formattedBearing ?? 'Live Vector'}",
          );
          NotificationService.playSirenSound();
          _iotService.triggerHardwareSiren(
            source: "REMOTE_MESH",
            alertId: alert.alertId,
            ttlHops: alert.ttlHops,
          );
        }

        if (mounted && !_isAlertModalOpen) {
          _isAlertModalOpen = true;
          ResponderAlertDialog.show(
            context,
            alert: alert,
            triageResult: triage,
            onDismiss: () {
              _isAlertModalOpen = false;
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
            onRespond: (responseText) {
              _isAlertModalOpen = false;
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
              _hybridService.acknowledgeAlert(alert.alertId, responderName: "Me (Guardian)");
              _sendCustomChatMessage(responseText);
            },
          );
        }
      }

      // Multi-Hop Relay to other peers if TTL > 0 and within Geofence ceiling
      if (alert.ttlHops > 0 && zone != GeofenceZone.outOfBounds) {
        alert.ttlHops -= 1;
        alert.relayPath.add("Node_Relay_${Platform.isAndroid ? 'Android' : 'Mobile'}");
        final String relayedJson = jsonEncode(alert.toJson());
        _meshService.broadcastMessage(relayedJson, excludeDeviceId: senderId);
      }
    } catch (_) {}
  }

  // SOS Distress Trigger
  Future<void> _triggerSOSBroadcast({
    String type = AppConstants.typeHarassment,
    String severity = AppConstants.severityCritical,
    String note = "",
    bool isSilent = false,
  }) async {
    final now = DateTime.now();
    if (_lastAlertBroadcastTime != null &&
        now.difference(_lastAlertBroadcastTime!) < const Duration(seconds: 3)) {
      return;
    }
    _lastAlertBroadcastTime = now;

    try {
      HapticFeedback.heavyImpact();
      final gnss = await LocationHelper.getCurrentGnssData();
      final alertId = "RAKSHA_${const Uuid().v4().substring(0, 8).toUpperCase()}";
      final isOnline = _hybridService.effectiveOnline;

      final alert = EmergencyAlert(
        alertId: alertId,
        senderId: Platform.isAndroid ? "Victim_Android" : "Victim_Mobile",
        alertType: type,
        severity: severity,
        location: gnss.toMap(),
        description: note.isEmpty ? "🆘 Women Safety Emergency! Urgent Help Needed!" : "🆘 $note",
        timestamp: DateTime.now().toIso8601String().substring(0, 19).replaceAll('T', ' '),
        ttlHops: AppConstants.defaultTtlHops,
        isSyncedToCloud: isOnline,
        syncTimestamp: isOnline ? DateTime.now().toIso8601String().substring(11, 19) : null,
        gatewayNodeId: isOnline ? "Direct_Police_112_Gateway" : null,
        relayPath: [Platform.isAndroid ? "Victim_Android" : "Victim_Mobile"],
        escalationPhase: isSilent ? 'SILENT_DEEP_HOP' : 'LOCAL_BYSTANDER',
        isSilentHop: isSilent,
        gnssAccuracy: gnss.accuracy,
        gnssAltitude: gnss.altitude,
      );

      await HiveStorageService.saveAlert(alert);

      // HYBRID PRINCIPLE
      if (isOnline) {
        await FirebaseSyncService.uploadSingleAlert(alert);
        _hybridService.logEvent(
            "☁️ [ONLINE DIRECT] Alert ${alert.alertId} dispatched directly to Police 112 & Women Helpline 1091.");
      } else {
        await HiveStorageService.enqueueOfflineAlert(alert);
        _hybridService.logEvent(
            "📦 [OFFLINE MESH] Alert ${alert.alertId} queued in Outbox. Hopping via nearby bystanders until signal is caught.");
      }

      _loadLocalData();

      // Start 3-5 Minute Escalation Timer (Default 3 minutes / 180s)
      if (isSilent) {
        _hybridService.forceImmediateSilentEscalation();
      } else {
        _hybridService.startEmergencyEscalation(alert, durationSeconds: 180);
      }

      // Audio deterrent siren (unless silent mode)
      if (!isSilent) {
        _iotService.triggerHardwareSiren(
          source: "PHONE_APP",
          alertId: alert.alertId,
          ttlHops: alert.ttlHops,
        );
        NotificationService.showEmergencyNotification(
          "🆘 WOMEN SAFETY DISTRESS ACTIVATED",
          "SOS Beacon broadcasting via mesh. GNSS Coordinates: ${gnss.formattedCoordinates}",
        );
        NotificationService.playSirenSound();
      } else {
        NotificationService.showEmergencyNotification(
          "🔇 SILENT DISCREET SOS ACTIVE",
          "Distress packet transmitting stealthily without siren. GPS: ${gnss.formattedCoordinates}",
        );
      }

      final String alertJson = jsonEncode(alert.toJson());
      _meshService.broadcastMessage(alertJson);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSilent
                ? "🔇 Silent SOS broadcasting stealthily over mesh to Police 112!"
                : "🚨 SOS Beacon Broadcasting via Multi-Hop Mesh to Police 112!",
          ),
          backgroundColor: AppTheme.crimson700,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      debugPrint("SOS Broadcast error: $e");
    }
  }

  // Hold-to-Confirm SOS logic
  void _startSosHold() {
    setState(() {
      _isHolding = true;
      _holdProgress = 0.0;
    });

    _holdTimer?.cancel();
    const tickMs = 40;
    const totalMs = 2000; // 2 seconds hold
    int elapsed = 0;

    _holdTimer = Timer.periodic(const Duration(milliseconds: tickMs), (timer) {
      elapsed += tickMs;
      if (mounted) {
        setState(() {
          _holdProgress = (elapsed / totalMs).clamp(0.0, 1.0);
        });
      }

      if (elapsed >= totalMs) {
        timer.cancel();
        _resetSosHold();
        _triggerSOSBroadcast(
          type: AppConstants.typeHarassment,
          severity: AppConstants.severityCritical,
          note: "Global 2s SOS Triggered! Urgent Assistance Needed!",
        );
      }
    });
  }

  void _resetSosHold() {
    _holdTimer?.cancel();
    if (mounted) {
      setState(() {
        _isHolding = false;
        _holdProgress = 0.0;
      });
    }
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

  void _showEmergencyNumbersSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "National Emergency Helplines",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate900,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildHelplineRow("112", "All-India Emergency Police & ERSS", Icons.local_police_rounded, AppTheme.crimson600),
              const SizedBox(height: 10),
              _buildHelplineRow("1091", "Women in Distress Dedicated Helpline", Icons.support_agent_rounded, const Color(0xFF2563EB)),
              const SizedBox(height: 10),
              _buildHelplineRow("7827170170", "National Commission for Women (NCW 24/7)", Icons.shield_rounded, AppTheme.meshGreen700),
              const SizedBox(height: 10),
              _buildHelplineRow("102", "National Ambulance Emergency", Icons.medical_services_rounded, Colors.orange[800]!),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHelplineRow(String number, String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.slate50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  number,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: AppTheme.slate600),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 18, color: AppTheme.slate500),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: number));
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("📞 Helpline $number copied to dialer!"),
                  backgroundColor: AppTheme.tacticalIndigo,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.slate100,
      body: !_permissionsGranted
          ? SafeArea(child: _buildPermissionDeniedScreen())
          : Column(
              children: [
                // Clean TopBar with Pink & Violet brand gradient
                _buildCleanTopBar(),

                // Tactical Hybrid Engine Banner
                HybridStatusBar(hybridService: _hybridService),

                // Main Tabbed Body (Clean, Compact, Spacious)
                Expanded(
                  child: IndexedStack(
                    index: _selectedTabIndex,
                    children: [
                      _buildSosTab(),
                      _buildRadarTab(),
                      _buildMeshTab(),
                      _buildLogsTab(),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: !_permissionsGranted ? null : _buildBottomNavBar(),
    );
  }

  // -------------------------------------------------------------
  // TAB 0: SOS Defense & Emergency Action Cockpit
  // -------------------------------------------------------------
  Widget _buildSosTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Top Protection Status Card
          _buildProtectionStatusCard(),
          const SizedBox(height: 14),

          // 2. Escalation Countdown / Silent Hop Banner (if active)
          EscalationStatusBanner(
            hybridService: _hybridService,
            onCancelAlert: () {
              _hybridService.cancelEscalation();
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
          ),

          // 3. Central Giant SOS Distress Trigger (Hero Centerpiece)
          _buildCentralSosSection(),
          const SizedBox(height: 20),

          // 4. Quick Emergency Context Chips (2x2 Grid)
          _buildEmergencyContextSection(),
          const SizedBox(height: 16),

          // 5. Immediate Deterrents (3-Column Grid: Siren, Call 112, Share Pin)
          _buildImmediateDeterrentsSection(),
          const SizedBox(height: 16),

          // 6. Quick Tab Switcher Hint
          _buildQuickTabSwitcherHint(),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 1: Tactical Radar HUD, Compass & Satellites
  // -------------------------------------------------------------
  Widget _buildRadarTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. GNSS Satellite Location Card
          GnssCoordinateCard(
            locationData: _currentGnss,
            onRefresh: _fetchLiveGnss,
          ),
          const SizedBox(height: 16),

          // 2. Tactical Geodesic Radar & Vector HUD
          TacticalRadarCompassCard(
            targetLat: (_activeTargetAlert?.location['lat'] as num?)?.toDouble() ?? 28.7585,
            targetLng: (_activeTargetAlert?.location['lng'] as num?)?.toDouble() ?? 77.1093,
            currentLat: _currentGnss?.latitude,
            currentLng: _currentGnss?.longitude,
            locationName: _activeTargetAlert != null
                ? (_activeTargetAlert!.description.isNotEmpty
                    ? _activeTargetAlert!.description
                    : "Emergency Distress Beacon")
                : "Delhi Police 112 Sentinel Anchor",
            alertType: _activeTargetAlert?.alertType ?? "ACTIVE SENTINEL",
            victimId: _activeTargetAlert?.alertId ?? "POLICE_112_DELHI",
            isCooperativeAnchor: (_activeTargetAlert?.gnssAccuracy ?? 0.0) > 50.0,
            onRespond: _activeTargetAlert != null
                ? () {
                    _hybridService.acknowledgeAlert(_activeTargetAlert!.alertId, responderName: "Me (Guardian)");
                    _sendCustomChatMessage("I am responding to your distress beacon! Heading to your coordinates now.");
                  }
                : null,
          ),
          const SizedBox(height: 16),

          // 3. 3-Tier Adaptive Geofence & Silent Siphon Architecture Legend
          _buildGeofenceTriageArchitectureCard(),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 2: Mesh Network & Wearable IoT Pendant
  // -------------------------------------------------------------
  Widget _buildMeshTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Raksha Smart Wearable Pendant Card
          IotHardwareCard(
            iotService: _iotService,
            onSilencePressed: () {
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
          ),
          const SizedBox(height: 16),

          // 2. Nearby Guardians & Responders (Mesh Devices)
          MeshDevicesSection(
            devices: _meshService.devices,
            onDeviceAction: (device) =>
                _meshService.inviteOrDisconnect(device),
          ),
          const SizedBox(height: 16),

          // 3. Mesh Offline Messenger (Canned Women Safety Pings + Chat)
          MeshMessengerBox(
            chatMessages: _chatMessages,
            controller: _msgController,
            onSend: _sendCustomChatMessage,
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 3: Incident History & Cloud Gateway
  // -------------------------------------------------------------
  Widget _buildLogsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Cloud Gateway Status Card
          _buildCloudGatewayCard(),
          const SizedBox(height: 16),

          // 2. Saved Incidents & Delivery Logs
          SavedAlertsList(
            savedAlerts: _savedAlerts,
            onClear: () async {
              await HiveStorageService.clearAlerts();
              _loadLocalData();
            },
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // Bottom Navigation Bar with Pink & Violet Styling
  // -------------------------------------------------------------
  Widget _buildBottomNavBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: AppTheme.slate200, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.violet600.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: NavigationBar(
          height: 64,
          elevation: 0,
          backgroundColor: Colors.white,
          indicatorColor: AppTheme.violet100,
          selectedIndex: _selectedTabIndex,
          onDestinationSelected: (index) {
            setState(() {
              _selectedTabIndex = index;
            });
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.shield_outlined),
              selectedIcon: Icon(Icons.shield_rounded),
              label: "SOS Defense",
            ),
            const NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore_rounded),
              label: "Radar HUD",
            ),
            NavigationDestination(
              icon: _meshService.connectedCount > 0
                  ? Badge.count(
                      count: _meshService.connectedCount,
                      backgroundColor: AppTheme.meshGreen600,
                      child: const Icon(Icons.hub_outlined),
                    )
                  : const Icon(Icons.hub_outlined),
              selectedIcon: _meshService.connectedCount > 0
                  ? Badge.count(
                      count: _meshService.connectedCount,
                      backgroundColor: AppTheme.meshGreen600,
                      child: const Icon(Icons.hub_rounded),
                    )
                  : const Icon(Icons.hub_rounded),
              label: "Mesh & IoT",
            ),
            NavigationDestination(
              icon: _hybridService.pendingOutboxCount > 0
                  ? Badge.count(
                      count: _hybridService.pendingOutboxCount,
                      backgroundColor: AppTheme.rose600,
                      child: const Icon(Icons.history_toggle_off_rounded),
                    )
                  : const Icon(Icons.history_toggle_off_rounded),
              selectedIcon: _hybridService.pendingOutboxCount > 0
                  ? Badge.count(
                      count: _hybridService.pendingOutboxCount,
                      backgroundColor: AppTheme.rose600,
                      child: const Icon(Icons.history_rounded),
                    )
                  : const Icon(Icons.history_rounded),
              label: "Logs",
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // Quick Tab Switcher Hint Pill
  // -------------------------------------------------------------
  Widget _buildQuickTabSwitcherHint() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.slate50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: const [
              Icon(Icons.auto_awesome_rounded, size: 15, color: AppTheme.pink500),
              SizedBox(width: 8),
              Text(
                "Tactical Tools",
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.slate700,
                ),
              ),
            ],
          ),
          Row(
            children: [
              InkWell(
                onTap: () => setState(() => _selectedTabIndex = 1),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    children: const [
                      Icon(Icons.explore_rounded, size: 14, color: AppTheme.violet600),
                      SizedBox(width: 3),
                      Text(
                        "Radar HUD",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.violet600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Text("•", style: TextStyle(color: AppTheme.slate300)),
              const SizedBox(width: 6),
              InkWell(
                onTap: () => setState(() => _selectedTabIndex = 2),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    children: const [
                      Icon(Icons.hub_rounded, size: 14, color: AppTheme.pink600),
                      SizedBox(width: 3),
                      Text(
                        "Mesh & IoT",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.pink600,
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

  // -------------------------------------------------------------
  // Cloud ERSS Gateway Summary Card (Tab 3)
  // -------------------------------------------------------------
  Widget _buildCloudGatewayCard() {
    final isOnline = _hybridService.effectiveOnline;
    final pendingCount = _hybridService.pendingOutboxCount;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(124, 58, 237, 0.04),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isOnline ? AppTheme.meshGreen50 : AppTheme.pink50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isOnline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                      color: isOnline ? AppTheme.meshGreen600 : AppTheme.pink600,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Police 112 Cloud ERSS",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.slate900,
                        ),
                      ),
                      Text(
                        isOnline
                            ? "Connected • Ready to dispatch"
                            : "Offline Queue • Reconnection autoflush",
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isOnline ? AppTheme.meshGreen700 : AppTheme.slate500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              InkWell(
                onTap: _triggerFirebaseSync,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.violet50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.violet200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sync_rounded, size: 14, color: AppTheme.violet700),
                      const SizedBox(width: 4),
                      Text(
                        _hybridService.isSyncing ? "Syncing..." : "Sync Now",
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.violet700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (pendingCount > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.pink50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.pink200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.outbox_rounded, size: 15, color: AppTheme.pink600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "$pendingCount distress beacon(s) queued offline. Dispatches automatically when phone catches signal.",
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.pink900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // Clean Top Header Bar with Pink & Violet Gradient Brand
  // -------------------------------------------------------------
  Widget _buildCleanTopBar() {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        bottom: 10,
        left: 16,
        right: 16,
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
                  gradient: AppTheme.violetPinkGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.violet600.withOpacity(0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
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
                  Row(
                    children: const [
                      Text(
                        "Raksha",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.slate900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(width: 6),
                      Text("•", style: TextStyle(color: AppTheme.slate300)),
                      SizedBox(width: 6),
                      Text(
                        "Women Safety",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.pink600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.meshGreen600,
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.meshGreen600.withOpacity(0.5),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Text(
                        "Zero Cellular Mesh Active",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.meshGreen700,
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
              // Cloud Sync Button
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _hybridService.isSyncing
                      ? Icons.sync_rounded
                      : Icons.cloud_done_rounded,
                  color: _hybridService.isSyncing
                      ? AppTheme.pink600
                      : AppTheme.violet600,
                  size: 22,
                ),
                tooltip: "Sync with Emergency Cloud",
                onPressed: _triggerFirebaseSync,
              ),

              const SizedBox(width: 4),

              // Quick Helpline Dialer
              InkWell(
                onTap: _showEmergencyNumbersSheet,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.pink50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.pink200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.phone_in_talk_rounded,
                          size: 13, color: AppTheme.rose600),
                      SizedBox(width: 4),
                      Text(
                        "112 ERSS",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.rose600,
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

  // -------------------------------------------------------------
  // 1. Top Protection Status Card (from Stitch)
  // -------------------------------------------------------------
  Widget _buildProtectionStatusCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: [
          BoxShadow(
            color: AppTheme.violet600.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.meshGreen50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.meshGreen100),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTheme.meshGreen600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      "Mesh Armed & Ready",
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.meshGreen700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.violet50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.violet200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.cell_wifi_rounded,
                        size: 13, color: AppTheme.violet700),
                    SizedBox(width: 4),
                    Text(
                      "Zero Net Required",
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.violet700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.hub_rounded,
                  size: 18, color: AppTheme.violet600),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "${_meshService.connectedCount} Nearby Device(s) Connected via Bluetooth & Wi-Fi Direct",
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.slate800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Wearable Band Status Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF5FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE9D5FF)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.watch_rounded,
                        size: 16, color: AppTheme.violet600),
                    const SizedBox(width: 6),
                    Text(
                      _iotService.isConnected
                          ? "Raksha Smart Pendant Paired"
                          : "Smart Pendant Ready (Standby)",
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.slate800,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Icon(Icons.battery_charging_full_rounded,
                        size: 14, color: AppTheme.meshGreen600),
                    const SizedBox(width: 3),
                    Text(
                      _iotService.isConnected
                          ? "${_iotService.batteryPercent}%"
                          : "Standby",
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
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

  // -------------------------------------------------------------
  // 3. Central Giant SOS Distress Trigger (Stitch Centerpiece)
  // -------------------------------------------------------------
  Widget _buildCentralSosSection() {
    return Column(
      children: [
        Center(
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final val = _pulseController.value;
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // Outer concentric ring 2: Electric Violet wave
                  Transform.scale(
                    scale: 1.0 + (val * 0.38),
                    child: Container(
                      width: 144,
                      height: 144,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTheme.violet500
                            .withOpacity((1.0 - val) * 0.18),
                      ),
                    ),
                  ),

                  // Outer concentric ring 1: Neon Pink wave
                  Transform.scale(
                    scale: 0.98 + (((val + 0.35) % 1.0) * 0.28),
                    child: Container(
                      width: 132,
                      height: 132,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTheme.pink500.withOpacity(
                            (1.0 - ((val + 0.35) % 1.0)) * 0.24),
                      ),
                    ),
                  ),

                  // Main Big SOS Circular Button with Signature Pink & Violet Gradient
                  GestureDetector(
                    onTapDown: (_) => _startSosHold(),
                    onTapUp: (_) => _resetSosHold(),
                    onTapCancel: () => _resetSosHold(),
                    onTap: () {
                      _triggerSOSBroadcast(
                        type: AppConstants.typeHarassment,
                        severity: AppConstants.severityCritical,
                        note: "Emergency SOS Activated!",
                      );
                    },
                    child: Container(
                      width: 118,
                      height: 118,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppTheme.sosGradient,
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.pink500.withOpacity(0.42),
                            blurRadius: 28,
                            spreadRadius: 3,
                            offset: const Offset(0, 8),
                          ),
                          BoxShadow(
                            color: AppTheme.violet600.withOpacity(0.28),
                            blurRadius: 18,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text(
                            "SOS",
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            "Hold 2s",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),

        const SizedBox(height: 14),

        // Hold Progress Feedback Line with Violet to Pink Gradient
        Container(
          width: 180,
          height: 5,
          decoration: BoxDecoration(
            color: AppTheme.slate200,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 40),
              width: 180 * _holdProgress,
              decoration: BoxDecoration(
                gradient: AppTheme.violetPinkGradient,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Context Note
        const Text(
          "Auto-relays via 5-hop mesh to Police 112 & Women Helpline the moment any phone catches signal.",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            color: AppTheme.slate600,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // 4. Quick Emergency Context Chips (2x2 Grid with Pink/Violet styling)
  // -------------------------------------------------------------
  Widget _buildEmergencyContextSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: const [
            Text(
              "Emergency Context",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.slate900,
              ),
            ),
            Text(
              "Tap to tag & broadcast",
              style: TextStyle(fontSize: 11, color: AppTheme.slate500),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildContextCard(
                icon: Icons.warning_amber_rounded,
                title: "Stalker / Threat",
                subtitle: "Urgent escort",
                iconColor: AppTheme.rose600,
                bgColor: AppTheme.pink50,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeStalking,
                  severity: AppConstants.severityHigh,
                  note: "Stalker / Suspicious Follower Alert!",
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildContextCard(
                icon: Icons.medical_services_rounded,
                title: "Medical Aid",
                subtitle: "First aid need",
                iconColor: AppTheme.violet600,
                bgColor: AppTheme.violet50,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeMedical,
                  severity: AppConstants.severityCritical,
                  note: "Medical Distress & Emergency Aid Needed!",
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildContextCard(
                icon: Icons.personal_injury_rounded,
                title: "Assault / Attack",
                subtitle: "Immediate action",
                iconColor: AppTheme.pink600,
                bgColor: AppTheme.pink50,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeHarassment,
                  severity: AppConstants.severityCritical,
                  note: "Physical Threat & Assault Alert!",
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildContextCard(
                icon: Icons.volume_off_rounded,
                title: "Silent Mode",
                subtitle: "Discreet GPS relay",
                iconColor: AppTheme.violet700,
                bgColor: AppTheme.violet50,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeSecurity,
                  severity: AppConstants.severityHigh,
                  note: "Silent Alert (Discreet Route Tracking)",
                  isSilent: true,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildContextCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color iconColor,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.slate200),
          boxShadow: [
            BoxShadow(
              color: AppTheme.violet600.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 9.5, color: AppTheme.slate500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // 5. Immediate Deterrents Section (3-Column Grid with Pink/Violet styling)
  // -------------------------------------------------------------
  Widget _buildImmediateDeterrentsSection() {
    final isSirenSounding = _iotService.isAlertActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Immediate Deterrents",
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppTheme.slate900,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            // Tool 1: 105dB Siren
            Expanded(
              child: _buildDeterrentTool(
                icon: isSirenSounding
                    ? Icons.volume_off_rounded
                    : Icons.volume_up_rounded,
                title: isSirenSounding ? "Silence" : "Siren (105dB)",
                subtitle: isSirenSounding ? "Stop Alarm" : "Loud Deter",
                iconColor: AppTheme.rose600,
                bgColor: isSirenSounding
                    ? AppTheme.pink100
                    : AppTheme.pink50,
                onTap: () {
                  if (isSirenSounding) {
                    NotificationService.stopSirenSound();
                    _iotService.silenceHardware();
                  } else {
                    NotificationService.playSirenSound();
                    _iotService.triggerHardwareSiren(
                      source: "MANUAL_DETERRENT",
                      alertId: "LOCAL_DETER",
                      ttlHops: 0,
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 8),

            // Tool 2: Call 112
            Expanded(
              child: _buildDeterrentTool(
                icon: Icons.phone_in_talk_rounded,
                title: "Call 112",
                subtitle: "Police ERSS",
                iconColor: AppTheme.violet600,
                bgColor: AppTheme.violet50,
                onTap: _showEmergencyNumbersSheet,
              ),
            ),
            const SizedBox(width: 8),

            // Tool 3: Share Live Pin
            Expanded(
              child: _buildDeterrentTool(
                icon: Icons.share_location_rounded,
                title: "Share Pin",
                subtitle: "Broadcast GPS",
                iconColor: AppTheme.meshGreen700,
                bgColor: AppTheme.meshGreen50,
                onTap: () {
                  final gnss = _currentGnss;
                  final text = gnss != null
                      ? "📍 Live GNSS: ${gnss.formattedCoordinates} (${gnss.formattedAccuracy})\nMap: ${gnss.googleMapsUrl}"
                      : "📍 Emergency GNSS Pin: 28.7585° N, 77.1093° E";
                  Clipboard.setData(ClipboardData(text: text));
                  _sendCustomChatMessage("📍 Shared live GNSS pin: $text");
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("📍 Live GNSS Pin broadcasted over mesh and copied!"),
                      backgroundColor: AppTheme.violet700,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDeterrentTool({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color iconColor,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.slate200),
          boxShadow: [
            BoxShadow(
              color: AppTheme.violet600.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: AppTheme.slate800,
              ),
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 9.5, color: AppTheme.slate500),
            ),
          ],
        ),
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
            const Icon(Icons.shield_outlined,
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
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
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

  // -------------------------------------------------------------
  // 3-Tier Adaptive Geofence & Silent Siphon Architecture
  // -------------------------------------------------------------
  Widget _buildGeofenceTriageArchitectureCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 23, 42, 0.04),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Text("🌐", style: TextStyle(fontSize: 16)),
                  SizedBox(width: 8),
                  Text(
                    "3-Tier Adaptive Radius Architecture",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.meshGreen100,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  "ALGORITHMIC TRIAGE",
                  style: TextStyle(
                    fontSize: 8.5,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppTheme.meshGreen800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Zone 1
          _buildZoneArchitectureRow(
            zoneNumber: "1",
            title: "Local Responder Ring (≤ 500m)",
            badge: "CITIZEN INTERVENTION",
            badgeColor: AppTheme.crimson100,
            badgeTextColor: AppTheme.crimson700,
            description: "Audible 110dB alarm, interactive [RESPOND] dispatch HUD, and continuous compass vector tracking.",
            icon: Icons.notifications_active_rounded,
            iconColor: AppTheme.crimson600,
          ),
          const SizedBox(height: 10),

          // Zone 2
          _buildZoneArchitectureRow(
            zoneNumber: "2",
            title: "Silent Siphon Zone (500m - 1500m)",
            badge: "STEALTH RELAY",
            badgeColor: AppTheme.tacticalIndigoTint,
            badgeTextColor: AppTheme.tacticalIndigo,
            description: "Zero audible sirens to protect bystanders. Siphons packet to Police 112 Cloud and transmits reverse ACK.",
            icon: Icons.wifi_protected_setup_rounded,
            iconColor: AppTheme.tacticalIndigo,
          ),
          const SizedBox(height: 10),

          // Zone 3
          _buildZoneArchitectureRow(
            zoneNumber: "3",
            title: "Hard Geofence Boundary (> 1500m)",
            badge: "STORM CEILING",
            badgeColor: AppTheme.slate100,
            badgeTextColor: AppTheme.slate600,
            description: "Drops packets beyond 1.5 km to prevent runaway broadcast storms and conserve battery mesh airtime.",
            icon: Icons.security_rounded,
            iconColor: AppTheme.slate500,
          ),
        ],
      ),
    );
  }

  Widget _buildZoneArchitectureRow({
    required String zoneNumber,
    required String title,
    required String badge,
    required Color badgeColor,
    required Color badgeTextColor,
    required String description,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.slate900,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 7.5,
                          fontWeight: FontWeight.bold,
                          color: badgeTextColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppTheme.slate600,
                    height: 1.3,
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
