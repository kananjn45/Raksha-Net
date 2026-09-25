import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_nearby_connections/flutter_nearby_connections.dart';
import '../../core/constants/app_constants.dart';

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
  final String _nodeId = "phone_${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}";

  Function(dynamic data)? onDataReceived;

  String get nodeId => _nodeId;
  List<Device> get devices => _devices;
  bool get isAdvertising => _isAdvertising;
  bool get isDiscovering => _isDiscovering;
  String get statusMessage => _statusMessage;
  int get connectedCount => _devices.where((d) => d.state == SessionState.connected).length;

  Future<void> init({required Function(dynamic data) onData}) async {
    onDataReceived = onData;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _isAdvertising = true;
      _isDiscovering = true;
      _statusMessage = "💻 Preview Mode (Simulated Mesh Active)";
      _devices = [
        Device("phone_b_id", "Phone B (Relay Node)", SessionState.connected.index),
        Device("phone_c_id", "Phone C (Responder Node)", SessionState.notConnected.index),
      ];
      notifyListeners();
      return;
    }

    try {
      _nearbyService = NearbyService();
      await _nearbyService!.init(
        serviceType: AppConstants.meshServiceType,
        strategy: Strategy.P2P_CLUSTER,
        callback: (isRunning) async {
          if (isRunning) {
            await _nearbyService!.startAdvertisingPeer();
            await _nearbyService!.startBrowsingForPeers();
            _isAdvertising = true;
            _isDiscovering = true;
            _statusMessage = "🚀 Advertising & Scanning active";
            notifyListeners();
          }
        },
      );

      _stateSubscription = _nearbyService!.stateChangedSubscription(
        callback: (devicesList) {
          _devices = devicesList;
          notifyListeners();
        },
      );

      _dataSubscription = _nearbyService!.dataReceivedSubscription(
        callback: (data) {
          onDataReceived?.call(data);
        },
      );
    } catch (e) {
      _statusMessage = "⚠️ Service warning: $e";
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
        _devices[index] = Device(device.deviceId, device.deviceName, newState.index);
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

  int broadcastData(String data) => broadcastMessage(data);

  int broadcastMessage(String messageJson, {String? excludeDeviceId}) {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return 2;
    }

    int sentCount = 0;
    for (var device in _devices) {
      if (device.state == SessionState.connected && device.deviceId != excludeDeviceId) {
        _nearbyService?.sendMessage(device.deviceId, messageJson);
        sentCount++;
      }
    }
    return sentCount;
  }

  void disposeService() {
    _stateSubscription?.cancel();
    _dataSubscription?.cancel();
  }
}
