import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../data/models/emergency_alert.dart';

class SavedAlertsList extends StatelessWidget {
  final List<EmergencyAlert> savedAlerts;
  final VoidCallback onPreloadDemo;
  final VoidCallback onClear;

  const SavedAlertsList({
    super.key,
    required this.savedAlerts,
    required this.onPreloadDemo,
    required this.onClear,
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
              "💾 Saved SOS Alerts (${savedAlerts.length})",
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                  onPressed: onPreloadDemo,
                  icon: const Icon(Icons.dataset, size: 15, color: Colors.indigo),
                  label: const Text("Demo Data", style: TextStyle(fontSize: 11, color: Colors.indigo)),
                ),
                if (savedAlerts.isNotEmpty)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                    onPressed: onClear,
                    icon: const Icon(Icons.delete_outline, size: 15, color: Colors.red),
                    label: const Text("Clear", style: TextStyle(fontSize: 11, color: Colors.red)),
                  )
              ],
            ),
          ],
        ),
        if (savedAlerts.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              "No emergency alerts stored in local Hive DB yet. Tap 'Demo Data' to pre-load presentation sample alerts!",
              style: TextStyle(color: Colors.black45, fontSize: 12),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: savedAlerts.length,
            itemBuilder: (context, index) {
              final alert = savedAlerts[index];

              Color cardBg = Colors.red[50]!;
              Color iconColor = Colors.red;
              if (alert.severity == AppConstants.severityHigh) {
                cardBg = Colors.amber[50]!;
                iconColor = Colors.amber[800]!;
              } else if (alert.severity == AppConstants.severityModerate) {
                cardBg = Colors.green[50]!;
                iconColor = Colors.green[800]!;
              }

              return Card(
                color: cardBg,
                elevation: 1,
                margin: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.emergency, color: iconColor),
                  title: Text(
                    "${alert.alertType} (${alert.severity})",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: iconColor),
                  ),
                  subtitle: Text(
                    "${alert.description}\n"
                    "📍 Lat: ${alert.location['lat']?.toStringAsFixed(4)}, Lng: ${alert.location['lng']?.toStringAsFixed(4)}\n"
                    "⏱️ ${alert.timestamp} | Hops Left: ${alert.ttlHops}",
                    style: const TextStyle(fontSize: 11),
                  ),
                  isThreeLine: true,
                ),
              );
            },
          ),
      ],
    );
  }
}
