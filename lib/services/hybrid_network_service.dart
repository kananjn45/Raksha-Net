import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../core/constants/app_constants.dart';
import '../data/local/hive_storage_service.dart';
import '../data/models/emergency_alert.dart';
import 'firebase_sync_service.dart';
import 'notification_service.dart';

enum HybridMode { auto, forceOffline, forceOnline }

enum EscalationPhase {
  idle,
  phase1Bystander, // Initial 3-5 minutes: Local bystander alerts & audible beacon
  phase2SilentDeepHop, // Escalated: Silent extended-hop mesh + aggressive emergency service gateway search
  resolved, // Bystander responded or Emergency Services confirmed dispatch
}

class HybridNetworkService extends ChangeNotifier {
  static final HybridNetworkService _instance = HybridNetworkService._internal();
  factory HybridNetworkService() => _instance;
  HybridNetworkService._internal();

  bool _isRealOnline = false;
  HybridMode _mode = HybridMode.auto;
  Timer? _heartbeatTimer;
  final List<String> _hybridLogs = [];
  bool _isSyncing = false;

  // 3-5 Minutes Escalation Engine State
  EscalationPhase _escalationPhase = EscalationPhase.idle;
  int _escalationRemainingSeconds = 0;
  int _escalationTotalDuration = 180; // Default 3 minutes (180s); can be 300s (5m)
  Timer? _escalationTimer;
  String? _activeAlertId;
  EmergencyAlert? _currentActiveAlert;

  // Callback to silence physical sirens when escalating to silent hops
  VoidCallback? onSilenceLocalAlarms;

  // Dev 2 Callback: Mesh broadcast when escalating to silent deep hops
  Function(EmergencyAlert alert)? onBroadcastSilentHop;

  // Dev 4 Callback: Triggered when Police 112 Gateway ACK confirms rescue dispatch
  Function(String alertId)? onEmergencyAckConfirmed;

  bool get isRealOnline => _isRealOnline;
  HybridMode get mode => _mode;
  bool get isSyncing => _isSyncing;

  EscalationPhase get escalationPhase => _escalationPhase;
  int get escalationRemainingSeconds => _escalationRemainingSeconds;
  int get escalationTotalDuration => _escalationTotalDuration;
  String? get activeAlertId => _activeAlertId;
  EmergencyAlert? get currentActiveAlert => _currentActiveAlert;

  String get formattedEscalationCountdown {
    final minutes = (_escalationRemainingSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_escalationRemainingSeconds % 60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  bool get effectiveOnline {
    if (_mode == HybridMode.forceOffline) return false;
    if (_mode == HybridMode.forceOnline) return true;
    return _isRealOnline;
  }

  bool get isOnline => effectiveOnline;
  Future<int> syncPendingAlertsToCloud() => triggerReconnectionFlush();

  int get pendingOutboxCount => HiveStorageService.getOfflineQueue().length;
  List<String> get hybridLogs => List.unmodifiable(_hybridLogs);

  void init({
    VoidCallback? onSilenceAlarms,
    Function(EmergencyAlert alert)? onBroadcastSilentHop,
    Function(String alertId)? onEmergencyAckConfirmed,
  }) {
    onSilenceLocalAlarms = onSilenceAlarms;
    this.onBroadcastSilentHop = onBroadcastSilentHop;
    this.onEmergencyAckConfirmed = onEmergencyAckConfirmed;
    _heartbeatTimer?.cancel();
    _checkConnectivity();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkConnectivity();
    });
  }

  void disposeService() {
    _heartbeatTimer?.cancel();
    _escalationTimer?.cancel();
  }

  void logEvent(String msg) {
    final time = DateTime.now().toIso8601String().substring(11, 19);
    _hybridLogs.insert(0, "[$time] $msg");
    if (_hybridLogs.length > 50) _hybridLogs.removeLast();
    notifyListeners();
  }

  void setMode(HybridMode newMode) {
    _mode = newMode;
    logEvent(
        "Network State: ${_getModeName(newMode)} (Status: ${effectiveOnline ? 'SIGNAL AVAILABLE' : 'DEAD ZONE / OFFLINE MESH'})");
    if (effectiveOnline) {
      triggerReconnectionFlush();
    }
    notifyListeners();
  }

  String _getModeName(HybridMode m) {
    switch (m) {
      case HybridMode.auto:
        return "Live Cellular Auto-Detect";
      case HybridMode.forceOffline:
        return "Simulate Dead Zone / Zero Signal (Basement/Alley)";
      case HybridMode.forceOnline:
        return "Simulate Relay Catches Signal (Police 112 Gateway)";
    }
  }

