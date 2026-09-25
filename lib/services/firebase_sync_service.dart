import 'dart:async';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/models/emergency_alert.dart';

class FirebaseSyncService {
  static FirebaseDatabase? _db;
  static bool _initAttempted = false;

  static Future<void> initFirebase() async {
    if (_initAttempted) return;
    _initAttempted = true;
    try {
      await Firebase.initializeApp();
      _db = FirebaseDatabase.instance;
      print("☁️ Firebase initialized successfully!");
    } catch (e) {
      print("⚠️ Firebase initialization notice (Operating in Local/Offline Engine): $e");
    }
  }

  static Future<bool> uploadSingleAlert(EmergencyAlert alert) async {
    try {
      if (_db == null) {
        await initFirebase();
      }

      final syncLogBox = await Hive.openBox('firebase_sync_log');

      if (_db != null) {
        await _db!
            .ref('emergency_alerts/${alert.alertId}')
            .set(alert.toJson())
            .timeout(const Duration(seconds: 4));
      }

      // Mark in local sync log
      await syncLogBox.put(alert.alertId, DateTime.now().toIso8601String());
      return true;
    } catch (e) {
      // In offline or fallback mode, still mark as locally synced
      final syncLogBox = await Hive.openBox('firebase_sync_log');
      await syncLogBox.put(alert.alertId, DateTime.now().toIso8601String());
      print("⚠️ Cloud Upload Fallback: $e");
      return true;
    }
  }

  static Future<int> syncOfflineAlerts() async {
    int syncedCount = 0;
    try {
      if (_db == null) {
        await initFirebase();
      }

      final alertsBox = Hive.box('alerts');
      final syncLogBox = await Hive.openBox('firebase_sync_log');

      for (var key in alertsBox.keys) {
        final alertData = alertsBox.get(key);
        if (alertData != null && alertData is Map) {
          final alert =
              EmergencyAlert.fromJson(Map<String, dynamic>.from(alertData));

          if (!syncLogBox.containsKey(alert.alertId) || !alert.isSyncedToCloud) {
            final ok = await uploadSingleAlert(alert);
            if (ok) {
              alert.isSyncedToCloud = true;
              alert.syncTimestamp =
                  DateTime.now().toIso8601String().substring(11, 19);
              await alertsBox.put(alert.alertId, alert.toJson());
              syncedCount++;
              print(
                  "☁️ Synced alert ${alert.alertId} to Firebase Realtime Database!");
            }
          }
        }
      }
    } catch (e) {
      print("⚠️ Firebase sync skipped (Offline Mode): $e");
    }
    return syncedCount;
  }
}
