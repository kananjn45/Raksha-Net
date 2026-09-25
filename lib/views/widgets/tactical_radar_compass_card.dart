import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class TacticalRadarCompassCard extends StatefulWidget {
  final double targetLat;
  final double targetLng;
  final String locationName;
  final double distanceMeters;
  final double bearingDegrees;

  const TacticalRadarCompassCard({
    super.key,
    this.targetLat = 28.7585,
    this.targetLng = 77.1093,
    this.locationName = "Tihar Gate 3, Sector 4 Block",
    this.distanceMeters = 350.0,
    this.bearingDegrees = 42.0,
  });

  @override
  State<TacticalRadarCompassCard> createState() =>
      _TacticalRadarCompassCardState();
}

class _TacticalRadarCompassCardState extends State<TacticalRadarCompassCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _radarScanController;

  @override
  void initState() {
    super.initState();
    _radarScanController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _radarScanController.dispose();
    super.dispose();
  }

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
                children: const [
                  Text("🧭", style: TextStyle(fontSize: 16)),
                  SizedBox(width: 8),
                  Text(
                    "Tactical GIS & Bearing HUD",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.tacticalIndigoTint,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppTheme.tacticalIndigoBorder, width: 0.8),
                ),
                child: const Text(
                  "OFFLINE VECTOR CACHE",
                  style: TextStyle(
                    fontSize: 8.5,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppTheme.tacticalIndigo,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Tactical HUD Map Tile
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Row(
              children: [
                // Left Column: Coordinates & Target Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.location_on_rounded,
                              color: AppTheme.crimson500, size: 14),
                          SizedBox(width: 4),
                          Text(
                            "GEO TARGET IDENTIFIED",
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.crimson500,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.locationName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "LAT: ${widget.targetLat.toStringAsFixed(4)}° N • LNG: ${widget.targetLng.toStringAsFixed(4)}° E",
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'monospace',
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Distance & ETA Strip
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.near_me_rounded,
                                    size: 11, color: AppTheme.meshGreen500),
                                const SizedBox(width: 4),
                                Text(
                                  "${widget.distanceMeters.toInt()}m Distance",
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.meshGreen500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "~3 min Foot Relay",
                              style: TextStyle(
                                fontSize: 9.5,
                                color: Color(0xFFE2E8F0),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                // Right Column: Compass Visual HUD
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E293B),
                    border: Border.all(color: const Color(0xFF475569), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Cardinal Points
                      const Positioned(
                        top: 4,
                        child: Text("N",
                            style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF94A3B8))),
                      ),
                      const Positioned(
                        bottom: 4,
                        child: Text("S",
                            style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF94A3B8))),
                      ),
                      const Positioned(
                        left: 5,
                        child: Text("W",
                            style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF94A3B8))),
                      ),
                      const Positioned(
                        right: 5,
                        child: Text("E",
                            style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF94A3B8))),
                      ),

                      // Compass Needle
                      Transform.rotate(
                        angle: (widget.bearingDegrees * 3.14159 / 180),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 3.5,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: AppTheme.crimson600,
                                borderRadius:
                                    BorderRadius.vertical(top: Radius.circular(2)),
                              ),
                            ),
                            Container(
                              width: 3.5,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: Color(0xFF64748B),
                                borderRadius: BorderRadius.vertical(
                                    bottom: Radius.circular(2)),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Center Pivot Pin
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
