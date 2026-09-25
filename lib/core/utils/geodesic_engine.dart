import 'dart:math' as math;
import '../constants/app_constants.dart';
import 'location_helper.dart';

enum GeofenceZone {
  localResponder,  // <= 500m: Audible Siren + Visual Modal + Interactive [RESPOND] / [DISMISS]
  silentSiphon,    // 500m - 1500m: Silent Background Relay + Internet Gateway Hunting
  outOfBounds,     // > 1500m: Hard Ceiling Boundary (Packet dropped to prevent infinite storms)
}

class GeodesicResult {
  final double distanceMeters;
  final double bearingDegrees;
  final String cardinalDirection;
  final GeofenceZone zone;
  final int walkingEtaMinutes;
  final int runningEtaMinutes;

  GeodesicResult({
    required this.distanceMeters,
    required this.bearingDegrees,
    required this.cardinalDirection,
    required this.zone,
    required this.walkingEtaMinutes,
    required this.runningEtaMinutes,
  });

  String get formattedDistance {
    if (distanceMeters < 1000) {
      return "${distanceMeters.toStringAsFixed(0)} m";
    }
    return "${(distanceMeters / 1000).toStringAsFixed(2)} km";
  }

  String get formattedBearing => "${bearingDegrees.toStringAsFixed(0)}° $cardinalDirection";

  String get zoneLabel {
    switch (zone) {
      case GeofenceZone.localResponder:
        return "LOCAL 500M INNER RING";
      case GeofenceZone.silentSiphon:
        return "SILENT SIPHON (GATEWAY HUNT)";
      case GeofenceZone.outOfBounds:
        return "OUT OF BOUNDS (> 1.5 KM)";
    }
  }

  bool get shouldTriggerAudibleSiren => zone == GeofenceZone.localResponder;
  bool get shouldRelayPacket => zone != GeofenceZone.outOfBounds;
}

/// High-Precision Geodesic & Navigation Engine for Emergency Mesh Triage
class GeodesicEngine {
  static const double earthRadiusMeters = 6371000.0; // WGS-84 Mean Earth Radius in meters

  /// Computes Great-Circle Distance using the Haversine Formula
  /// d = 2R * asin(sqrt(sin^2(Δφ/2) + cos(φ1)*cos(φ2)*sin^2(Δλ/2)))
  static double haversineDistance({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final phi1 = _degreesToRadians(lat1);
    final phi2 = _degreesToRadians(lat2);
    final deltaPhi = _degreesToRadians(lat2 - lat1);
    final deltaLambda = _degreesToRadians(lon2 - lon1);

    final a = math.sin(deltaPhi / 2) * math.sin(deltaPhi / 2) +
        math.cos(phi1) * math.cos(phi2) *
        math.sin(deltaLambda / 2) * math.sin(deltaLambda / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  /// Computes Initial Forward Azimuth (True Bearing) from point 1 to point 2
  /// θ = atan2(sin(Δλ)*cos(φ2), cos(φ1)*sin(φ2) − sin(φ1)*cos(φ2)*cos(Δλ))
  static double forwardAzimuth({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final phi1 = _degreesToRadians(lat1);
    final phi2 = _degreesToRadians(lat2);
    final deltaLambda = _degreesToRadians(lon2 - lon1);

    final y = math.sin(deltaLambda) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(deltaLambda);

    final theta = math.atan2(y, x);
    final bearingDegrees = (_radiansToDegrees(theta) + 360.0) % 360.0;
    return bearingDegrees;
  }

  /// Converts bearing angle (0°-360°) into 16-point Compass Cardinal Direction
  static String bearingToCardinal(double bearingDegrees) {
    const directions = [
      "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
      "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"
    ];
    final index = (((bearingDegrees + 11.25) % 360) / 22.5).floor();
    return directions[index % 16];
  }

  /// Classifies a target distance into the 3-Tier Adaptive Geofence
  static GeofenceZone classifyGeofenceZone(double distanceMeters) {
    if (distanceMeters <= AppConstants.localResponderThresholdMeters) {
      return GeofenceZone.localResponder;
    } else if (distanceMeters <= AppConstants.maxSiphonGeofenceCeilingMeters) {
      return GeofenceZone.silentSiphon;
    } else {
      return GeofenceZone.outOfBounds;
    }
  }

  /// Complete Geodesic Evaluation between Responder and Victim
  static GeodesicResult computeNavigationTriage({
    required double responderLat,
    required double responderLng,
    required double victimLat,
    required double victimLng,
  }) {
    final distance = haversineDistance(
      lat1: responderLat,
      lon1: responderLng,
      lat2: victimLat,
      lon2: victimLng,
    );

    final bearing = forwardAzimuth(
      lat1: responderLat,
      lon1: responderLng,
      lat2: victimLat,
      lon2: victimLng,
    );

    final cardinal = bearingToCardinal(bearing);
    final zone = classifyGeofenceZone(distance);

    // Human walking speed: ~1.35 m/s (4.86 km/h)
    // Human running speed: ~3.5 m/s (12.6 km/h)
    final walkingEta = (distance / (1.35 * 60)).ceil();
    final runningEta = (distance / (3.5 * 60)).ceil();

    return GeodesicResult(
      distanceMeters: distance,
      bearingDegrees: bearing,
      cardinalDirection: cardinal,
      zone: zone,
      walkingEtaMinutes: walkingEta < 1 ? 1 : walkingEta,
      runningEtaMinutes: runningEta < 1 ? 1 : runningEta,
    );
  }

  /// Cooperative Indoor Localization: If victim had no GNSS lock (e.g. basement parking),
  /// the surface-level relay node anchors its coordinates and calculates offset estimation.
  static GnssLocationData anchorIndoorTelemetry({
    GnssLocationData? victimRawData,
    GnssLocationData? surfaceRelayData,
    GnssLocationData? responderFix,
    Map<String, dynamic>? victimPacket,
  }) {
    final surface = responderFix ?? surfaceRelayData ?? GnssLocationData(
      latitude: AppConstants.defaultLat,
      longitude: AppConstants.defaultLng,
      accuracy: 65.0,
      altitude: 0.0,
      speed: 0.0,
      heading: 0.0,
      timestamp: DateTime.now(),
    );

    // If victim raw data is provided and has good fix, keep it
    if (victimRawData != null && !victimRawData.isFromCache && victimRawData.accuracy < 25.0) {
      return victimRawData;
    }

    // Otherwise, anchor victim to surface relay entry point with indoor accuracy buffer
    return GnssLocationData(
      latitude: surface.latitude,
      longitude: surface.longitude,
      accuracy: 65.0, // Stamped as indoor proximity buffer (±65m of building entrance)
      altitude: surface.altitude,
      speed: 0.0,
      heading: surface.heading,
      timestamp: DateTime.now(),
      isMocked: false,
      isFromCache: true,
    );
  }

  static double _degreesToRadians(double degrees) => degrees * (math.pi / 180.0);
  static double _radiansToDegrees(double radians) => radians * (180.0 / math.pi);
}
