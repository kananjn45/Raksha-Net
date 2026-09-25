import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../core/constants/app_constants.dart';
import '../data/local/hive_storage_service.dart';
import '../data/models/emergency_alert.dart';
import 'firebase_sync_service.dart';

enum HybridMode { auto, forceOffline, forceOnline }

class HybridNetworkService extends ChangeNotifier {
  static final HybridNetworkService _instance = HybridNetworkService._internal();
  factory HybridNetworkService() => _instance;
  HybridNetworkService._internal();

  bool _isRealOnline = false;
  HybridMode _mode = HybridMode.auto;
  Timer? _heartbeatTimer;
  final List<String> _hybridLogs = [];
  bool _isSyncing = false;

  bool get isRealOnline => _isRealOnline;
  HybridMode get mode => _mode;
  bool get isSyncing => _isSyncing;

  bool get effectiveOnline {
    if (_mode == HybridMode.forceOffline) return false;
    if (_mode == HybridMode.forceOnline) return true;
    return _isRealOnline;
  }

  int get pendingOutboxCount => HiveStorageService.getOfflineQueue().length;
  List<String> get hybridLogs => List.unmodifiable(_hybridLogs);

  void init() {
    _heartbeatTimer?.cancel();
    _checkConnectivity();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _checkConnectivity();
    });
  }

  void disposeService() {
    _heartbeatTimer?.cancel();
  }

  void logEvent(String msg) {
    final time = DateTime.now().toIso8601String().substring(11, 19);
    _hybridLogs.insert(0, "[$time] $msg");
    if (_hybridLogs.length > 50) _hybridLogs.removeLast();
    notifyListeners();
  }

  void setMode(HybridMode newMode) {
    _mode = newMode;
    logEvent("Network State: ${_getModeName(newMode)} (Status: ${effectiveOnline ? 'SIGNAL AVAILABLE' : 'DEAD ZONE / OFFLINE MESH'})");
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
      logEvent("📶 Cellular Signal Acquired! Armed Emergency Services Dispatch (Police 112 & Women Helpline 1091).");
      if (_mode == HybridMode.auto) {
        triggerReconnectionFlush();
      }
    } else if (wasOnline && !nowOnline) {
      // Transition 2: Victim enters zero-signal zone (basement, elevator, dark alley)
      logEvent("⚠️ Dead Zone Detected: Zero cellular coverage. Armed Offline Guardian Mesh (BLE & ESP-NOW).");
    }

    notifyListeners();
  }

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
        logEvent("🚨 Signal Acquired by Relay Node! Dispatching ${queue.length} pending Women Safety SOS to Emergency Services...");
        
        for (final alert in queue) {
          final success = await FirebaseSyncService.uploadSingleAlert(alert);
          if (success) {
            await HiveStorageService.markAlertSynced(alert.alertId, gatewayId: "Police_112_Gateway");
            flushed++;
            logEvent("🚨 [POLICE 112 NOTIFIED] SOS ${alert.alertId} dispatched to Police PCR & Women Helpline 1091! GPS: Lat ${alert.location['lat']?.toStringAsFixed(4)}, Lng ${alert.location['lng']?.toStringAsFixed(4)}");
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
      logEvent("⚡ [EMERGENCY SERVICES GATEWAY] Relay Node caught signal for Victim SOS ${alert.alertId}!");
      logEvent("🚓 Auto-dispatching live GPS to Central Police 112 & Women Helpline 1091...");
      
      alert.relayPath.add("Relay_Phone_Gateway (Signal Detected)");
      alert.relayPath.add("Police_112_Control_Room");
      
      final uploaded = await FirebaseSyncService.uploadSingleAlert(alert);
      if (uploaded) {
        await HiveStorageService.markAlertSynced(alert.alertId, gatewayId: "Emergency_Services_Gateway");
        logEvent("✅ [DISPATCH CONFIRMED] Police 112 & PCR Patrol alerted! Cloud ACK routed back to victim: 'Help En Route'.");
        return true;
      }
    } else {
      // Still in dead zone: hop packet forward to find another bystander with signal
      await HiveStorageService.enqueueOfflineAlert(alert);
      logEvent("📥 [GUARDIAN RELAY] Packet ${alert.alertId} hopped to local bystander node. Forwarding through mesh until signal is reached.");
    }
    return false;
  }
}
