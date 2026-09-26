import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/hybrid_network_service.dart';

class HybridStatusBar extends StatelessWidget {
  final HybridNetworkService hybridService;
  final VoidCallback? onOpenSettings;

  const HybridStatusBar({
    super.key,
    required this.hybridService,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final bool isOnline = hybridService.effectiveOnline;
    final int pendingCount = hybridService.pendingOutboxCount;
    final HybridMode mode = hybridService.mode;

    // Premium Pink / Violet / Emerald Color Grading
    final Color statusBg = isOnline ? const Color(0xFFF0FDF4) : const Color(0xFFFAF5FF);
    final Color statusBorder = isOnline ? const Color(0xFFBBF7D0) : const Color(0xFFE9D5FF);
    final Color beaconColor = isOnline ? AppTheme.meshGreen600 : AppTheme.violet600;
    final Color titleColor = isOnline ? AppTheme.meshGreen700 : AppTheme.violet900;
    final Color subtitleColor = isOnline ? const Color(0xFF15803D) : const Color(0xFF7E22CE);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFF1F5F9), width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          // Hybrid Women Safety Network Mode Badge
          Expanded(
            child: InkWell(
              onTap: () => _showModeSwitcherSheet(context),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusBorder, width: 1),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: beaconColor,
                        boxShadow: [
                          BoxShadow(
                            color: beaconColor.withValues(alpha: 0.45),
                            blurRadius: 6,
                            spreadRadius: 1.5,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                isOnline
                                    ? "POLICE 112 & HELPLINE GATEWAY"
                                    : "DEAD-ZONE GUARDIAN MESH ARMED",
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: titleColor,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              if (mode != HybridMode.auto) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppTheme.violet600,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    "SIM",
                                    style: TextStyle(
                                      fontSize: 7.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            isOnline
                                ? "Active • Direct cloud dispatch to Police 112 & Trusted Circle"
                                : "Zero Signal (Basement/Elevator) • Multi-hop mesh relay active",
                            style: TextStyle(
                              fontSize: 9.5,
                              color: subtitleColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Emergency Dispatch Outbox / Reconnection Action
          InkWell(
            onTap: () {
              if (pendingCount > 0 && isOnline) {
                hybridService.triggerReconnectionFlush();
              } else {
                _showModeSwitcherSheet(context);
              }
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: pendingCount > 0
                    ? (isOnline ? AppTheme.meshGreen50 : AppTheme.pink50)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: pendingCount > 0
                      ? (isOnline ? AppTheme.meshGreen500 : AppTheme.pink500)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        pendingCount > 0
                            ? (isOnline ? Icons.local_police_rounded : Icons.outbox_rounded)
                            : Icons.verified_user_rounded,
                        size: 13,
                        color: pendingCount > 0
                            ? (isOnline ? AppTheme.meshGreen700 : AppTheme.pink600)
                            : AppTheme.violet600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        "$pendingCount",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: pendingCount > 0
                              ? (isOnline ? AppTheme.meshGreen700 : AppTheme.pink600)
                              : AppTheme.violet900,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    pendingCount > 0
                        ? (isOnline ? "Dispatch 112" : "In Outbox")
                        : "Protected",
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: pendingCount > 0
                          ? (isOnline ? AppTheme.meshGreen700 : AppTheme.pink600)
                          : AppTheme.violet600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showModeSwitcherSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.tune_rounded, color: AppTheme.violet600, size: 20),
                      SizedBox(width: 8),
                      Text(
                        "Protection Network Mode",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.slate900,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                "When in a dead zone (elevator, basement, dark alley), alerts hop offline through nearby phones until any phone catches cellular signal and notifies Police 112.",
                style: TextStyle(fontSize: 11.5, color: AppTheme.slate600, height: 1.35),
              ),
              const SizedBox(height: 16),

              _buildModeOption(
                ctx,
                mode: HybridMode.auto,
                title: "Live Cellular Auto-Detect (Standard)",
                desc: "Uses real cellular coverage. Automatically arms offline mesh in elevators or basements.",
                isActive: hybridService.mode == HybridMode.auto,
              ),
              const SizedBox(height: 10),
              _buildModeOption(
                ctx,
                mode: HybridMode.forceOffline,
                title: "Offline Dead Zone Mode",
                desc: "Forces 0 cellular bars. SOS packets queue in local Outbox and transmit via offline mesh.",
                isActive: hybridService.mode == HybridMode.forceOffline,
              ),
              const SizedBox(height: 10),
              _buildModeOption(
                ctx,
                mode: HybridMode.forceOnline,
                title: "Online Police 112 Gateway Mode",
                desc: "Full cellular signal. Immediately dispatches live GPS directly to Police 112.",
                isActive: hybridService.mode == HybridMode.forceOnline,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildModeOption(
    BuildContext ctx, {
    required HybridMode mode,
    required String title,
    required String desc,
    required bool isActive,
  }) {
    return InkWell(
      onTap: () {
        hybridService.setMode(mode);
        Navigator.pop(ctx);
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.violet50 : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? AppTheme.violet600 : const Color(0xFFE2E8F0),
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isActive ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: isActive ? AppTheme.violet600 : AppTheme.slate400,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: isActive ? AppTheme.violet900 : AppTheme.slate800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 10.5, color: AppTheme.slate500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
