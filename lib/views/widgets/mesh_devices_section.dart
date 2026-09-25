import 'package:flutter/material.dart';
import 'package:flutter_nearby_connections/flutter_nearby_connections.dart';

class MeshDevicesSection extends StatelessWidget {
  final List<Device> devices;
  final Function(Device device) onDeviceAction;

  const MeshDevicesSection({
    super.key,
    required this.devices,
    required this.onDeviceAction,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "📱 Discovered Devices (${devices.length})",
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (devices.isNotEmpty)
              const Icon(Icons.wifi_tethering, color: Colors.green, size: 18),
          ],
        ),
        const SizedBox(height: 4),
        if (devices.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey[200]!),
            ),
            child: const Text(
              "🔍 Scanning for nearby Bluetooth mesh devices...\n"
              "Ensure other phones have Bluetooth & Location ON.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: devices.length,
            itemBuilder: (context, index) {
              final device = devices[index];

              String stateText = "Disconnected";
              Color btnColor = Colors.blue;
              String btnText = "Connect";

              if (device.state == SessionState.connected) {
                stateText = "Connected";
                btnColor = Colors.red;
                btnText = "Disconnect";
              } else if (device.state == SessionState.connecting) {
                stateText = "Connecting...";
                btnColor = Colors.orange;
                btnText = "Cancel";
              }

              return Card(
                elevation: 1,
                margin: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.devices_other,
                    color: device.state == SessionState.connected ? Colors.green : Colors.grey,
                  ),
                  title: Text(device.deviceName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text("ID: ${device.deviceId}\nStatus: $stateText", style: const TextStyle(fontSize: 11)),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: btnColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => onDeviceAction(device),
                    child: Text(btnText, style: const TextStyle(fontSize: 11)),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
