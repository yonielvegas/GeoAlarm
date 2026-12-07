import 'dart:math' as math;

class GeoPoint {
  final double latitude;
  final double longitude;
  GeoPoint(this.latitude, this.longitude) {
    if (!latitude.isFinite ||
        latitude.abs() > 90 ||
        !longitude.isFinite ||
        longitude.abs() > 180) {
      throw ArgumentError('Coordenadas inválidas');
    }
  }
}

class GeoAlarm {
  final String name;
  final GeoPoint destination;
  final double radiusMeters;
  GeoAlarm({
    required this.name,
    required this.destination,
    required this.radiusMeters,
  }) {
    if (name.trim().isEmpty ||
        !radiusMeters.isFinite ||
        radiusMeters < 100 ||
        radiusMeters > 5000) {
      throw ArgumentError('Nombre y radio de 100 a 5000 m requeridos');
    }
  }
}

double distanceMeters(GeoPoint a, GeoPoint b) {
  const earthRadius = 6371008.8;
  double radians(double n) => n * math.pi / 180;
  final dLat = radians(b.latitude - a.latitude);
  final dLon = radians(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(radians(a.latitude)) *
          math.cos(radians(b.latitude)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadius * math.asin(math.sqrt(h.clamp(0, 1).toDouble()));
}

enum AlarmState { idle, monitoring, triggered, completed, cancelled }

class GeofenceMonitor {
  final GeoAlarm alarm;
  AlarmState _state = AlarmState.idle;
  AlarmState get state => _state;
  double? _lastDistance;
  double? get lastDistance => _lastDistance;
  GeofenceMonitor(this.alarm);

  void start() {
    if (_state == AlarmState.monitoring) return;
    _lastDistance = null;
    _state = AlarmState.monitoring;
  }

  /// Returns true exactly once per armed alarm. An initial fix inside counts.
  bool update(GeoPoint position) {
    if (_state != AlarmState.monitoring) return false;
    _lastDistance = distanceMeters(position, alarm.destination);
    if (_lastDistance! <= alarm.radiusMeters) {
      _state = AlarmState.triggered;
      return true;
    }
    return false;
  }

  void acknowledge() {
    if (_state == AlarmState.triggered) {
      _state = AlarmState.completed;
      _lastDistance = null;
    }
  }

  void cancel() {
    if (_state == AlarmState.monitoring) _state = AlarmState.cancelled;
  }
}
