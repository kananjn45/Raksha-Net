import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  // Acoustic deterrence siren is handled strictly by the wearable IoT hardware (GPIO 19 buzzer).
  // The phone does not play audio sirens to avoid confusing the user.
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
    // Wearable hardware handles acoustic siren and buzzer deterrent.
    _isSirenPlaying = true;
  }

  static Future<void> stopSirenSound() async {
    _isSirenPlaying = false;
  }

  static void dispose() {
    _isSirenPlaying = false;
  }
}
