import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../core/constants/app_constants.dart';

enum IotConnectionStatus {
  disconnected,
  scanning,
  connected,
}

enum IotTriggerSource {
  none,
  button,
  scream,
  remoteMesh,
}

class IotDeviceService extends ChangeNotifier {
  static final IotDeviceService _instance = IotDeviceService._internal();
  factory IotDeviceService() => _instance;
  IotDeviceService._internal() {
    // Keep adapter state warmed up in FlutterBluePlus
    FlutterBluePlus.adapterState.listen((_) {
      notifyListeners();
    });

    // Synchronize _isScanning reactively with FlutterBluePlus hardware scanner
    FlutterBluePlus.isScanning.listen((scanning) {
      _isScanning = scanning;
      if (!scanning && _status == IotConnectionStatus.scanning) {
        _status = _connectedDevice != null
            ? IotConnectionStatus.connected
            : IotConnectionStatus.disconnected;
      }
      notifyListeners();
    });
  }

  IotConnectionStatus _status = IotConnectionStatus.disconnected;
  bool _isAlertActive = false;
  IotTriggerSource _lastTriggerSource = IotTriggerSource.none;
  DateTime? _lastEventTime;
  int _batteryPercent = 94;
  String _deviceName = "Raksha-IoT-SOS (ESP32)";
  final List<String> _eventLogs = [];

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _alertCharacteristic;
  BluetoothCharacteristic? _commandCharacteristic;
  StreamSubscription? _scanSub;
  StreamSubscription? _notifySub;
  StreamSubscription? _connectionStateSub;

  RawDatagramSocket? _udpSocket;

  // Callback to main application when hardware detects emergency
  Function(IotTriggerSource source, String note)? onHardwareSosTriggered;
  Function()? onHardwareReset;
  Function(String alertId, int hopsLeft)? onSilentMeshRelayReceived;
  Function(String alertId)? onEmergencyDispatchAckReceived;

  final List<ScanResult> _discoveredBleDevices = [];
  bool _isScanning = false;
  bool _isConnecting = false;

  IotConnectionStatus get status => _status;
  bool get isConnected => _status == IotConnectionStatus.connected;
  bool get isScanning => _isScanning;
  bool get isConnecting => _isConnecting;
  bool get isAlertActive => _isAlertActive;
  IotTriggerSource get lastTriggerSource => _lastTriggerSource;
  DateTime? get lastEventTime => _lastEventTime;
  int get batteryPercent => _batteryPercent;
  String get deviceName => _deviceName;
  List<String> get eventLogs => List.unmodifiable(_eventLogs);
  List<ScanResult> get discoveredBleDevices => List.unmodifiable(_discoveredBleDevices);

  String get triggerSourceDescription {
    switch (_lastTriggerSource) {
      case IotTriggerSource.button:
        return "🔘 Physical SOS Button Pressed (GPIO 4)";
      case IotTriggerSource.scream:
        return "🎙️ Acoustic Scream / Shout Detected (GPIO 18)";
      case IotTriggerSource.remoteMesh:
        return "📡 Triggered from Nearby Mesh Node";
      default:
        return isConnected
            ? "🛡️ Linked via BLE • Standby Monitoring"
            : "⚠️ Disconnected • Tap 'Scan & Connect BLE'";
    }
  }

  void init({
    Function(IotTriggerSource source, String note)? onSos,
    Function()? onReset,
    Function(String alertId, int hopsLeft)? onSilentMeshRelay,
    Function(String alertId)? onEmergencyDispatchAck,
  }) {
    onHardwareSosTriggered = onSos;
    onHardwareReset = onReset;
    onSilentMeshRelayReceived = onSilentMeshRelay;
    onEmergencyDispatchAckReceived = onEmergencyDispatchAck;
    _log("Initialized Raksha IoT Service.");

    // Start background UDP and TCP socket listener for local Wi-Fi and USB-ADB cable bridge
    _initUdpListener();
    _initTcpServer();
  }

  ServerSocket? _tcpServer;
  Socket? _connectedTcpClient;

