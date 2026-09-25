import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/geodesic_engine.dart';

/// Tactical Geodesic Radar & Vector HUD
/// Features real-time Haversine distance, forward azimuth navigation, 16-point cardinal compass,
/// and 3-Tier Adaptive Geofence triage indicators.
class TacticalRadarCompassCard extends StatefulWidget {
  final double targetLat;
  final double targetLng;
  final double? currentLat;
  final double? currentLng;
  final String locationName;
  final String? alertType;
  final String? victimId;
  final double? accuracyMeters;
  final bool isCooperativeAnchor;
  final double defaultDistanceMeters;
  final double defaultBearingDegrees;
  final VoidCallback? onRespond;

  const TacticalRadarCompassCard({
    super.key,
    this.targetLat = 28.7585,
    this.targetLng = 77.1093,
    this.currentLat,
    this.currentLng,
    this.locationName = "Tihar Gate 3, Sector 4 Block",
    this.alertType,
    this.victimId,
    this.accuracyMeters,
    this.isCooperativeAnchor = false,
    this.defaultDistanceMeters = 350.0,
    this.defaultBearingDegrees = 42.0,
    this.onRespond,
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
    // 1. Compute dynamic geodesics using WGS-84 Haversine & Forward Azimuth
    final bool hasLiveOrigin = widget.currentLat != null &&
        widget.currentLng != null &&
        (widget.currentLat != 0.0 || widget.currentLng != 0.0);

    final GeodesicResult triage = hasLiveOrigin
        ? GeodesicEngine.computeNavigationTriage(
            responderLat: widget.currentLat!,
            responderLng: widget.currentLng!,
            victimLat: widget.targetLat,
            victimLng: widget.targetLng,
          )
        : GeodesicResult(
            distanceMeters: widget.defaultDistanceMeters,
            bearingDegrees: widget.defaultBearingDegrees,
            cardinalDirection: GeodesicEngine.bearingToCardinal(widget.defaultBearingDegrees),
            zone: GeodesicEngine.classifyGeofenceZone(widget.defaultDistanceMeters),
            walkingEtaMinutes: (widget.defaultDistanceMeters / (1.35 * 60)).ceil(),
            runningEtaMinutes: (widget.defaultDistanceMeters / (3.5 * 60)).ceil(),
          );

    // 2. Zone-specific styling & triage color coding
    Color zoneBgColor;
    Color zoneTextColor;
    Color zoneBorderColor;
    String zoneBadgeText;
    IconData zoneIcon;

    switch (triage.zone) {
      case GeofenceZone.localResponder:
        zoneBgColor = const Color(0xFFFEF2F2);
        zoneTextColor = AppTheme.crimson600;
        zoneBorderColor = const Color(0xFFFECACA);
        zoneBadgeText = "ZONE 1: LOCAL CITIZEN RESPONDER (≤ 500M)";
        zoneIcon = Icons.warning_amber_rounded;
        break;
      case GeofenceZone.silentSiphon:
        zoneBgColor = AppTheme.tacticalIndigoTint;
        zoneTextColor = AppTheme.tacticalIndigo;
        zoneBorderColor = AppTheme.tacticalIndigoBorder;
        zoneBadgeText = "ZONE 2: SILENT SIPHON (GATEWAY HUNT 500-1500M)";
        zoneIcon = Icons.wifi_find_rounded;
        break;
      case GeofenceZone.outOfBounds:
        zoneBgColor = AppTheme.slate100;
        zoneTextColor = AppTheme.slate600;
        zoneBorderColor = AppTheme.slate300;
        zoneBadgeText = "ZONE 3: OUT OF GEOFENCE BOUNDS (> 1.5KM)";
        zoneIcon = Icons.location_off_rounded;
        break;
    }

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
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: zoneBgColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: zoneBorderColor, width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(zoneIcon, size: 10, color: zoneTextColor),
                    const SizedBox(width: 4),
                    Text(
                      triage.zone == GeofenceZone.localResponder
                          ? "ZONE 1: LOCAL RESPONDER"
                          : triage.zone == GeofenceZone.silentSiphon
                              ? "ZONE 2: SILENT SIPHON"
                              : "ZONE 3: OUT OF BOUNDS",
                      style: TextStyle(
                        fontSize: 8.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        color: zoneTextColor,
                      ),
                    ),
                  ],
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
                // Left Column: Coordinates, Target Info & Dynamic Geodesics
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            widget.isCooperativeAnchor
                                ? Icons.cell_tower_rounded
                                : Icons.location_on_rounded,
                            color: widget.isCooperativeAnchor
                                ? Colors.amber[400]
                                : AppTheme.crimson500,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            widget.isCooperativeAnchor
                                ? "COOPERATIVE PEER ANCHOR"
                                : (widget.alertType != null
                                    ? "GEO TARGET: ${widget.alertType!.toUpperCase()}"
                                    : "GEO TARGET IDENTIFIED"),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: widget.isCooperativeAnchor
                                  ? Colors.amber[400]
                                  : AppTheme.crimson500,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "LAT: ${widget.targetLat.toStringAsFixed(5)}° N • LNG: ${widget.targetLng.toStringAsFixed(5)}° E",
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'monospace',
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      if (widget.victimId != null) ...[
                        const SizedBox(height: 1),
                        Text(
                          "NODE ID: ${widget.victimId} • FIX: ${hasLiveOrigin ? 'HAVERSINE REAL-TIME' : 'PRE-COMPUTED'}",
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontFamily: 'monospace',
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),

                      // Distance, Cardinal Direction & ETA Strip
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.near_me_rounded,
                                    size: 11, color: AppTheme.meshGreen500),
                                const SizedBox(width: 4),
                                Text(
                                  "${triage.formattedDistance} (${triage.cardinalDirection})",
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.meshGreen500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "~${triage.walkingEtaMinutes}m Walk / ${triage.runningEtaMinutes}m Sprint",
                              style: const TextStyle(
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

                // Right Column: Tactical Animated Compass Visual HUD
                Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E293B),
                    border: Border.all(color: const Color(0xFF475569), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.35),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Animated Radar Sweep Ring
                      RotationTransition(
                        turns: _radarScanController,
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: SweepGradient(
                              colors: [
                                Colors.transparent,
                                AppTheme.tacticalIndigo.withOpacity(0.15),
                                AppTheme.meshGreen500.withOpacity(0.25),
                              ],
                              stops: const [0.0, 0.75, 1.0],
                            ),
                          ),
                        ),
                      ),

