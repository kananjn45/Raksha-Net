import 'dart:async';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import '../models/emergency_alert.dart';

class FirebaseSyncService {
  static FirebaseDatabase? _db;

  static Future<void> initFirebase() async {
    try {
      await Firebase.initializeApp();
      _db = FirebaseDatabase.instance;
      print("☁️ Firebase initialized successfully!");
    } catch (e) {
      print("⚠️ Firebase initialization notice: $e");
    }
  }

  static Future<int> syncOfflineAlerts() async {
    int syncedCount = 0;
    try {
      if (_db == null) {
        await initFirebase();
      }
      if (_db == null) return 0;

      final alertsBox = Hive.box('alerts');
      final syncLogBox = await Hive.openBox('firebase_sync_log');

      for (var key in alertsBox.keys) {
        final alertData = alertsBox.get(key);
        if (alertData != null && alertData is Map) {
          final alert = EmergencyAlert.fromJson(Map<String, dynamic>.from(alertData));
          
          if (!syncLogBox.containsKey(alert.alertId)) {
            await _db!.ref('emergency_alerts/${alert.alertId}').set(alert.toJson());
            await syncLogBox.put(alert.alertId, DateTime.now().toIso8601String());
            syncedCount++;
            print("☁️ Synced alert ${alert.alertId} to Firebase Realtime Database!");
          }
        }
      }
    } catch (e) {
      print("⚠️ Firebase sync skipped (Offline Mode): $e");
    }
    return syncedCount;
  }
}
