import 'package:hive_flutter/hive_flutter.dart';
import '../../core/constants/app_constants.dart';
import '../models/emergency_alert.dart';

class HiveStorageService {
  static Future<void> initBoxes() async {
    await Hive.initFlutter();
    await Hive.openBox(AppConstants.boxAlerts);
    await Hive.openBox(AppConstants.boxRelayLog);
    await Hive.openBox(AppConstants.boxChatMessages);
    await Hive.openBox(AppConstants.boxSyncLog);
    await Hive.openBox(AppConstants.boxOfflineQueue);
  }

  static List<EmergencyAlert> getSavedAlerts() {
    try {
      final box = Hive.box(AppConstants.boxAlerts);
      List<EmergencyAlert> loaded = [];
      for (var key in box.keys) {
        final val = box.get(key);
        if (val != null && val is Map) {
          loaded.add(EmergencyAlert.fromJson(Map<String, dynamic>.from(val)));
        }
      }
      return loaded.reversed.toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveAlert(EmergencyAlert alert) async {
    final alertsBox = Hive.box(AppConstants.boxAlerts);
    final relayLogBox = Hive.box(AppConstants.boxRelayLog);

    await relayLogBox.put(alert.alertId, DateTime.now().toIso8601String());
    await alertsBox.put(alert.alertId, alert.toJson());
  }

  static bool hasAlert(String alertId) {
    try {
      final alertsBox = Hive.box(AppConstants.boxAlerts);
      return alertsBox.containsKey(alertId);
    } catch (_) {
      return false;
    }
  }

  static Future<void> markAlertSynced(String alertId, {String gatewayId = "Police_112_Gateway"}) async {
    try {
      final alertsBox = Hive.box(AppConstants.boxAlerts);
      final raw = alertsBox.get(alertId);
      if (raw != null && raw is Map) {
        final alert = EmergencyAlert.fromJson(Map<String, dynamic>.from(raw));
        alert.isSyncedToCloud = true;
        alert.syncTimestamp = DateTime.now().toIso8601String().substring(11, 19);
        alert.gatewayNodeId = gatewayId;
        await alertsBox.put(alertId, alert.toJson());
      }
      // Remove from offline queue if present
      final queueBox = Hive.box(AppConstants.boxOfflineQueue);
      await queueBox.delete(alertId);
    } catch (_) {}
  }

  // Offline Outbox Queue Operations
  static Future<void> enqueueOfflineAlert(EmergencyAlert alert) async {
    final queueBox = Hive.box(AppConstants.boxOfflineQueue);
    await queueBox.put(alert.alertId, alert.toJson());
  }

  static Future<void> dequeueOfflineAlert(String alertId) async {
    final queueBox = Hive.box(AppConstants.boxOfflineQueue);
    await queueBox.delete(alertId);
  }

  static List<EmergencyAlert> getOfflineQueue() {
    try {
      final queueBox = Hive.box(AppConstants.boxOfflineQueue);
      List<EmergencyAlert> items = [];
      for (var key in queueBox.keys) {
        final val = queueBox.get(key);
        if (val != null && val is Map) {
          items.add(EmergencyAlert.fromJson(Map<String, dynamic>.from(val)));
        }
      }
      return items;
    } catch (_) {
      return [];
    }
  }

  static Future<void> clearAlerts() async {
    await Hive.box(AppConstants.boxAlerts).clear();
    await Hive.box(AppConstants.boxOfflineQueue).clear();
  }

  static bool isAlertRelayed(String alertId) {
    return Hive.box(AppConstants.boxRelayLog).containsKey(alertId);
  }

  static Future<void> logRelayedAlert(String alertId) async {
    await Hive.box(AppConstants.boxRelayLog).put(alertId, DateTime.now().toIso8601String());
  }

  static List<Map<String, String>> getChatMessages() {
    try {
      final box = Hive.box(AppConstants.boxChatMessages);
      List<Map<String, String>> loaded = [];
      for (var key in box.keys) {
        final val = box.get(key);
        if (val != null && val is Map) {
          loaded.add(Map<String, String>.from(val));
        }
      }
      return loaded;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveChatMessage(String sender, String text) async {
    final box = Hive.box(AppConstants.boxChatMessages);
    final msgObj = {
      'sender': sender,
      'text': text,
      'time': DateTime.now().toIso8601String().substring(11, 16),
    };
    await box.add(msgObj);
  }

  static Future<void> preloadDemoDataset() async {
    final alertsBox = Hive.box(AppConstants.boxAlerts);
    final relayLogBox = Hive.box(AppConstants.boxRelayLog);

    List<EmergencyAlert> samples = [
      EmergencyAlert(
        alertId: "ALERT_WS_001",
        senderId: "Victim_Pendant_Node",
        alertType: AppConstants.typeHarassment,
        severity: AppConstants.severityCritical,
        location: {'lat': 28.7585, 'lng': 77.1093},
        description: "🚨 Critical Threat: Physical Assault & Stalking in Metro Basement Parking (Zero Signal) - Smart Pendant Triggered",
        timestamp: "Today, 19:42:10",
        ttlHops: 3,
        isSyncedToCloud: true,
        syncTimestamp: "19:42:28",
        gatewayNodeId: "Police_112_Gateway_Bystander",
        relayPath: ["Pendant_Node", "Victim_Phone (Deadzone)", "Bystander_Relay_412", "Police_112_Control_Room"],
      ),
      EmergencyAlert(
        alertId: "ALERT_WS_002",
        senderId: "Smart_Pendant_Mic",
        alertType: AppConstants.typeScream,
        severity: AppConstants.severityCritical,
        location: {'lat': 28.7590, 'lng': 77.1105},
        description: "🎙️ Acoustic Guard: High-decibel scream spike detected in dark alleyway near Sector 4. Deterrent Siren 110dB Sounding.",
        timestamp: "Today, 19:45:00",
        ttlHops: 2,
        isSyncedToCloud: true,
        syncTimestamp: "19:45:15",
        gatewayNodeId: "Guard_Shop_Gateway",
        relayPath: ["Smart_Pendant (GPIO 18)", "Victim_Phone", "Guard_Shop_Gateway", "Women_Helpline_1091"],
      ),
      EmergencyAlert(
        alertId: "ALERT_WS_003",
        senderId: "Student_Node_B",
        alertType: AppConstants.typeStalking,
        severity: AppConstants.severityHigh,
        location: {'lat': 28.7570, 'lng': 77.1080},
        description: "⚠️ Suspicious Person Following along deserted bypass road - Double-tap discreet SOS queued in mesh outbox.",
        timestamp: "Today, 19:48:30",
        ttlHops: 4,
        isSyncedToCloud: false,
        relayPath: ["Student_Node_B", "Volunteer_Bystander_Phone"],
      ),
      EmergencyAlert(
        alertId: "ALERT_WS_004",
        senderId: "Police_PCR_Patrol_12",
        alertType: AppConstants.typeHarassment,
        severity: AppConstants.severityModerate,
        location: {'lat': 28.7601, 'lng': 77.1120},
        description: "🚓 PCR Van Dispatched to Sector 4 Block via Bystander 4G Gateway Relay (ETA ~3 minutes).",
        timestamp: "Today, 19:50:00",
        ttlHops: 1,
        isSyncedToCloud: true,
        syncTimestamp: "19:50:08",
        gatewayNodeId: "Police_112_Gateway",
        relayPath: ["Victim_Phone", "Gateway_Phone", "Police_112_ERSS"],
      ),
    ];

    for (var sample in samples) {
      await relayLogBox.put(sample.alertId, DateTime.now().toIso8601String());
      await alertsBox.put(sample.alertId, sample.toJson());
      if (!sample.isSyncedToCloud) {
        await enqueueOfflineAlert(sample);
      }
    }
  }
}
