import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:audioplayers/audioplayers.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static final AudioPlayer _audioPlayer = AudioPlayer();
  static bool _isSirenPlaying = false;

  static bool get isSirenPlaying => _isSirenPlaying;

  static Future<void> init() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
    );
    await _notificationsPlugin.initialize(initializationSettings);
  }

  static Future<void> showEmergencyNotification(String title, String body) async {
    try {
      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'emergency_channel_id',
        'Emergency Alerts Channel',
        channelDescription: 'High Priority System Notifications for Emergency Mesh',
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'ticker',
        fullScreenIntent: true,
      );
      const NotificationDetails details = NotificationDetails(android: androidDetails);
      await _notificationsPlugin.show(0, title, body, details);
    } catch (_) {}
  }

  static Future<void> showLocalAlert({required String title, required String body}) =>
      showEmergencyNotification(title, body);

  static Future<void> playSirenSound() async {
    try {
      _isSirenPlaying = true;
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.play(AssetSource('audio/siren.mp3'));
    } catch (e) {
      debugPrint("Siren audio playback error: $e");
    }
  }

  static Future<void> stopSirenSound() async {
    try {
      _isSirenPlaying = false;
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint("Siren audio stop error: $e");
    }
  }

  static void dispose() {
    _audioPlayer.dispose();
  }
}
