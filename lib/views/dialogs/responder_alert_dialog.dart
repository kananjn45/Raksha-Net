import 'package:flutter/material.dart';
import '../../data/models/emergency_alert.dart';
import '../../services/emergency_services_dispatcher.dart';

class ResponderAlertDialog extends StatefulWidget {
  final EmergencyAlert alert;
  final VoidCallback onDismiss;
  final Function(String responseText) onRespond;

  const ResponderAlertDialog({
    super.key,
    required this.alert,
    required this.onDismiss,
    required this.onRespond,
  });

  static Future<void> show(
    BuildContext context, {
    required EmergencyAlert alert,
    required VoidCallback onDismiss,
    required Function(String responseText) onRespond,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => ResponderAlertDialog(
        alert: alert,
        onDismiss: onDismiss,
        onRespond: onRespond,
      ),
    );
  }

  @override
  State<ResponderAlertDialog> createState() => _ResponderAlertDialogState();
}

class _ResponderAlertDialogState extends State<ResponderAlertDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _blinkController;

  @override
  void initState() {
    super.initState();
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _blinkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;
    final lat = (alert.location['lat'] as num?)?.toDouble() ?? 0.0;
    final lng = (alert.location['lng'] as num?)?.toDouble() ?? 0.0;

    return AnimatedBuilder(
      animation: _blinkController,
      builder: (context, child) {
        final color = Color.lerp(Colors.red[900], Colors.red[600], _blinkController.value)!;
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: color,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 56, color: Colors.white),
                const SizedBox(height: 8),
                const Text(
                  "🚨 EMERGENCY ALERT!",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Sender: ${alert.senderId}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text("Type: ${alert.alertType} (${alert.severity})", style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text("Message: ${alert.description}", style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              "Location: Lat ${lat.toStringAsFixed(4)}, Lng ${lng.toStringAsFixed(4)}",
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          if (lat != 0.0 && lng != 0.0)
                            InkWell(
                              onTap: () => EmergencyServicesDispatcher.openLocationInMaps(lat: lat, lng: lng),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  children: [
                                    Icon(Icons.directions_outlined, size: 14, color: Colors.blue),
                                    SizedBox(width: 2),
                                    Text("Map", style: TextStyle(fontSize: 11, color: Colors.blue, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text("Time: ${alert.timestamp} | Hops: ${alert.ttlHops}", style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black87,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onDismiss();
                        },
                        icon: const Icon(Icons.close, size: 16),
                        label: const Text("DISMISS", style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green[700],
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onRespond("I am responding to your emergency alert!");
                        },
                        icon: const Icon(Icons.check_circle, size: 16),
                        label: const Text("RESPOND", style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
