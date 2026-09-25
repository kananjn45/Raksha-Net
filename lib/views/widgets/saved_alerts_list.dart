import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 23, 42, 0.04),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text("💾", style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  const Text(
                    "Saved SOS Alerts (Hive DB)",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.slate100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${savedAlerts.length} Cached",
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.slate700,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  InkWell(
                    onTap: onPreloadDemo,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Row(
                        children: const [
                          Icon(Icons.dataset_rounded, size: 13, color: Color(0xFF2563EB)),
                          SizedBox(width: 3),
                          Text(
                            "Demo Data",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (savedAlerts.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: onClear,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Row(
                          children: const [
                            Icon(Icons.delete_outline_rounded,
                                size: 13, color: AppTheme.crimson600),
                            SizedBox(width: 2),
                            Text(
                              "Clear",
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.crimson600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Alerts List or Empty Box
          if (savedAlerts.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: AppTheme.slate50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.slate200),
              ),
              child: const Text(
                "No emergency alerts stored in local offline Hive DB yet.\nTap 'Demo Data' to pre-load sample mesh incident alerts!",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.slate400, fontSize: 11),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: savedAlerts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final alert = savedAlerts[index];

                final isCritical = alert.severity == AppConstants.severityCritical;
                final isHigh = alert.severity == AppConstants.severityHigh;

                final Color cardBg = isCritical
                    ? AppTheme.crimson50.withOpacity(0.65)
                    : (isHigh
                        ? AppTheme.warningAmberTint
                        : AppTheme.meshGreen50);

                final Color cardBorder = isCritical
                    ? AppTheme.crimson100
                    : (isHigh
                        ? AppTheme.warningAmberBorder
                        : AppTheme.meshGreen100);

                final Color tagColor = isCritical
                    ? AppTheme.crimson600
                    : (isHigh ? AppTheme.warningAmber : AppTheme.meshGreen600);

                final String lat = (alert.location['lat'] ?? 12.9716).toStringAsFixed(4);
                final String lng = (alert.location['lng'] ?? 77.5946).toStringAsFixed(4);

                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: tagColor,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        "${alert.alertType} (${alert.severity})"
                                            .toUpperCase(),
                                        style: const TextStyle(
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      alert.timestamp,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.slate700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  alert.description,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.slate800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  "GPS: $lat° N, $lng° E • ${alert.ttlHops} Relayed Hops",
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontFamily: 'monospace',
                                    color: AppTheme.slate500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Cloud Sync Status Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: alert.isSyncedToCloud
                                  ? AppTheme.meshGreen50
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: alert.isSyncedToCloud
                                    ? AppTheme.meshGreen500
                                    : cardBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  alert.isSyncedToCloud
                                      ? Icons.cloud_done_rounded
                                      : Icons.outbox_rounded,
                                  size: 11,
                                  color: alert.isSyncedToCloud
                                      ? AppTheme.meshGreen700
                                      : tagColor,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  alert.isSyncedToCloud ? "Cloud Synced" : "Outbox",
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: alert.isSyncedToCloud
                                        ? AppTheme.meshGreen700
                                        : tagColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      // Multi-Hop Path Visualizer Row
                      if (alert.relayPath.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppTheme.slate200),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.alt_route_rounded,
                                  size: 11, color: AppTheme.tacticalIndigo),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  "Path: ${alert.relayPath.join(' ➔ ')}",
                                  style: const TextStyle(
                                    fontSize: 8.5,
                                    fontFamily: 'monospace',
                                    color: AppTheme.slate700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
