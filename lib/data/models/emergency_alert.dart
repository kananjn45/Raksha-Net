class EmergencyAlert {
  final String alertId;
  final String senderId;
  final String alertType;
  final String severity;
  final Map<String, double> location;
  final String description;
  final String timestamp;
  int ttlHops;
  bool isSynced;

  EmergencyAlert({
    required this.alertId,
    required this.senderId,
    required this.alertType,
    required this.severity,
    required this.location,
    required this.description,
    required this.timestamp,
    this.ttlHops = 5,
    this.isSynced = false,
  });

  void decrementHop() {
    if (ttlHops > 0) {
      ttlHops--;
    }
  }

  factory EmergencyAlert.fromJson(Map<String, dynamic> json) {
    return EmergencyAlert(
      alertId: json['alert_id'] ?? '',
      senderId: json['sender_id'] ?? '',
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
      'sender_id': senderId,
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