                      // Compass Concentric Rings
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withOpacity(0.08),
                            width: 1,
                          ),
                        ),
                      ),

                      // Cardinal Points
                      const Positioned(
                        top: 4,
                        child: Text(
                          "N",
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.crimson500,
                          ),
                        ),
                      ),
                      const Positioned(
                        bottom: 4,
                        child: Text(
                          "S",
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                      const Positioned(
                        left: 5,
                        child: Text(
                          "W",
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                      const Positioned(
                        right: 5,
                        child: Text(
                          "E",
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),

                      // Dynamic True Bearing Needle rotated by forward azimuth
                      Transform.rotate(
                        angle: (triage.bearingDegrees * math.pi / 180),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 3.5,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: AppTheme.crimson500,
                                borderRadius:
                                    BorderRadius.vertical(top: Radius.circular(2)),
                              ),
                            ),
                            Container(
                              width: 3.5,
                              height: 24,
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
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(color: const Color(0xFF0F172A), width: 1.5),
                        ),
                      ),

                      // Bearing Angle & Cardinal Badge overlay at bottom
                      Positioned(
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A).withOpacity(0.85),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            "${triage.bearingDegrees.toStringAsFixed(0)}°",
                            style: const TextStyle(
                              fontSize: 7.5,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Tactical Actions Bar: Quick Geodesic Clipboard + Immediate Navigation
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final clipboardText =
                        "RAKSHA EMERGENCY GEO-VECTOR: Lat ${widget.targetLat.toStringAsFixed(5)}, Lng ${widget.targetLng.toStringAsFixed(5)} | Range: ${triage.formattedDistance} | Bearing: ${triage.formattedBearing} | Zone: ${triage.zoneLabel}";
                    Clipboard.setData(ClipboardData(text: clipboardText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("📋 Tactical Geodesic Vector copied to clipboard!"),
                        backgroundColor: AppTheme.tacticalIndigo,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 13, color: AppTheme.slate700),
                  label: const Text(
                    "COPY GEO-VECTOR",
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                      color: AppTheme.slate700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.slate300),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              if (widget.onRespond != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: widget.onRespond,
                    icon: const Icon(Icons.directions_run_rounded, size: 14, color: Colors.white),
                    label: const Text(
                      "DISPATCH TO SCENE",
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.crimson600,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