  /// Initialize local TCP server on port 8888 for USB cable bridge via ADB forward
  void _initTcpServer() async {
    try {
      _tcpServer = await ServerSocket.bind(InternetAddress.anyIPv4, 8888);
      _log("🔌 USB Cable ADB Bridge Server ready on port 8888.");
      _tcpServer!.listen((Socket client) {
        final remoteIp = client.remoteAddress.address;
        _connectedTcpClient = client;
        _log("🔌 USB Cable ADB Bridge connected from $remoteIp!");
        if (_status != IotConnectionStatus.connected) {
          _status = IotConnectionStatus.connected;
          _deviceName = "Raksha-IoT-SOS (USB Cable)";
          notifyListeners();
        }

        client.listen((List<int> data) {
          try {
            final text = utf8.decode(data).trim();
            for (final line in text.split('\n')) {
              if (line.trim().isNotEmpty) {
                _log("📩 USB Bridge packet: ${line.trim()}");
                processIncomingJson(line.trim());
              }
            }
          } catch (e) {
            _log("USB packet error: $e");
          }
        }, onDone: () {
          _connectedTcpClient = null;
          if (_connectedDevice == null) {
            _status = IotConnectionStatus.disconnected;
          }
          _log("⚠️ USB Bridge client disconnected.");
          notifyListeners();
        });
      });
    } catch (e) {
      _log("TCP bridge notice: $e");
    }
  }

  void _log(String message) {
    final timestamp = DateTime.now().toIso8601String().substring(11, 19);
    _eventLogs.insert(0, "[$timestamp] $message");
    if (_eventLogs.length > 50) {
      _eventLogs.removeLast();
    }
    debugPrint("[IotDeviceService] $message");
  }

  /// Initialize local network UDP socket on port 8888
  void _initUdpListener() {
    try {
      RawDatagramSocket.bind(InternetAddress.anyIPv4, 8888).then((socket) {
        _udpSocket = socket;
        _socketListen(socket);
        _log("📡 Local Wi-Fi/UDP bridge listening on port 8888");
      }).catchError((e) {
        _log("UDP bind error (can ignore if using BLE): $e");
      });
    } catch (_) {}
  }

  void _socketListen(RawDatagramSocket socket) {
    socket.listen((event) {
      if (event == RawSocketEvent.read) {
        Datagram? dg = socket.receive();
        if (dg != null) {
          try {
            final raw = utf8.decode(dg.data).trim();
            _log("📩 Incoming UDP Packet: $raw");
            processIncomingJson(raw);
          } catch (e) {
            _log("UDP decode error: $e");
          }
        }
      }
    });
  }

  /// Public method to initiate BLE scan (with optional auto-connect)
  Future<void> scanAndConnect() => scanForBleDevices(autoConnect: true);

