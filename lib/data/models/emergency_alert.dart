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
  String escalationPhase; // 'LOCAL_BYSTANDER' or 'SILENT_DEEP_HOP'
  bool isSilentHop;
  double? gnssAccuracy;
  double? gnssAltitude;
  String? acknowledgedBy;

  bool get isSynced => isSyncedToCloud;
  set isSynced(bool val) => isSyncedToCloud = val;
  String get originDeviceId => senderId;

  void decrementHop() {
    if (ttlHops > 0) ttlHops--;
  }

  EmergencyAlert({
    required this.alertId,
    required this.senderId,
    required this.alertType,
    required this.severity,
    required this.location,
    required this.description,
    required this.timestamp,
    this.ttlHops = 5,
    bool isSyncedToCloud = false,
    bool? isSynced,
    this.syncTimestamp,
    this.gatewayNodeId,
    List<String>? relayPath,
    this.escalationPhase = 'LOCAL_BYSTANDER',
    this.isSilentHop = false,
    this.gnssAccuracy,
    this.gnssAltitude,
    this.acknowledgedBy,
  })  : isSyncedToCloud = isSynced ?? isSyncedToCloud,
        relayPath = relayPath ?? [senderId];

  factory EmergencyAlert.fromJson(Map<String, dynamic> json) {
    List<String> path = [];
    if (json['relay_path'] != null && json['relay_path'] is List) {
      path = List<String>.from(json['relay_path']);
    } else {
      path = [json['sender_id'] ?? json['origin_device_id'] ?? 'Unknown'];
    }

    return EmergencyAlert(
      alertId: json['alert_id'] ?? '',
      senderId: json['sender_id'] ?? json['origin_device_id'] ?? '',
      alertType: json['alert_type'] ?? '',
      severity: json['severity'] ?? '',
      location: {
        'lat': (json['location']?['lat'] as num?)?.toDouble() ?? 0.0,
        'lng': (json['location']?['lng'] as num?)?.toDouble() ?? 0.0,
      },
      description: json['description'] ?? '',
      timestamp: json['timestamp'] ?? '',
      ttlHops: json['ttl_hops'] ?? 5,
      isSyncedToCloud: json['is_synced_to_cloud'] ?? json['is_synced'] ?? json['isSynced'] ?? false,
      syncTimestamp: json['sync_timestamp'],
      gatewayNodeId: json['gateway_node_id'],
      relayPath: path,
      escalationPhase: json['escalation_phase'] ?? 'LOCAL_BYSTANDER',
      isSilentHop: json['is_silent_hop'] ?? false,
      gnssAccuracy: (json['gnss_accuracy'] as num?)?.toDouble(),
      gnssAltitude: (json['gnss_altitude'] as num?)?.toDouble(),
      acknowledgedBy: json['acknowledged_by'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'alert_id': alertId,
      'sender_id': senderId,
      'origin_device_id': senderId,
      'alert_type': alertType,
      'severity': severity,
      'location': location,
      'description': description,
      'timestamp': timestamp,
      'ttl_hops': ttlHops,
      'is_synced_to_cloud': isSyncedToCloud,
      'is_synced': isSyncedToCloud,
      'sync_timestamp': syncTimestamp,
      'gateway_node_id': gatewayNodeId,
      'relay_path': relayPath,
      'escalation_phase': escalationPhase,
      'is_silent_hop': isSilentHop,
      'gnss_accuracy': gnssAccuracy,
      'gnss_altitude': gnssAltitude,
      'acknowledged_by': acknowledgedBy,
    };
  }
}
