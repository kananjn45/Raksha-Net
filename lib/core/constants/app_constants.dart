class AppConstants {
  // Application Info
  static const String appTitle = 'Raksha - Women Safety Mesh';
  static const String defaultSenderId = 'Victim_Mobile_Node';

  // National Emergency Helplines for Women Safety
  static const String policeHelpline = '112'; // All-India Emergency Response Support System (ERSS)
  static const String womenHelpline = '1091'; // Women in Distress Dedicated Helpline
  static const String ncwHelpline = '7827170170'; // National Commission for Women 24/7 Helpline

  // Hive Box Names
  static const String boxAlerts = 'alerts';
  static const String boxRelayLog = 'relay_log';
  static const String boxChatMessages = 'chat_messages';
  static const String boxSyncLog = 'firebase_sync_log';
  static const String boxOfflineQueue = 'offline_sync_queue';

  // Default GPS Coordinates (Fall-back)
  static const double defaultLat = 28.7585;
  static const double defaultLng = 77.1093;

  // Geofence & Triage Distance Thresholds (Meters)
  static const double localResponderThresholdMeters = 500.0; // Zone 1: Inner 500m active responder ring
  static const double maxSiphonGeofenceCeilingMeters = 1500.0; // Zone 2: 1.5 km maximum boundary for silent siphon
  static const double earthRadiusMeters = 6371000.0; // WGS-84 Mean Earth Radius

  // Women Safety Emergency Alert Types
  static const String typeHarassment = 'PHYSICAL_ASSAULT_THREAT';
  static const String typeStalking = 'STALKING_SUSPICIOUS_FOLLOWER';
  static const String typeCabDeviation = 'CAB_ROUTE_DEVIATION';
  static const String typeEveTeasing = 'VERBAL_HARASSMENT_TRANSIT';
  static const String typeScream = 'SCREAM_ACOUSTIC_TRIGGER';
  static const String typeMedical = 'MEDICAL_DISTRESS';
  static const String typeSecurity = 'EMERGENCY_SECURITY_ALERT'; // Backward compat alias
  static const String typeFire = 'FIRE_HAZARD';

  // Alert Modes
  static const String modeAudible = 'AUDIBLE_DETERRENT';
  static const String modeStealth = 'STEALTH_COVERT';

  // Emergency Severity Levels
  static const String severityCritical = 'RED_CRITICAL';
  static const String severityHigh = 'YELLOW_HIGH';
  static const String severityModerate = 'GREEN_MODERATE';

  // BLE Specifications for Raksha IoT Wearable Smart Pendant
  static const String bleDeviceName = 'Raksha-IoT-SOS';
  static const String bleServiceUuid = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
  static const String bleAlertCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8';
  static const String bleCommandCharUuid = 'beb5483f-36e1-4688-b7f5-ea07361b26a8';

  // Mesh Specifications
  static const int defaultTtlHops = 5;
  static const String meshServiceType = 'mp-connection';
}
