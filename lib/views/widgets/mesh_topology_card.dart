import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/hybrid_network_service.dart';

class MeshTopologyCard extends StatefulWidget {
  final HybridNetworkService hybridService;

  const MeshTopologyCard({super.key, required this.hybridService});

  @override
  State<MeshTopologyCard> createState() => _MeshTopologyCardState();
}

class _MeshTopologyCardState extends State<MeshTopologyCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  int _activeHopPulseStep = 0;
  bool _isSimulatingPulse = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _triggerSimulatedHop() async {
    if (_isSimulatingPulse) return;
    setState(() {
      _isSimulatingPulse = true;
      _activeHopPulseStep = 1;
    });

    for (int i = 1; i <= 4; i++) {
      await Future.delayed(const Duration(milliseconds: 650));
      if (mounted) {
        setState(() {
          _activeHopPulseStep = i + 1;
        });
      }
    }

    await Future.delayed(const Duration(milliseconds: 1000));
    if (mounted) {
      setState(() {
        _isSimulatingPulse = false;
        _activeHopPulseStep = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = widget.hybridService.effectiveOnline;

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
                children: const [
                  Icon(Icons.shield_outlined, size: 18, color: AppTheme.slate700),
                  SizedBox(width: 8),
                  Text(
                    "Women Safety Relay & Police Dispatch Chain",
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: _triggerSimulatedHop,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _isSimulatingPulse
                        ? AppTheme.crimson50
                        : AppTheme.tacticalIndigoTint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _isSimulatingPulse
                          ? AppTheme.crimson500
                          : AppTheme.tacticalIndigoBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isSimulatingPulse
                            ? Icons.sensors_rounded
                            : Icons.play_arrow_rounded,
                        size: 13,
                        color: _isSimulatingPulse
                            ? AppTheme.crimson600
                            : AppTheme.tacticalIndigo,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isSimulatingPulse ? "Hopping to 112..." : "Simulate Hop",
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: _isSimulatingPulse
                              ? AppTheme.crimson700
                              : AppTheme.tacticalIndigo,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Interconnected Topology Node Graph
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A), // Tactical Dark Blueprint
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              children: [
                // Upper Tier: Smart Pendant & Victim Phone
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildTopologyNode(
                      title: "Smart Pendant",
                      subtitle: "ESP32 Wearable",
                      protocol: "Scream / Panic Trig",
                      icon: Icons.notifications_active_rounded,
                      isActive: true,
                      isHighlighted: _activeHopPulseStep == 1,
                      accentColor: const Color(0xFF38BDF8),
                    ),
                    _buildVectorLink(
                      label: "BLE DISCREET",
                      isPulsing: _activeHopPulseStep == 1 || _activeHopPulseStep == 2,
                    ),
                    _buildTopologyNode(
                      title: "Victim Phone",
                      subtitle: "In Deadzone",
                      protocol: "Zero Cellular Bars",
                      icon: Icons.phone_android_rounded,
                      isActive: true,
                      isHighlighted: _activeHopPulseStep == 2,
                      accentColor: AppTheme.crimson500,
                    ),
                  ],
                ),

                // Vertical Connector to bystander mesh
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      const SizedBox(width: 60),
                      _buildVerticalVector(
                        isPulsing: _activeHopPulseStep == 2 || _activeHopPulseStep == 3,
                      ),
                      const SizedBox(width: 60),
                    ],
                  ),
                ),

                // Lower Tier: Bystanders & Police 112 Gateway
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildTopologyNode(
                      title: "Bystander #1",
                      subtitle: "Nearby Citizen",
                      protocol: "Offline BLE Relay",
                      icon: Icons.person_pin_circle_rounded,
                      isActive: true,
                      isHighlighted: _activeHopPulseStep == 3,
                      accentColor: const Color(0xFF818CF8),
                    ),
                    _buildVectorLink(
                      label: "GUARDIAN MESH",
                      isPulsing: _activeHopPulseStep == 3 || _activeHopPulseStep == 4,
                    ),
                    _buildTopologyNode(
                      title: "Relay Gateway",
                      subtitle: "Catches 4G Signal",
                      protocol: "Auto-Bridge to 112",
                      icon: Icons.cell_tower_rounded,
                      isActive: true,
                      isHighlighted: _activeHopPulseStep == 4,
                      accentColor: const Color(0xFFFBBF24),
                    ),
                    _buildVectorLink(
                      label: "DISPATCH",
                      isPulsing: _activeHopPulseStep >= 4,
                    ),
                    _buildTopologyNode(
                      title: "Police 112 / 1091",
                      subtitle: isOnline ? "PCR Van Dispatched" : "Awaiting Relay Signal",
                      protocol: isOnline ? "Live Cloud GPS" : "Queued in Mesh",
                      icon: Icons.local_police_rounded,
                      isActive: isOnline,
                      isHighlighted: _activeHopPulseStep == 5,
                      accentColor: isOnline ? AppTheme.meshGreen500 : AppTheme.slate500,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Footnote telemetry summary
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.slate50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.slate200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: const [
                    Icon(Icons.shield_outlined, size: 13, color: AppTheme.crimson600),
                    SizedBox(width: 5),
                    Text(
                      "Relay Principle: Victim (Deadzone) ➔ Bystander ➔ Phone with Signal ➔ Police 112",
                      style: TextStyle(
                        fontSize: 9,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        color: AppTheme.slate700,
                      ),
                    ),
                  ],
                ),
                Text(
                  "MAX: 5 HOPS",
                  style: const TextStyle(
                    fontSize: 9,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppTheme.meshGreen700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopologyNode({
    required String title,
    required String subtitle,
    required String protocol,
    required IconData icon,
    required bool isActive,
    required bool isHighlighted,
    required Color accentColor,
  }) {
    return Container(
      width: 78,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: isHighlighted
            ? accentColor.withValues(alpha: 0.25)
            : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isHighlighted ? accentColor : const Color(0xFF334155),
          width: isHighlighted ? 1.5 : 1,
        ),
        boxShadow: isHighlighted
            ? [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.5),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Column(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: accentColor, size: 14),
          ),
          const SizedBox(height: 3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 7.5,
              color: Colors.white.withValues(alpha: 0.7),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              protocol,
              style: TextStyle(
                fontSize: 6.5,
                fontFamily: 'monospace',
                color: accentColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVectorLink({required String label, required bool isPulsing}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 2,
              color: isPulsing ? AppTheme.crimson500 : const Color(0xFF475569),
            ),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPulsing ? AppTheme.crimson500 : const Color(0xFF64748B),
              ),
            ),
            Container(
              width: 14,
              height: 2,
              color: isPulsing ? AppTheme.crimson500 : const Color(0xFF475569),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 5.5,
            fontFamily: 'monospace',
            color: isPulsing ? AppTheme.crimson500 : const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }

  Widget _buildVerticalVector({required bool isPulsing}) {
    return Column(
      children: [
        Container(
          width: 2,
          height: 10,
          color: isPulsing ? AppTheme.crimson500 : const Color(0xFF475569),
        ),
        Icon(
          Icons.arrow_downward_rounded,
          size: 10,
          color: isPulsing ? AppTheme.crimson500 : const Color(0xFF475569),
        ),
      ],
    );
  }
}