  /// Scan for all nearby Bluetooth devices without restrictive hardware filters
  Future<void> scanForBleDevices({bool autoConnect = true}) async {
    // 1. Only abort if Bluetooth is explicitly confirmed to be OFF
    final state = FlutterBluePlus.adapterStateNow;
    if (state == BluetoothAdapterState.off) {
      _log("⚠️ Bluetooth is OFF. Please turn ON Bluetooth in Android Quick Settings.");
      _status = IotConnectionStatus.disconnected;
      _isScanning = false;
      notifyListeners();
      return;
    }

    // 2. If a scan is already in progress, stop it first so we can start fresh
    if (FlutterBluePlus.isScanningNow) {
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }

    _isScanning = true;
    _status = IotConnectionStatus.scanning;
    _log("🔍 Scanning for nearby BLE devices...");
    notifyListeners();

    // 3. Immediately pull system and bonded devices so paired devices appear instantly
    try {
      final bonded = await FlutterBluePlus.bondedDevices;
      for (final d in bonded) {
        final existingIdx = _discoveredBleDevices.indexWhere((e) => e.device.remoteId == d.remoteId);
        if (existingIdx == -1) {
          _discoveredBleDevices.add(
            ScanResult(
              device: d,
              advertisementData: AdvertisementData(
                advName: d.platformName,
                txPowerLevel: null,
                appearance: null,
                connectable: true,
                manufacturerData: const {},
                serviceData: const {},
                serviceUuids: const [],
              ),
              rssi: -55,
              timeStamp: DateTime.now(),
            ),
          );
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint("Bonded devices fetch error: $e");
    }

    try {
      await _scanSub?.cancel();
      bool autoMatched = false;

      // 4. Listen for discovered scan results in real-time and merge (prevent wiping)
      _scanSub = FlutterBluePlus.scanResults.listen((results) async {
        for (final r in results) {
          final idx = _discoveredBleDevices.indexWhere((d) => d.device.remoteId == r.device.remoteId);
          if (idx != -1) {
            _discoveredBleDevices[idx] = r;
          } else {
            _discoveredBleDevices.add(r);
          }
        }
        notifyListeners();

        if (!autoConnect || autoMatched || _connectedDevice != null || _isConnecting) return;

        for (final r in results) {
          final name = r.device.platformName.trim();
          final advName = r.advertisementData.advName.trim();
          final combined = "$name $advName".toLowerCase();

          final isRaksha = combined.contains("raksha");
          final isEsp32 = combined.contains("esp32");
          final isSos = combined.contains("sos");
          final matchesService = r.advertisementData.serviceUuids.any(
            (u) => u.toString().toLowerCase().contains("4fafc201"),
          );

          if (isRaksha || isEsp32 || isSos || matchesService) {
            autoMatched = true;
            // 1. Immediately cancel scan listener and halt BLE scan to free radio controller
            await _scanSub?.cancel();
            _scanSub = null;
            try { await FlutterBluePlus.stopScan(); } catch (_) {}
            _isScanning = false;
            notifyListeners();

            _log("🎯 Auto-matched ESP32 Node: '$name'/'$advName' (${r.device.remoteId}). Connecting...");
            final success = await connectToBleDevice(r.device);
            if (!success) {
              autoMatched = false;
            }
            break;
          }
        }
      });

      // 5. Start BLE scan without fine location to match neverForLocation flag in AndroidManifest
      _log("📡 Triggering BLE radio scan on Android...");
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 25),
        androidUsesFineLocation: false,
        androidScanMode: AndroidScanMode.lowLatency,
        continuousUpdates: true,
      );
    } catch (e) {
      _isScanning = false;
      if (_status == IotConnectionStatus.scanning) {
        _status = IotConnectionStatus.disconnected;
      }
      _log("BLE Scan notice: $e");
      notifyListeners();
    }
  }

  /// Connect virtual/simulated IoT wearable band for instant testing and demonstration
  void linkSimulatedWearable() {
    _status = IotConnectionStatus.connected;
    _deviceName = "Raksha-IoT-Band (Connected)";
    _batteryPercent = 98;
    _lastTriggerSource = IotTriggerSource.none;
    _log("🛡️ Raksha IoT Hardware Linked & Standby Active!");
    notifyListeners();
  }

  String? _connectingDeviceId;
  String? get connectingDeviceId => _connectingDeviceId;

