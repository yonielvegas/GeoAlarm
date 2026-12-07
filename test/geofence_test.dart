import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/domain/geofence.dart';

void main() {
  final origin = GeoPoint(0, 0);

  GeoAlarm alarm({double radius = 1000, String name = 'Prueba'}) =>
      GeoAlarm(name: name, destination: origin, radiusMeters: radius);

  group('Validación', () {
    test('admite los extremos de latitud y longitud', () {
      for (final latitude in [-90.0, 90.0]) {
        for (final longitude in [-180.0, 180.0]) {
          final point = GeoPoint(latitude, longitude);
          expect(point.latitude, latitude);
          expect(point.longitude, longitude);
        }
      }
    });

    test('rechaza coordenadas fuera de rango o no finitas', () {
      for (final value in [
        -90.001,
        90.001,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(() => GeoPoint(value, 0), throwsArgumentError);
      }
      for (final value in [
        -180.001,
        180.001,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(() => GeoPoint(0, value), throwsArgumentError);
      }
    });

    test('admite radios de 100 y 5000 metros', () {
      expect(alarm(radius: 100).radiusMeters, 100);
      expect(alarm(radius: 5000).radiusMeters, 5000);
    });

    test('rechaza nombres vacíos y radios fuera de rango o no finitos', () {
      expect(() => alarm(name: ''), throwsArgumentError);
      expect(() => alarm(name: '  '), throwsArgumentError);
      for (final radius in [
        99.999,
        5000.001,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(() => alarm(radius: radius), throwsArgumentError);
      }
    });
  });

  group('Distancia', () {
    test('es cero entre dos puntos iguales', () {
      expect(distanceMeters(origin, origin), 0);
    });

    test('un grado de latitud equivale aproximadamente a 111.2 km', () {
      expect(distanceMeters(origin, GeoPoint(1, 0)), closeTo(111195, 15));
    });

    test('toma el arco corto al cruzar el antimeridiano', () {
      expect(
        distanceMeters(GeoPoint(0, 179.99), GeoPoint(0, -179.99)),
        closeTo(2224, 2),
      );
    });
  });

  group('Geocerca', () {
    for (final radius in [100.0, 5000.0]) {
      test('distingue el interior y exterior junto al radio de $radius m', () {
        final monitor = GeofenceMonitor(alarm(radius: radius))..start();
        // Un grado sobre el ecuador mide aproximadamente 111 195,08 m.
        final outside = GeoPoint(0, (radius + 0.5) / 111195.08);
        final inside = GeoPoint(0, (radius - 0.5) / 111195.08);

        expect(monitor.update(outside), isFalse);
        expect(monitor.lastDistance, greaterThan(radius));
        expect(monitor.state, AlarmState.monitoring);
        expect(monitor.update(inside), isTrue);
        expect(monitor.lastDistance, lessThan(radius));
        expect(monitor.state, AlarmState.triggered);
      });
    }

    test('el límite exacto se incluye en la geocerca', () {
      final boundary = GeoPoint(0, 0.009);
      final radius = distanceMeters(boundary, origin);
      final monitor = GeofenceMonitor(alarm(radius: radius))..start();

      expect(monitor.update(boundary), isTrue);
      expect(monitor.lastDistance, radius);
    });

    test('la primera posición dentro dispara una sola vez por armado', () {
      final monitor = GeofenceMonitor(alarm())..start();
      expect(monitor.update(origin), isTrue);
      expect(monitor.update(GeoPoint(0.02, 0)), isFalse);
      expect(monitor.update(origin), isFalse);
      expect(monitor.state, AlarmState.triggered);
    });

    test('arrancar de nuevo durante el monitoreo conserva la lectura', () {
      final monitor = GeofenceMonitor(alarm())..start();
      expect(monitor.update(GeoPoint(0.02, 0)), isFalse);
      final distance = monitor.lastDistance;

      monitor.start();

      expect(monitor.state, AlarmState.monitoring);
      expect(monitor.lastDistance, distance);
    });

    test('cancelar descarta posiciones y rearmar inicia un viaje nuevo', () {
      final monitor = GeofenceMonitor(alarm())..start();
      expect(monitor.update(GeoPoint(0.02, 0)), isFalse);
      monitor.cancel();

      expect(monitor.state, AlarmState.cancelled);
      expect(monitor.update(origin), isFalse);

      monitor.start();

      expect(monitor.lastDistance, isNull);
      expect(monitor.update(origin), isTrue);
    });

    test('el monitor inactivo ignora las posiciones', () {
      final monitor = GeofenceMonitor(alarm());
      expect(monitor.state, AlarmState.idle);
      expect(monitor.update(origin), isFalse);
      expect(monitor.lastDistance, isNull);
    });

    test('reconocer una llegada completa el viaje una sola vez', () {
      final monitor = GeofenceMonitor(alarm())..start();
      expect(monitor.update(origin), isTrue);

      monitor.acknowledge();
      expect(monitor.state, AlarmState.completed);
      monitor.acknowledge();

      expect(monitor.state, AlarmState.completed);
      expect(monitor.update(origin), isFalse);
    });
  });
}
