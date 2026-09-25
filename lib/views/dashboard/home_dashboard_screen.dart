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
import '../dialogs/ble_scanner_dialog.dart';
import '../dialogs/responder_alert_dialog.dart';
import '../widgets/escalation_status_banner.dart';
import '../widgets/gnss_coordinate_card.dart';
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

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  bool _permissionsGranted = false;
  String _permissionStatus = "Initializing Women Safety Mesh...";

  final MeshNetworkService _meshService = MeshNetworkService();
  final IotDeviceService _iotService = IotDeviceService();
  final HybridNetworkService _hybridService = HybridNetworkService();
  final TextEditingController _msgController = TextEditingController();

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

  void _showNetworkModeSheet() {
    final isOnline = _hybridService.effectiveOnline;
    final pendingCount = _hybridService.pendingOutboxCount;
    final meshCount = _meshService.connectedCount;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.slate300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isOnline ? AppTheme.meshGreen50 : AppTheme.violet50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isOnline ? AppTheme.meshGreen200 : AppTheme.violet200,
                        ),
                      ),
                      child: Icon(
                        isOnline ? Icons.cloud_done_rounded : Icons.hub_rounded,
                        color: isOnline ? AppTheme.meshGreen700 : AppTheme.violet700,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isOnline
                                ? "Hybrid Cloud Gateway Active"
                                : "Zero-Cellular Mesh Active",
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.slate900,
                            ),
                          ),
                          Text(
                            isOnline
                                ? "Direct Police 112 Cloud ERSS Uplink"
                                : "100% Offline BLE & Wi-Fi Direct Mesh",
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.slate500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.slate50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.slate200),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Nearby Mesh Peers",
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.slate700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            "$meshCount Connected",
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.violet700,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16, color: AppTheme.slate200),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Offline Outbox Beacons",
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.slate700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            pendingCount > 0 ? "$pendingCount Queued" : "Clean (0 Queued)",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: pendingCount > 0 ? AppTheme.rose600 : AppTheme.meshGreen700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.violet600,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _triggerFirebaseSync();
                    },
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      _hybridService.isSyncing
                          ? "Syncing with Cloud..."
                          : "Sync with Police 112 Cloud",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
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
                // Clean Unified TopBar with Interactive Status Pills
                _buildCleanTopBar(),

                // Main Tabbed Body (Spacious & Clean)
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
  // TAB 0: SOS Defense Cockpit (Spacious, Fast, Anti-Slop)
  // -------------------------------------------------------------
  Widget _buildSosTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Escalation Status Banner (only shown if an alert is active or counting down)
          EscalationStatusBanner(
            hybridService: _hybridService,
            onCancelAlert: () {
              _hybridService.cancelEscalation();
              NotificationService.stopSirenSound();
              _iotService.silenceHardware();
            },
          ),

          const SizedBox(height: 12),

          // 2. Central Tactile SOS Distress Button
          _buildCentralSosSection(),

          const SizedBox(height: 28),

          // 3. Quick Emergency Context Tags (4-column compact squircle strip)
          _buildEmergencyContextSection(),

          const SizedBox(height: 24),

          // 4. Immediate Deterrents Dock (3 actions: Siren, Call 112, Share Pin)
          _buildImmediateDeterrentsSection(),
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
  // -------------------------------------------------------------
  // Clean Unified Top Header Bar with Interactive Symbol Pills
  // -------------------------------------------------------------
  Widget _buildCleanTopBar() {
    final isOnline = _hybridService.effectiveOnline;
    final isPendantConnected = _iotService.isConnected;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.slate200, width: 0.8),
        ),
      ),
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 6,
        bottom: 8,
        left: 16,
        right: 16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Raksha Brand Logo & Tag
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: AppTheme.violetPinkGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Text(
                    "RAKSHA",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.slate900,
                      letterSpacing: 0.8,
                    ),
                  ),
                  Text(
                    "WOMEN SAFETY MESH",
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.pink600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Right: 3 Space-Saving Interactive Symbol Pills
          Row(
            children: [
              // Pill 1: Network / Mesh Status Pill
              InkWell(
                onTap: _showNetworkModeSheet,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: isOnline ? AppTheme.meshGreen50 : AppTheme.violet50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isOnline ? AppTheme.meshGreen200 : AppTheme.violet200,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOnline ? Icons.cloud_done_rounded : Icons.hub_rounded,
                        size: 13,
                        color: isOnline ? AppTheme.meshGreen700 : AppTheme.violet700,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isOnline ? "Online" : "${_meshService.connectedCount} Mesh",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: isOnline ? AppTheme.meshGreen800 : AppTheme.violet800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // Pill 2: Hardware Pendant Pill
              InkWell(
                onTap: () => BleScannerDialog.show(context),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: isPendantConnected ? const Color(0xFFFDF4FF) : AppTheme.slate100,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isPendantConnected ? const Color(0xFFF0ABFC) : AppTheme.slate200,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPendantConnected ? Icons.watch_rounded : Icons.watch_outlined,
                        size: 13,
                        color: isPendantConnected ? AppTheme.pink600 : AppTheme.slate600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isPendantConnected ? "${_iotService.batteryPercent}%" : "Pendant",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: isPendantConnected ? AppTheme.pink700 : AppTheme.slate600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // Pill 3: Direct 112 Helpline Pill
              InkWell(
                onTap: _showEmergencyNumbersSheet,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.rose50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.rose200, width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.phone_in_talk_rounded, size: 13, color: AppTheme.rose600),
                      SizedBox(width: 4),
                      Text(
                        "112",
                        style: TextStyle(
                          fontSize: 10.5,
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
  // Central Tactile SOS Distress Button (Spacious, Anti-Slop)
  // -------------------------------------------------------------
  Widget _buildCentralSosSection() {
    return Column(
      children: [
        Center(
          child: GestureDetector(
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
            child: AnimatedScale(
              scale: _isHolding ? 0.94 : 1.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeInOutCubic,
              child: SizedBox(
                width: 140,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Dynamic Hold Progress Indicator on Rim
                    if (_isHolding)
                      SizedBox(
                        width: 138,
                        height: 138,
                        child: CircularProgressIndicator(
                          value: _holdProgress,
                          strokeWidth: 4,
                          strokeCap: StrokeCap.round,
                          backgroundColor: AppTheme.pink100,
                          valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.pink600),
                        ),
                      ),

                    // Commanding Solid SOS Trigger Centerpiece
                    Container(
                      width: 124,
                      height: 124,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppTheme.sosGradient,
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.pink500.withOpacity(0.32),
                            blurRadius: 22,
                            spreadRadius: 1,
                            offset: const Offset(0, 8),
                          ),
                          BoxShadow(
                            color: AppTheme.violet600.withOpacity(0.20),
                            blurRadius: 14,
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
                              letterSpacing: 0.5,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            "HOLD 2s",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white70,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 14),

        // Clean, Reassuring Micro-Status Line
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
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
              "Mesh relay armed • Automatic 5-hop emergency dispatch",
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.slate600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // Quick Emergency Context Tags (4-Column Compact Squircle Strip)
  // -------------------------------------------------------------
  Widget _buildEmergencyContextSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "EMERGENCY TAGS",
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.slate500,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildContextTagItem(
                icon: Icons.warning_amber_rounded,
                label: "Threat",
                color: AppTheme.rose600,
                bgColor: AppTheme.pink50,
                borderColor: AppTheme.pink200,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeStalking,
                  severity: AppConstants.severityHigh,
                  note: "Stalker / Threat Alert!",
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildContextTagItem(
                icon: Icons.medical_services_rounded,
                label: "Medical",
                color: AppTheme.violet600,
                bgColor: AppTheme.violet50,
                borderColor: AppTheme.violet200,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeMedical,
                  severity: AppConstants.severityCritical,
                  note: "Medical Emergency!",
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildContextTagItem(
                icon: Icons.personal_injury_rounded,
                label: "Assault",
                color: AppTheme.pink600,
                bgColor: AppTheme.pink50,
                borderColor: AppTheme.pink200,
                onTap: () => _triggerSOSBroadcast(
                  type: AppConstants.typeHarassment,
                  severity: AppConstants.severityCritical,
                  note: "Assault / Physical Threat!",
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildContextTagItem(
                icon: Icons.volume_off_rounded,
                label: "Silent",
                color: AppTheme.tacticalIndigo,
                bgColor: AppTheme.violet50,
                borderColor: AppTheme.violet200,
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

  Widget _buildContextTagItem({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.slate200),
          boxShadow: const [
            BoxShadow(
              color: Color.fromRGBO(15, 23, 42, 0.03),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 0.8),
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppTheme.slate800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // Immediate Deterrents Dock (3-Action Clean Horizontal Dock)
  // -------------------------------------------------------------
  Widget _buildImmediateDeterrentsSection() {
    final isSirenSounding = _iotService.isAlertActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "QUICK ACTIONS",
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.slate500,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.slate200),
            boxShadow: const [
              BoxShadow(
                color: Color.fromRGBO(15, 23, 42, 0.03),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              // Action 1: Siren
              Expanded(
                child: InkWell(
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
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isSirenSounding ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                          color: isSirenSounding ? AppTheme.rose600 : AppTheme.pink600,
                          size: 19,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isSirenSounding ? "Silence" : "Siren",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: isSirenSounding ? AppTheme.rose600 : AppTheme.slate800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 28, color: AppTheme.slate200),
              // Action 2: Call 112
              Expanded(
                child: InkWell(
                  onTap: _showEmergencyNumbersSheet,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.phone_in_talk_rounded, color: AppTheme.rose600, size: 18),
                        SizedBox(width: 6),
                        Text(
                          "Call 112",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.slate800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 28, color: AppTheme.slate200),
              // Action 3: Share Pin
              Expanded(
                child: InkWell(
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
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.share_location_rounded, color: AppTheme.meshGreen700, size: 18),
                        SizedBox(width: 6),
                        Text(
                          "Share Pin",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.slate800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
}