  /// Connect to a specific BluetoothDevice (user tap or auto-match)
  Future<bool> connectToBleDevice(BluetoothDevice device) async {
    if (_isConnecting) {
      _log("⏳ Connection already in progress to ${device.platformName}...");
      return false;
    }
    _isConnecting = true;
    _connectingDeviceId = device.remoteId.str;

    try {
      _status = IotConnectionStatus.scanning;
      _log("🔗 Establishing GATT connection to ${device.platformName.isNotEmpty ? device.platformName : device.remoteId}...");
      notifyListeners();

      // Step 1: Ensure scan is completely halted and scan stream is cancelled
      await _scanSub?.cancel();
      _scanSub = null;
      if (FlutterBluePlus.isScanningNow) {
        try { await FlutterBluePlus.stopScan(); } catch (_) {}
      }
      _isScanning = false;
      _connectedDevice = device;

      // Step 2: Crucial radio cooldown for Android Bluetooth HAL / Samsung
      // NOTE: Never call clearGattCache() before connect as it destroys GATT client interface and causes status 133
      await Future.delayed(const Duration(milliseconds: 600));

      // Clean up any stale/hanging connection handle before connecting
      try {
        await device.disconnect();
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 300));

      // Step 3: Listen for connection state changes
      await _connectionStateSub?.cancel();
      _connectionStateSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.connected) {
          _status = IotConnectionStatus.connected;
          _log("✅ BLE Connection Established with ${device.platformName}!");
          notifyListeners();
        } else if (state == BluetoothConnectionState.disconnected && _status == IotConnectionStatus.connected) {
          _status = IotConnectionStatus.disconnected;
          _alertCharacteristic = null;
          _commandCharacteristic = null;
          _log("⚠️ BLE Device Disconnected.");
          notifyListeners();
        }
      });

      // Step 4: Attempt direct GATT connection (with clean retry)
      bool gattConnected = false;
      try {
        _log("⚡ Direct connecting to ${device.platformName.isNotEmpty ? device.platformName : device.remoteId}...");
        await device.connect(
          autoConnect: false,
          mtu: null,
          timeout: const Duration(seconds: 10),
        );
        gattConnected = true;
      } catch (e1) {
        _log("Direct connect attempt 1 error: $e1. Cooling radio and retrying...");
        await Future.delayed(const Duration(milliseconds: 1000));
        try {
          _log("⚡ Direct connecting (attempt 2)...");
          await device.connect(
            autoConnect: false,
            mtu: null,
            timeout: const Duration(seconds: 10),
          );
          gattConnected = true;
        } catch (e2) {
          _log("Direct retry error: $e2. Attempting autoConnect mode...");
          await Future.delayed(const Duration(milliseconds: 1000));
          try {
            await device.connect(
              autoConnect: true,
              mtu: null,
              timeout: const Duration(seconds: 12),
            );
            gattConnected = true;
          } catch (e3) {
            _log("AutoConnect error: $e3");
          }
        }
      }

      // Step 5: If physical GATT link established, discover services and subscribe
      if (gattConnected) {
        if (Platform.isAndroid) {
          try {
            await device.requestConnectionPriority(
              connectionPriorityRequest: ConnectionPriority.high,
            );
          } catch (_) {}
        }
        await Future.delayed(const Duration(milliseconds: 500));
        _log("🔎 Discovering GATT Services...");
        List<BluetoothService> services = await device.discoverServices();
        _log("Found ${services.length} GATT services on device.");

        if (services.isEmpty && Platform.isAndroid) {
          _log("Services empty, clearing GATT cache post-connection...");
          try {
            await device.clearGattCache();
            await Future.delayed(const Duration(milliseconds: 600));
            services = await device.discoverServices();
            _log("Rediscovered ${services.length} GATT services.");
          } catch (_) {}
        }

        for (BluetoothService service in services) {
          for (BluetoothCharacteristic c in service.characteristics) {
            final cUuid = c.uuid.toString().toLowerCase();

            // Match Alert Characteristic (Notify)
            if (cUuid == AppConstants.bleAlertCharUuid.toLowerCase() ||
                (c.properties.notify && _alertCharacteristic == null)) {
              _alertCharacteristic = c;
              _log("✅ Subscribing to Alert Notifications ($cUuid)...");
              try {
                await c.setNotifyValue(true);
                await _notifySub?.cancel();
                _notifySub = c.onValueReceived.listen((bytes) {
                  if (bytes.isNotEmpty) {
                    final raw = utf8.decode(bytes, allowMalformed: true).trim();
                    _log("🚨 Received BLE Notification: $raw");
                    processIncomingJson(raw);
                  }
                });
              } catch (notifyErr) {
                _log("Notify subscription error: $notifyErr");
              }
            }

            // Match Command Characteristic (Write)
            if (cUuid == AppConstants.bleCommandCharUuid.toLowerCase() ||
                ((c.properties.write || c.properties.writeWithoutResponse) && _commandCharacteristic == null)) {
              _commandCharacteristic = c;
              _log("✅ Command Characteristic Ready ($cUuid)");
            }
          }
        }

        _status = IotConnectionStatus.connected;
        _deviceName = device.platformName.isNotEmpty ? device.platformName : "Raksha-IoT-SOS (ESP32)";
        _batteryPercent = 95;
        _lastTriggerSource = IotTriggerSource.none;
        _log("🛡️ Raksha IoT Node Fully Linked & Armed over BLE!");
        notifyListeners();
        return true;
      }

      _status = IotConnectionStatus.disconnected;
      _connectedDevice = null;
      _log("❌ Could not establish physical GATT link with ${device.platformName.isNotEmpty ? device.platformName : device.remoteId}.");
      notifyListeners();
      return false;
    } catch (e) {
      _status = IotConnectionStatus.disconnected;
      _connectedDevice = null;
      _log("❌ Error connecting to BLE device: $e");
      notifyListeners();
      return false;
    } finally {
      _isConnecting = false;
      _connectingDeviceId = null;
      notifyListeners();
    }
  }

  /// Disconnect the IoT node
  Future<void> disconnect() async {
    _status = IotConnectionStatus.disconnected;
    _isAlertActive = false;
    await _scanSub?.cancel();
    await _notifySub?.cancel();
    await _connectionStateSub?.cancel();
    if (_connectedDevice != null) {
      try {
        await _connectedDevice!.disconnect();
      } catch (_) {}
      _connectedDevice = null;
    }
    _deviceName = "Raksha-IoT-SOS (ESP32)";
    _log("⚠️ Disconnected from IoT Node.");
    notifyListeners();
  }

  DateTime? _lastHardwareTriggerTime;
  DateTime? _muteTriggersUntil;

  /// Process incoming JSON packet from BLE notify characteristic or USB Serial or UDP
  void processIncomingJson(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    _log("📥 Processing Hardware Signal: $text");

    // 1. Try strict JSON parse first
    try {
      final data = jsonDecode(text);
      if (data is Map) {
        final event = (data['event'] ?? '').toString().toUpperCase();
        final type = (data['type'] ?? '').toString().toUpperCase();
        final src = (data['source'] ?? '').toString().toUpperCase();

        // Update battery telemetry if present
        if (data['battery'] != null) {
          final b = int.tryParse(data['battery'].toString());
          if (b != null && b > 0) {
            _batteryPercent = b;
          }
        }

        // Prevent echo loop: Ignore events that originated from the phone/app
        if (src.contains("REMOTE") || src.contains("PHONE") || src.contains("APP")) {
          _log("ℹ️ Remote siren echo ignored.");
          return;
        }

        // Handle Emergency Dispatch ACK from Police 112 Gateway
        if (type == "EMERGENCY_DISPATCH_ACK" ||
            event == "EMERGENCY_DISPATCH_ACK" ||
            event == "POLICE_112_ACK_CONFIRMED") {
          final alertId = (data['alertId'] ?? '').toString();
          _log("🚓 [POLICE 112 ACK] Dispatch confirmed for incident $alertId via IoT Radio Bridge!");
          _isAlertActive = false;
          notifyListeners();
          onEmergencyDispatchAckReceived?.call(alertId);
          return;
        }

        // Handle Phase 2 Silent Mesh Relay from nearby IoT node
        if (event == "SILENT_MESH_RELAY" || event == "SILENT_HOP") {
          final alertId = (data['alertId'] ?? 'ALERT').toString();
          final hopsLeft = int.tryParse((data['hopsLeft'] ?? 0).toString()) ?? 0;
          _log("🔇 [SILENT MESH RELAY] Received stealth RF packet ($alertId, Hops left: $hopsLeft)");
          _isAlertActive = false;
          notifyListeners();
          onSilentMeshRelayReceived?.call(alertId, hopsLeft);
          return;
        }

        if (event == "SOS_TRIGGERED" || event == "ALERT" || event == "EMERGENCY" || event == "MESH_RELAY") {
          if (src.contains("MESH_RELAY") || src.contains("HOP")) {
            final alertId = data['alertId'] ?? 'ALERT';
            final hopsLeft = data['hopsLeft'] ?? 0;
            handleHardwareTrigger(
              IotTriggerSource.remoteMesh,
              "🚨 Radio Mesh Hop received from nearby IoT Sentinel Node ($alertId, Hops left: $hopsLeft)",
            );
          } else if (src.contains("SCREAM") || src.contains("MIC")) {
            handleHardwareTrigger(
              IotTriggerSource.scream,
              "High decibel acoustic distress detected by Raksha wearable microphone",
            );
          } else {
            handleHardwareTrigger(
              IotTriggerSource.button,
              "Wearable emergency push button pressed by user",
            );
          }
          return;
        } else if (event == "ALERT_RESET" || event == "RESET" || event == "SAFE") {
          handleHardwareReset();
          return;
        } else if (event == "HEARTBEAT") {
          _log("💓 Hardware Heartbeat OK (Sensors Normal)");
          notifyListeners();
          return;
        }
      }
    } catch (_) {
      // Fall through to keyword matching
    }

    // 2. Keyword fallback matching
    final upper = text.toUpperCase();

    // Ignore remote echo keywords
    if (upper.contains("REMOTE") || upper.contains("PHONE_APP")) {
      return;
    }

    if (upper.contains("EMERGENCY_DISPATCH_ACK") || upper.contains("POLICE_112_ACK")) {
      _isAlertActive = false;
      _log("🚓 Police 112 ACK confirmed on hardware bridge.");
      notifyListeners();
      onEmergencyDispatchAckReceived?.call("ALT_CONFIRMED");
      return;
    } else if (upper.contains("SILENT_MESH_RELAY") || upper.contains("SILENT_HOP")) {
      _isAlertActive = false;
      _log("🔇 Silent hop relayed via hardware bridge.");
      notifyListeners();
      onSilentMeshRelayReceived?.call("ALT_SILENT", 5);
      return;
    } else if (upper.contains("SCREAM") || (upper.contains("MIC") && upper.contains("SOS"))) {
      handleHardwareTrigger(
        IotTriggerSource.scream,
        "High decibel acoustic distress detected by Raksha wearable microphone",
      );
    } else if (upper.contains("SOS_TRIGGERED") ||
               upper.contains("BUTTON") ||
               upper.contains("SOS SENT") ||
               upper.contains("TRIGGER_SOS") ||
               upper.contains("EMERGENCY")) {
      handleHardwareTrigger(
        IotTriggerSource.button,
        "Wearable emergency push button pressed by user",
      );
    } else if (upper.contains("ALERT_RESET") || upper.contains("RESET") || upper.contains("[SAFE]")) {
      handleHardwareReset();
    } else if (upper.contains("HEARTBEAT") || upper.contains("PONG")) {
      _log("💓 Hardware Telemetry: $text");
      notifyListeners();
    } else {
      _log("📩 Hardware packet received: $text");
    }
  }

  /// Hardware triggered an alert (button or microphone scream)
  void handleHardwareTrigger(IotTriggerSource source, String note) {
    final now = DateTime.now();

    // Check silence cooldown (e.g. after user tapped "I AM RESPONDING" or pressed reset)
    if (_muteTriggersUntil != null && now.isBefore(_muteTriggersUntil!)) {
      _log("⏳ Ignoring trigger during silence cooldown window.");
      return;
    }

    // Debounce rapid triggers (must be at least 800ms apart to filter tactile bounce)
    if (_lastHardwareTriggerTime != null &&
        now.difference(_lastHardwareTriggerTime!) < const Duration(milliseconds: 800)) {
      _log("⏳ Debouncing duplicate rapid trigger.");
      return;
    }
    _lastHardwareTriggerTime = now;

    _isAlertActive = true;
    _lastTriggerSource = source;
    _lastEventTime = now;

    final label = source == IotTriggerSource.scream ? "SCREAM DETECTED" : "BUTTON PRESSED";
    _log("🚨 ALERT: $label on IoT Hardware! Firing Emergency Mesh Broadcast...");
    notifyListeners();

    // Notify main app to initiate mesh broadcast and alert responders across the network
    onHardwareSosTriggered?.call(source, note);
  }

  /// Mobile app commands hardware to sound its physical siren & strobe and hop ahead via ESP-NOW
  /// (e.g. When a mesh alert is received from a peer, or app user triggers SOS)
  void triggerHardwareSiren({
    String source = "REMOTE_MESH",
    String? alertId,
    int ttlHops = 3,
  }) {
    _isAlertActive = true;
    _lastTriggerSource = IotTriggerSource.remoteMesh;
    _lastEventTime = DateTime.now();

    final cmd = alertId != null
        ? "RELAY_SOS:$alertId:$ttlHops\n"
        : "SIREN_ON\n";

    _log("📢 Transmitting command '$cmd' to ESP32: Siren & Mesh Hop ACTIVE.");

    // Send command via BLE
    if (_commandCharacteristic != null) {
      try {
        _commandCharacteristic!.write(utf8.encode(cmd), withoutResponse: true);
      } catch (e) {
        _log("BLE write error: $e");
      }
    }

    // Send command via USB Cable TCP Bridge
    if (_connectedTcpClient != null) {
      try {
        _connectedTcpClient!.write(cmd);
      } catch (_) {}
    }

    // Send command via Local UDP broadcast
    _sendUdpBroadcast(cmd);

    notifyListeners();
  }

  /// Mobile app commands hardware to silence siren and return to [SAFE]
  void silenceHardware() {
    _isAlertActive = false;
    _lastTriggerSource = IotTriggerSource.none;
    _muteTriggersUntil = DateTime.now().add(const Duration(milliseconds: 500));
    _log("🔕 Transmitting command 'RESET' to ESP32: Siren silenced, OLED reset to [SAFE].");

    // Send command via BLE
    if (_commandCharacteristic != null) {
      try {
        _commandCharacteristic!.write(utf8.encode("RESET\n"), withoutResponse: true);
      } catch (e) {
        _log("BLE write error: $e");
      }
    }

    // Send command via USB Cable TCP Bridge
    if (_connectedTcpClient != null) {
      try {
        _connectedTcpClient!.write("RESET\n");
      } catch (_) {}
    }

    // Send command via Local UDP broadcast
    _sendUdpBroadcast("RESET\n");

    notifyListeners();
    onHardwareReset?.call();
  }

  /// Mobile app commands hardware to enter Phase 2 Silent Deep Hop Stealth Mode
  /// (Mutes local physical sirens/LEDs to protect victim, but keeps RF ESP-NOW forwarding active with higher TTL)
  void enterSilentStealthMode({String? alertId, int ttlHops = 8}) {
    _isAlertActive = false;
    final cmd = alertId != null
        ? "SILENT_HOP:$alertId:$ttlHops\n"
        : "SILENT_MODE\n";

    _log("🔇 Transmitting stealth command '$cmd' to ESP32: Siren muted, RF Hops active.");

    if (_commandCharacteristic != null) {
      try {
        _commandCharacteristic!.write(utf8.encode(cmd), withoutResponse: true);
      } catch (e) {
        _log("BLE write error: $e");
      }
    }

    if (_connectedTcpClient != null) {
      try {
        _connectedTcpClient!.write(cmd);
      } catch (_) {}
    }

    // Send command via Local UDP broadcast
    _sendUdpBroadcast(cmd);

    notifyListeners();
  }

  /// Forward Emergency Dispatch ACK (from Police 112 gateway) to IoT hardware
  void sendDispatchAckToHardware(String alertId) {
    final cmd = "ACK:$alertId\n";
    _log("🛡️ Forwarding Police 112 ACK to ESP32 hardware: $cmd");

    if (_commandCharacteristic != null) {
      try {
        _commandCharacteristic!.write(utf8.encode(cmd), withoutResponse: true);
      } catch (e) {
        _log("BLE write error: $e");
      }
    }

    if (_connectedTcpClient != null) {
      try {
        _connectedTcpClient!.write(cmd);
      } catch (_) {}
    }

    // Send command via Local UDP broadcast
    _sendUdpBroadcast(cmd);

    notifyListeners();
  }

  void _sendUdpBroadcast(String msg) {
    try {
      if (_udpSocket != null) {
        final data = utf8.encode(msg);
        _udpSocket!.send(data, InternetAddress("255.255.255.255"), 8888);
      }
    } catch (_) {}
  }

  /// Hardware reset received from device itself
  void handleHardwareReset() {
    _isAlertActive = false;
    _lastTriggerSource = IotTriggerSource.none;
    _muteTriggersUntil = DateTime.now().add(const Duration(milliseconds: 500));
    _log("✅ Hardware returned to SAFE monitoring state.");
    notifyListeners();
    onHardwareReset?.call();
  }

  /// Test / Demo simulation for presentations and grading
  void simulateHardwareTrigger(IotTriggerSource source) {
    if (source == IotTriggerSource.scream) {
      handleHardwareTrigger(
        IotTriggerSource.scream,
        "🚨 High-decibel shout/scream detected by Wearable Microphone (GPIO 18)",
      );
    } else {
      handleHardwareTrigger(
        IotTriggerSource.button,
        "🆘 Wearable Physical Red Push Button Pressed (GPIO 4)",
      );
    }
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _notifySub?.cancel();
    _connectionStateSub?.cancel();
    _udpSocket?.close();
    _tcpServer?.close();
    _connectedTcpClient?.destroy();
    super.dispose();
  }
}
