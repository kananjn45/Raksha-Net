import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../constants/app_constants.dart';
import 'geodesic_engine.dart';

class GnssLocationData {
  final double latitude;
  final double longitude;
  final double accuracy; // In meters
  final double altitude; // In meters above sea level
  final double speed; // In m/s
  final double heading; // In degrees
  final DateTime timestamp;
  final bool isMocked;
  final bool isFromCache;

  GnssLocationData({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.altitude,
    required this.speed,
    required this.heading,
    required this.timestamp,
    this.isMocked = false,
    this.isFromCache = false,
  });

  String get formattedCoordinates {
    final latDir = latitude >= 0 ? 'N' : 'S';
    final lngDir = longitude >= 0 ? 'E' : 'W';
    return "${latitude.abs().toStringAsFixed(5)}° $latDir, ${longitude.abs().toStringAsFixed(5)}° $lngDir";
  }

  String get formattedAccuracy => "±${accuracy.toStringAsFixed(1)}m GNSS";

  String get googleMapsUrl => "https://maps.google.com/?q=$latitude,$longitude";

  String get policeErssFormat =>
      "GPS[LAT:${latitude.toStringAsFixed(6)},LNG:${longitude.toStringAsFixed(6)},ACC:${accuracy.toStringAsFixed(1)}m,ALT:${altitude.toStringAsFixed(1)}m]";

  String get fixAgeText {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 15) return "Live Fix (Now)";
    if (diff.inMinutes < 60) return "${diff.inMinutes}m ago (Dead Zone Entry)";
    return "${diff.inHours}h ago (Cached)";
  }

  Map<String, double> toMap() => {'lat': latitude, 'lng': longitude};
}

class LocationHelper {
  static GnssLocationData? _cachedLastGnss;

  static GnssLocationData? get lastKnownGnss => _cachedLastGnss;

  /// Returns (latitude, longitude) record for simple callers
  static Future<(double, double)> getCurrentLocation() async {
    final gnss = await getCurrentGnssData();
    return (gnss.latitude, gnss.longitude);
  }

  /// High-accuracy GNSS fix with fallback to last known GPS before entering dead zone
  static Future<GnssLocationData> getCurrentGnssData() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return _fallbackOrCached();
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          return _fallbackOrCached();
        }
      }

      // First check last known position quickly
      Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        _cachedLastGnss = GnssLocationData(
          latitude: lastKnown.latitude,
          longitude: lastKnown.longitude,
          accuracy: lastKnown.accuracy,
          altitude: lastKnown.altitude,
          speed: lastKnown.speed,
          heading: lastKnown.heading,
          timestamp: lastKnown.timestamp,
          isMocked: lastKnown.isMocked,
          isFromCache: true,
        );
      }

      // Acquire fresh high-precision GNSS fix
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 4),
        ),
      );

      final gnss = GnssLocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
        altitude: position.altitude,
        speed: position.speed,
        heading: position.heading,
        timestamp: position.timestamp,
        isMocked: position.isMocked,
        isFromCache: false,
      );

      _cachedLastGnss = gnss;
      return gnss;
    } catch (e) {
      debugPrint("GNSS Fix Error: $e");
      return _fallbackOrCached();
    }
  }

  /// Real-time streaming of GNSS satellite location updates
  static Stream<GnssLocationData> getPositionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 3,
      ),
    ).map((position) {
      final gnss = GnssLocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
        altitude: position.altitude,
        speed: position.speed,
        heading: position.heading,
        timestamp: position.timestamp,
        isMocked: position.isMocked,
        isFromCache: false,
      );
      _cachedLastGnss = gnss;
      return gnss;
    });
  }

  /// Backward-compatible coordinate map
  static Future<Map<String, double>> getCurrentCoordinates() async {
    final gnss = await getCurrentGnssData();
    return gnss.toMap();
  }

  /// High-Precision Haversine Great-Circle Distance
  static double calculateDistanceMeters({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) {
    return GeodesicEngine.haversineDistance(
      lat1: startLat,
      lon1: startLng,
      lat2: endLat,
      lon2: endLng,
    );
  }

  /// Initial Forward Azimuth (True Bearing in Degrees 0°-360°)
  static double calculateBearingDegrees({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) {
    return GeodesicEngine.forwardAzimuth(
      lat1: startLat,
      lon1: startLng,
      lat2: endLat,
      lon2: endLng,
    );
  }

  /// Full 3-Tier Geofence & Navigation Triage Result
  static GeodesicResult computeTriage({
    required double responderLat,
    required double responderLng,
    required double victimLat,
    required double victimLng,
  }) {
    return GeodesicEngine.computeNavigationTriage(
      responderLat: responderLat,
      responderLng: responderLng,
      victimLat: victimLat,
      victimLng: victimLng,
    );
  }

  static GnssLocationData _fallbackOrCached() {
    if (_cachedLastGnss != null) {
      return _cachedLastGnss!;
    }
    return GnssLocationData(
      latitude: AppConstants.defaultLat,
      longitude: AppConstants.defaultLng,
      accuracy: 10.0,
      altitude: 216.0,
      speed: 0.0,
      heading: 0.0,
      timestamp: DateTime.now(),
      isFromCache: true,
    );
  }
}
