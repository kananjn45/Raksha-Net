import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/hybrid_network_service.dart';

class HybridStatusBar extends StatelessWidget {
  final HybridNetworkService hybridService;
  final VoidCallback onOpenDemo;

  const HybridStatusBar({
    super.key,
    required this.hybridService,
    required this.onOpenDemo,
  });

  @override
  Widget build(BuildContext context) {
    final isOnline = hybridService.effectiveOnline;
    final pendingCount = hybridService.pendingOutboxCount;
    final mode = hybridService.mode;

    final Color statusBg = isOnline ? AppTheme.meshGreen50 : const Color(0xFFFFFBEB);
    final Color statusBorder = isOnline ? AppTheme.meshGreen100 : const Color(0xFFFDE68A);
    final Color beaconColor = isOnline ? AppTheme.meshGreen600 : const Color(0xFFF59E0B);
    final Color titleColor = isOnline ? AppTheme.meshGreen700 : const Color(0xFF92400E);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.slate200, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              // Hybrid Women Safety Network Mode Badge
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: statusBorder),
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
                              color: beaconColor.withOpacity(0.5),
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
                                      : "DEAD ZONE • GUARDIAN MESH ARMED",
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: titleColor,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                if (mode != HybridMode.auto) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppTheme.tacticalIndigo,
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
                            Text(
                              isOnline
                                  ? "Signal Active • Live GPS Auto-Dispatched to Police 112 & Contacts"
                                  : "Zero Signal (Basement/Alley) • Hopping via Bystanders until signal is caught",
                              style: TextStyle(
                                fontSize: 9.5,
                                color: isOnline ? AppTheme.meshGreen700 : const Color(0xFFB45309),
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
                        ? (isOnline ? AppTheme.meshGreen50 : AppTheme.crimson50)
                        : AppTheme.slate100,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: pendingCount > 0
                          ? (isOnline ? AppTheme.meshGreen500 : AppTheme.crimson500)
                          : AppTheme.slate200,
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
                                ? (isOnline ? AppTheme.meshGreen700 : AppTheme.crimson700)
                                : AppTheme.slate600,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$pendingCount",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: pendingCount > 0
                                  ? (isOnline ? AppTheme.meshGreen700 : AppTheme.crimson700)
                                  : AppTheme.slate700,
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
                              ? (isOnline ? AppTheme.meshGreen700 : AppTheme.crimson700)
                              : AppTheme.slate500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showModeSwitcherSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.tune_rounded, color: AppTheme.tacticalIndigo, size: 20),
                      SizedBox(width: 8),
                      Text(
                        "Women Safety Relay Engine (Judge Demo)",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.slate900,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                "Demonstrates the core Women Safety principle: When a woman in a zero-signal dead zone triggers SOS, her packet hops offline through nearby bystander phones until ANY phone catches signal and dispatches to Police 112 & Women Helpline 1091.",
                style: TextStyle(fontSize: 11, color: AppTheme.slate600, height: 1.3),
              ),
              const SizedBox(height: 14),

              _buildModeOption(
                ctx,
                mode: HybridMode.auto,
                title: "1. Live Cellular Coverage Auto-Detect",
                desc: "Uses real phone cellular signal. Automatically arms offline mesh when entering basements or elevators.",
                isActive: hybridService.mode == HybridMode.auto,
              ),
              const SizedBox(height: 8),
              _buildModeOption(
                ctx,
                mode: HybridMode.forceOffline,
                title: "2. Simulate Dead Zone (Metro Parking / Dark Alley)",
                desc: "Victim has 0 cellular bars. SOS packets queue in local Outbox and transmit via BLE & Smart Pendant.",
                isActive: hybridService.mode == HybridMode.forceOffline,
              ),
              const SizedBox(height: 8),
              _buildModeOption(
                ctx,
                mode: HybridMode.forceOnline,
                title: "3. Simulate Relay Catches Signal (Police 112 Gateway)",
                desc: "A nearby bystander phone gets 4G signal. Immediately auto-dispatches live GPS to Police 112 and Women Helpline 1091.",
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
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.tacticalIndigoTint : AppTheme.slate50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? AppTheme.tacticalIndigo : AppTheme.slate200,
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isActive ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: isActive ? AppTheme.tacticalIndigo : AppTheme.slate400,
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
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isActive ? AppTheme.tacticalIndigo : AppTheme.slate800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 10, color: AppTheme.slate500),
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
