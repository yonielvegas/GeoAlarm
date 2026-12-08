import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef Fields = Map<String, Object?>;

class Native {
  static const _methods = MethodChannel('geoalarm/native');
  static const _events = EventChannel('geoalarm/trip');
  static const _mapLocations = EventChannel('geoalarm/map_location');

  static Stream<Fields> get mapLocations => _mapLocations
      .receiveBroadcastStream()
      .map((event) => Map<String, Object?>.from(event as Map));

  static Future<Object?> send(String method, [Fields? args]) async {
    return _methods.invokeMethod<Object?>(method, args);
  }

  static Future<Fields> read(String method) async =>
      await _methods.invokeMapMethod<String, Object?>(method) ?? {};

  static Future<List<Fields>> rows(String method, Fields args) async {
    final result = await _methods.invokeListMethod<Object?>(method, args);
    return [
      for (final row in result ?? []) Map<String, Object?>.from(row as Map),
    ];
  }

  static Stream<Fields> get trips => _events.receiveBroadcastStream().map(
    (event) => Map<String, Object?>.from(event as Map),
  );
}

final settingsProvider = FutureProvider<Fields>(
  (ref) => Native.read('settings'),
);
final libraryProvider = FutureProvider.autoDispose.family<List<Fields>, String>(
  (ref, kind) => Native.rows('list', {'kind': kind}),
);

final monitoringProvider = FutureProvider.autoDispose<Fields>(
  (ref) => Native.read('monitoringStatus'),
);
