import 'package:geolocator/geolocator.dart';
import '../constants/app_constants.dart';

class LocationHelper {
  static Future<Map<String, double>> getCurrentCoordinates() async {
    try {
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
      return {'lat': position.latitude, 'lng': position.longitude};
    } catch (_) {
      return {'lat': AppConstants.defaultLat, 'lng': AppConstants.defaultLng};
    }
  }

  static Future<(double, double)> getCurrentLocation() async {
    final coords = await getCurrentCoordinates();
    return (coords['lat'] ?? AppConstants.defaultLat, coords['lng'] ?? AppConstants.defaultLng);
  }
}
