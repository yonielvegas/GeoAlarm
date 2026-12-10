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

  static Stream<Fields> alertStates(String token, Object? initial) async* {
    var value = initial;
    while (value is Map) {
      final status = Map<String, Object?>.from(value);
      yield status;
      if (status['audioState'] == null || !alertCanPlay(status)) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      value = await send('alertPlaybackStatus', {'token': token});
    }
    yield const {'audioState': 'stopped'};
  }

  static Stream<Fields> simulationStates(int id, Fields initial) async* {
    Object? value = initial;
    while (value is Map) {
      yield Map<String, Object?>.from(value);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      value = await send('simulationArrivalStatus', {'id': id});
    }
    yield const {'stopped': true};
  }

  static Stream<Fields> get trips => _events.receiveBroadcastStream().map(
    (event) => Map<String, Object?>.from(event as Map),
  );
}

bool alertCanPlay(Fields status) =>
    const {
      'preparing',
      'focusDelayed',
      'playing',
    }.contains(status['audioState']) ||
    (status['audioState'] == null && status['playing'] == true);

String? alertAudioMessage(Map status) => switch (status['audioState']) {
  'preparing' => 'Preparando el tono…',
  'focusDelayed' => 'Esperando que Android permita reproducir el tono.',
  'focusDenied' => 'Android no concedió el foco de audio.',
  'failed' => 'Android no pudo iniciar el tono.',
  'playing' when status['fallback'] == true =>
    'Audio inaccesible. Se está reproduciendo el tono de GeoAlarm.',
  _ => null,
};

final settingsProvider = FutureProvider<Fields>(
  (ref) => Native.read('settings'),
);
final libraryProvider = FutureProvider.autoDispose.family<List<Fields>, String>(
  (ref, kind) => Native.rows('list', {'kind': kind}),
);

final monitoringProvider = FutureProvider.autoDispose<Fields>(
  (ref) => Native.read('monitoringStatus'),
);
