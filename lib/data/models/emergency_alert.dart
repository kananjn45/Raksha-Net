class EmergencyAlert {
  final String alertId;
  final String originDeviceId;
  final String alertType;
  final String severity;
  final Map<String, double> location;
  final String description;
  final String timestamp;
  int ttlHops;
  bool isSynced;

  String get senderId => originDeviceId;

  EmergencyAlert({
    required this.alertId,
    required String senderId,
    required this.alertType,
    required this.severity,
    required this.location,
    required this.description,
    required this.timestamp,
    this.ttlHops = 5,
    this.isSynced = false,
  }) : originDeviceId = senderId;

  void decrementHop() {
    if (ttlHops > 0) {
      ttlHops--;
    }
  }

  factory EmergencyAlert.fromJson(Map<String, dynamic> json) {
    final originId = json['origin_device_id'] ?? json['sender_id'] ?? '';
    return EmergencyAlert(
      alertId: json['alert_id'] ?? '',
      senderId: originId,
      alertType: json['alert_type'] ?? '',
      severity: json['severity'] ?? '',
      location: {
        'lat': (json['location']?['lat'] as num?)?.toDouble() ?? 0.0,
        'lng': (json['location']?['lng'] as num?)?.toDouble() ?? 0.0,
      },
      description: json['description'] ?? '',
      timestamp: json['timestamp'] ?? '',
      ttlHops: json['ttl_hops'] ?? 5,
      isSynced: json['is_synced'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'alert_id': alertId,
      'origin_device_id': originDeviceId,
      'sender_id': originDeviceId,
      'alert_type': alertType,
      'severity': severity,
      'location': location,
      'description': description,
      'timestamp': timestamp,
      'ttl_hops': ttlHops,
      'is_synced': isSynced,
    };
  }
}