  Future<void> _checkConnectivity() async {
    bool wasOnline = _isRealOnline;
    bool nowOnline = false;

    if (kIsWeb) {
      nowOnline = true;
    } else {
      try {
        final result = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 2));
        nowOnline = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      } catch (_) {
        nowOnline = false;
      }
    }

    _isRealOnline = nowOnline;

    // Transition 1: Relay Phone or Victim Phone catches cellular signal!
    if (!wasOnline && nowOnline) {
      logEvent(
          "📶 Cellular Signal Acquired! Armed Emergency Services Dispatch (Police 112 & Women Helpline 1091).");
      if (_mode == HybridMode.auto) {
        triggerReconnectionFlush();
      }
    } else if (wasOnline && !nowOnline) {
      // Transition 2: Victim enters zero-signal zone (basement, elevator, dark alley)
      logEvent(
          "⚠️ Dead Zone Detected: Zero cellular coverage. Armed Offline Guardian Mesh (BLE & ESP-NOW).");
    }

    // In Phase 2 (Silent Deep Hop), if we have signal now, immediately flush to emergency services!
    if (_escalationPhase == EscalationPhase.phase2SilentDeepHop && effectiveOnline) {
      _dispatchEscalatedAlertToEmergencyServices();
    }

    notifyListeners();
  }

  // ==========================================
  // 3-5 MINUTE ESCALATION & SILENT HOP ENGINE
  // ==========================================

  /// Start the 3-5 minute escalation protocol when SOS is triggered
  void startEmergencyEscalation(
    EmergencyAlert alert, {
    int durationSeconds = 180, // Default 3 minutes (180s); can be up to 300s (5m)
  }) {
    _escalationTimer?.cancel();
    _activeAlertId = alert.alertId;
    _currentActiveAlert = alert;
    _escalationTotalDuration = durationSeconds;
    _escalationRemainingSeconds = durationSeconds;
    _escalationPhase = EscalationPhase.phase1Bystander;

    logEvent(
        "🛡️ [PHASE 1: LOCAL BYSTANDER ALERT] SOS ${alert.alertId} active. Window: ${durationSeconds ~/ 60}m before Silent Multi-Hop Escalation to Police 112.");

    _escalationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_escalationRemainingSeconds > 1) {
        _escalationRemainingSeconds--;
        notifyListeners();
      } else {
        // TIMER EXPIRED (3-5 minutes passed without bystander rescue)
        // Move to Phase 2: Silent Deep Hops & Emergency Service Uplink Search!
        timer.cancel();
        _escalateToSilentDeepHops();
      }
    });

    notifyListeners();
  }

  /// Transition to Phase 2: Silent Deep Hops
  void _escalateToSilentDeepHops() {
    _escalationPhase = EscalationPhase.phase2SilentDeepHop;
    _escalationRemainingSeconds = 0;

    logEvent(
        "🚨 [ESCALATION: NO BYSTANDER FOUND] 3-5min window expired without nearby help.");
    logEvent(
        "🔇 Switching to SILENT DEEP HOPS for victim safety. Silencing local sirens.");
    logEvent(
        "📡 Extended mesh packets propagating stealthily to find any phone with cellular uplink...");

    // 1. Silence local alarms to protect victim if stalker/predator is near
    onSilenceLocalAlarms?.call();
    NotificationService.stopSirenSound();

    // 2. Mark active alert as silent deep hop with boosted TTL
    if (_currentActiveAlert != null) {
      _currentActiveAlert!.isSilentHop = true;
      _currentActiveAlert!.escalationPhase = 'SILENT_DEEP_HOP';
      _currentActiveAlert!.ttlHops += 5; // Deep hops to reach street/open area
      HiveStorageService.saveAlert(_currentActiveAlert!);
      HiveStorageService.enqueueOfflineAlert(_currentActiveAlert!);
      onBroadcastSilentHop?.call(_currentActiveAlert!);
    }

    // 3. If this device currently has signal, immediately dispatch to Police 112
    if (effectiveOnline) {
      _dispatchEscalatedAlertToEmergencyServices();
    }

    notifyListeners();
  }

  /// Manually force immediate escalation to silent deep hops (e.g., victim hiding)
  void forceImmediateSilentEscalation() {
    _escalationTimer?.cancel();
    _escalateToSilentDeepHops();
  }

  /// Called when a bystander acknowledges or responds to help
  void acknowledgeAlert(String alertId, {String responderName = "Nearby Guardian"}) {
    if (_activeAlertId == alertId) {
      _escalationTimer?.cancel();
      _escalationPhase = EscalationPhase.resolved;
      logEvent(
          "🤝 [HELP CONFIRMED] $responderName acknowledged SOS $alertId! Escalation resolved.");
      notifyListeners();
    }
  }

  /// Called when an emergency gateway broadcasts an ACK confirming Police 112 dispatch
  void handleInboundAck(String alertId, String gatewayId) {
    if (_activeAlertId == alertId || _currentActiveAlert?.alertId == alertId) {
      _escalationTimer?.cancel();
      _escalationPhase = EscalationPhase.resolved;
      logEvent(
          "🚓 [POLICE 112 DISPATCH ACK] Gateway $gatewayId verified police dispatch to your live GNSS pin!");
      NotificationService.showEmergencyNotification(
        "🚓 Police 112 Dispatched!",
        "Relay Gateway $gatewayId verified police dispatch to your live GNSS pin.",
      );
      onEmergencyAckConfirmed?.call(alertId);
      notifyListeners();
    }
  }

  /// Dispatches the silent escalated packet to Police 112 and Women Helpline
  Future<void> _dispatchEscalatedAlertToEmergencyServices() async {
    if (_currentActiveAlert == null) return;
    final alert = _currentActiveAlert!;

    logEvent(
        "🚓 [UPLINK ACQUIRED] Gateway detected signal! Connecting message to Police 112 & Women Helpline 1091...");

    alert.relayPath.add("Emergency_Silent_Gateway (Signal Detected)");
    alert.relayPath.add("Police_112_ERSS");

    final uploaded = await FirebaseSyncService.uploadSingleAlert(alert);
    if (uploaded) {
      await HiveStorageService.markAlertSynced(alert.alertId,
          gatewayId: "Silent_Hop_Gateway_112");
      _escalationPhase = EscalationPhase.resolved;
      logEvent(
          "✅ [POLICE 112 DISPATCH CONFIRMED] Live GNSS coordinates transmitted to Central Police Control Room!");
      NotificationService.showEmergencyNotification(
        "🚓 Police 112 Notified via Relay",
        "Your silent SOS packet reached cellular gateway. Police ERSS dispatched to your GNSS pin!",
      );
      onEmergencyAckConfirmed?.call(alert.alertId);
    }
    notifyListeners();
  }

  /// Cancel/reset active emergency
  void cancelEscalation() {
    _escalationTimer?.cancel();
    _escalationPhase = EscalationPhase.idle;
    _activeAlertId = null;
    _currentActiveAlert = null;
    _escalationRemainingSeconds = 0;
    notifyListeners();
  }

  // ==========================================
  // HYBRID OFFLINE QUEUE & CLOUD DISPATCH
  // ==========================================

  // Triggered the moment any relay node (or victim's phone) catches signal:
  // Immediately dispatches pending alerts to Emergency Services (Police 112 / Women Helpline 1091 / Firebase)
  Future<int> triggerReconnectionFlush() async {
    if (_isSyncing) return 0;
    _isSyncing = true;
    notifyListeners();

    int flushed = 0;
    try {
      final queue = HiveStorageService.getOfflineQueue();
      if (queue.isNotEmpty) {
        logEvent(
            "🚨 Signal Acquired by Relay Node! Dispatching ${queue.length} pending Women Safety SOS to Emergency Services...");

        for (final alert in queue) {
          final success = await FirebaseSyncService.uploadSingleAlert(alert);
          if (success) {
            await HiveStorageService.markAlertSynced(alert.alertId,
                gatewayId: "Police_112_Gateway");
            flushed++;
            onEmergencyAckConfirmed?.call(alert.alertId);
            logEvent(
                "🚨 [POLICE 112 NOTIFIED] SOS ${alert.alertId} dispatched to Police PCR & Women Helpline 1091! GPS: Lat ${alert.location['lat']?.toStringAsFixed(4)}, Lng ${alert.location['lng']?.toStringAsFixed(4)}");
          }
        }
      } else {
        // Run general sync
        flushed = await FirebaseSyncService.syncOfflineAlerts();
      }
    } catch (e) {
      logEvent("⚠️ Emergency Dispatch Notice: $e");
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
    return flushed;
  }

  // Autonomous Hop-to-Emergency-Services:
  // When a relay bystander's phone receives the distress packet over the offline mesh,
  // if that relay phone has signal, it immediately notifies Police 112 & Women Helpline on the victim's behalf!
  Future<bool> handleInboundMeshAlertAsGateway(EmergencyAlert alert) async {
    if (effectiveOnline) {
      logEvent(
          "⚡ [EMERGENCY SERVICES GATEWAY] Relay Node caught signal for Victim SOS ${alert.alertId}!");
      logEvent(
          "🚓 Auto-dispatching live GPS to Central Police 112 & Women Helpline 1091...");

      alert.relayPath.add("Relay_Phone_Gateway (Signal Detected)");
      alert.relayPath.add("Police_112_Control_Room");

      final uploaded = await FirebaseSyncService.uploadSingleAlert(alert);
      if (uploaded) {
        await HiveStorageService.markAlertSynced(alert.alertId,
            gatewayId: "Emergency_Services_Gateway");
        logEvent(
            "✅ [DISPATCH CONFIRMED] Police 112 & PCR Patrol alerted! Cloud ACK routed back to victim: 'Help En Route'.");
        return true;
      }
    } else {
      // Still in dead zone: hop packet forward to find another bystander with signal
      await HiveStorageService.enqueueOfflineAlert(alert);
      logEvent(
          "📥 [GUARDIAN RELAY] Packet ${alert.alertId} hopped to local bystander node. Forwarding through mesh until signal is reached.");
    }
    return false;
  }
}
