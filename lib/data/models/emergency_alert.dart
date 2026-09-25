class EmergencyAlert {
  final String alertId;
  final String senderId;
  final String alertType;
  final String severity;
  final Map<String, double> location;
  final String description;
  final String timestamp;
  int ttlHops;
  bool isSyncedToCloud;
  String? syncTimestamp;
  String? gatewayNodeId;
  List<String> relayPath;

  EmergencyAlert({
    required this.alertId,
    required this.senderId,
    required this.alertType,
    required this.severity,
    required this.location,
    required this.description,
    required this.timestamp,
    this.ttlHops = 5,
    this.isSyncedToCloud = false,
    this.syncTimestamp,
    this.gatewayNodeId,
    List<String>? relayPath,
  }) : relayPath = relayPath ?? [senderId];

  factory EmergencyAlert.fromJson(Map<String, dynamic> json) {
    List<String> path = [];
    if (json['relay_path'] != null && json['relay_path'] is List) {
      path = List<String>.from(json['relay_path']);
    } else {
      path = [json['sender_id'] ?? 'Unknown'];
    }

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
      isSyncedToCloud: json['is_synced_to_cloud'] ?? false,
      syncTimestamp: json['sync_timestamp'],
      gatewayNodeId: json['gateway_node_id'],
      relayPath: path,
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
      'is_synced_to_cloud': isSyncedToCloud,
      'sync_timestamp': syncTimestamp,
      'gateway_node_id': gatewayNodeId,
      'relay_path': relayPath,
    };
  }
}
