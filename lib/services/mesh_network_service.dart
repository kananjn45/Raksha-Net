import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_nearby_connections/flutter_nearby_connections.dart';
import '../../core/constants/app_constants.dart';
import '../data/models/emergency_alert.dart';

class MeshNetworkService extends ChangeNotifier {
  static final MeshNetworkService _instance = MeshNetworkService._internal();
  factory MeshNetworkService() => _instance;
  MeshNetworkService._internal();

  NearbyService? _nearbyService;
  StreamSubscription? _stateSubscription;
  StreamSubscription? _dataSubscription;

  List<Device> _devices = [];
  bool _isAdvertising = false;
  bool _isDiscovering = false;
  String _statusMessage = "Starting...";

  // Dev 2 Enhancement: Auto-connect to discovered bystander peers without manual prompt
  bool _autoConnectPeers = true;
  final Set<String> _pendingInvites = {};

  Function(dynamic data)? onDataReceived;

  List<Device> get devices => _devices;
  bool get isAdvertising => _isAdvertising;
  bool get isDiscovering => _isDiscovering;
  String get statusMessage => _statusMessage;
  bool get autoConnectPeers => _autoConnectPeers;
  int get connectedCount =>
      _devices.where((d) => d.state == SessionState.connected).length;

  final String _nodeId = "phone_${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}";
  String get nodeId => _nodeId;
  late final String _localDeviceName = "Guardian-Node-${_nodeId.substring(_nodeId.length - 4)}";
  String get localDeviceName => _localDeviceName;

  int broadcastData(String data) => broadcastMessage(data);

  void setAutoConnect(bool enable) {
    _autoConnectPeers = enable;
    notifyListeners();
  }

  Future<void> init({required Function(dynamic data) onData}) async {
    onDataReceived = onData;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _isAdvertising = true;
      _isDiscovering = true;
      _statusMessage = "💻 Preview Mode (Simulated Mesh Active)";
      _devices = [
        Device("phone_b_id", "Phone B (Relay Node)", SessionState.connected.index),
        Device("phone_c_id", "Volunteer Patrol C", SessionState.connected.index),
      ];
      notifyListeners();
      return;
    }

    try {
      _nearbyService = NearbyService();
      await _nearbyService!.init(
        serviceType: AppConstants.meshServiceType,
        strategy: Strategy.P2P_CLUSTER,
        deviceName: _localDeviceName,
        callback: (isRunning) async {
          if (isRunning) {
            await _nearbyService!.startAdvertisingPeer();
            await _nearbyService!.startBrowsingForPeers();
            _isAdvertising = true;
            _isDiscovering = true;
            _statusMessage = "🚀 Mesh Advertising & Discovery Active";
            notifyListeners();
          }
        },
      );

      _stateSubscription = _nearbyService!.stateChangedSubscription(
        callback: (devicesList) {
          debugPrint("📡 [Mesh Nearby] Discovered ${devicesList.length} peers from radio: ${devicesList.map((d) => "${d.deviceName}(${d.deviceId}): state ${d.state}").join(", ")}");

          // Only filter out the local phone itself or duplicate loopbacks
          _devices = devicesList.where((d) {
            if (d.deviceName.trim() == _localDeviceName.trim()) return false;
            if (d.deviceId == _nodeId) return false;
            return true;
          }).toList();

          // Auto-connect to discovered bystander phones for instant emergency routing
          if (_autoConnectPeers) {
            for (var dev in _devices) {
              if (dev.state == SessionState.connected) {
                _pendingInvites.remove(dev.deviceId);
              } else if (dev.state == SessionState.notConnected) {
                if (!_pendingInvites.contains(dev.deviceId)) {
                  _pendingInvites.add(dev.deviceId);
                  debugPrint("🤝 [Mesh Nearby] Inviting peer: ${dev.deviceName} (${dev.deviceId})");
                  _nearbyService?.invitePeer(
                    deviceID: dev.deviceId,
                    deviceName: dev.deviceName,
                  );
                }
              }
            }
          }

          notifyListeners();
        },
      );

      _dataSubscription = _nearbyService!.dataReceivedSubscription(
        callback: (data) {
          onDataReceived?.call(data);
        },
      );
    } catch (e) {
      _statusMessage = "⚠️ Mesh Service warning: $e";
      notifyListeners();
    }
  }

  void inviteOrDisconnect(Device device) {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      final index = _devices.indexWhere((d) => d.deviceId == device.deviceId);
      if (index != -1) {
        final newState = device.state == SessionState.connected
            ? SessionState.notConnected
            : SessionState.connected;
        _devices[index] =
            Device(device.deviceId, device.deviceName, newState.index);
        notifyListeners();
      }
      return;
    }

    if (device.state == SessionState.notConnected) {
      _nearbyService?.invitePeer(
        deviceID: device.deviceId,
        deviceName: device.deviceName,
      );
    } else if (device.state == SessionState.connected) {
      _nearbyService?.disconnectPeer(deviceID: device.deviceId);
    }
  }

  /// Broadcast raw string payload to all connected peers
  int broadcastMessage(String messageJson, {String? excludeDeviceId}) {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return _devices.where((d) => d.state == SessionState.connected).length;
    }

    int sentCount = 0;
    for (var device in _devices) {
      if (device.state == SessionState.connected &&
          device.deviceId != excludeDeviceId) {
        _nearbyService?.sendMessage(device.deviceId, messageJson);
        sentCount++;
      }
    }
    return sentCount;
  }

  /// Broadcast an escalated Silent Deep Hop Emergency Alert across the mesh
  int broadcastSilentEscalatedAlert(EmergencyAlert alert) {
    alert.isSilentHop = true;
    alert.escalationPhase = 'SILENT_DEEP_HOP';
    final payload = jsonEncode(alert.toJson());
    return broadcastMessage(payload);
  }

  /// Broadcast ACK packet back down the mesh when an emergency gateway notifies Police 112
  int broadcastEmergencyAck(String alertId, {required String gatewayNodeId}) {
    final ackMap = {
      'type': 'EMERGENCY_DISPATCH_ACK',
      'ack_alert_id': alertId,
      'gateway_node_id': gatewayNodeId,
      'status': 'POLICE_112_NOTIFIED',
      'timestamp': DateTime.now().toIso8601String().substring(11, 19),
    };
    return broadcastMessage(jsonEncode(ackMap));
  }

  Future<void> restartDiscovery() async {
    _statusMessage = "🔄 Scanning for nearby mesh phones...";
    _pendingInvites.clear();
    notifyListeners();
    try {
      if (_nearbyService != null) {
        await _nearbyService!.stopBrowsingForPeers();
        await _nearbyService!.stopAdvertisingPeer();
        await Future.delayed(const Duration(milliseconds: 500));
        await _nearbyService!.startAdvertisingPeer();
        await _nearbyService!.startBrowsingForPeers();
        _isAdvertising = true;
        _isDiscovering = true;
        _statusMessage = "🚀 Mesh Advertising & Discovery Active";
      }
    } catch (e) {
      _statusMessage = "⚠️ Mesh restart notice: $e";
    }
    notifyListeners();
  }

  void disposeService() {
    _stateSubscription?.cancel();
    _dataSubscription?.cancel();
  }
}
