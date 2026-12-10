import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('geoalarm/native');
  const destination = {
    'name': 'Destino de integración',
    'latitude': 8.9833,
    'longitude': -79.5167,
    'radius': 750.0,
  };

  Future<List<Map<Object?, Object?>>> rows(String kind) async {
    final result = await channel.invokeListMethod<Object?>('list', {
      'kind': kind,
    });
    return [for (final row in result!) Map<Object?, Object?>.from(row as Map)];
  }

  testWidgets('SQLite guarda, actualiza y elimina favoritos', (_) async {
    final id = await channel.invokeMethod<int>('save', {
      'kind': 'favorites',
      ...destination,
    });
    try {
      final saved = (await rows(
        'favorites',
      )).singleWhere((row) => row['id'] == id);
      expect(saved['radius'], 750);
      await channel.invokeMethod<int>('save', {
        'kind': 'favorites',
        ...destination,
        'id': id,
        'radius': 5000.0,
      });
      expect(
        (await rows(
          'favorites',
        )).singleWhere((row) => row['id'] == id)['radius'],
        5000,
      );
    } finally {
      await channel.invokeMethod<void>('delete', {
        'kind': 'favorites',
        'id': id,
      });
    }
    expect((await rows('favorites')).any((row) => row['id'] == id), isFalse);
  }, skip: !Platform.isAndroid);

  testWidgets('El bridge confirma cinco alarmas y edita el mismo ID', (
    _,
  ) async {
    final ids = <int>[];
    try {
      for (var i = 0; i < 5; i++) {
        final fields = {
          ...destination,
          'name': 'Destino $i',
          'destinationLabel': 'Parada $i',
          'radius': 300.0 + 100 * i,
          'days': 1 << i,
          'sound': i.isEven,
          'vibration': i.isOdd,
        };
        final saved = await channel.invokeMapMethod<String, Object?>('save', {
          'kind': 'alarms',
          ...fields,
        });
        ids.add(saved!['id'] as int);
        expect(saved, containsPair('enabled', true));
        for (final entry in fields.entries) {
          expect(saved, containsPair(entry.key, entry.value));
        }
      }
      expect(ids.toSet(), hasLength(5));
      await channel.invokeMethod<Object?>('setAlarmState', {
        'id': ids.first,
        'mode': 'always',
      });
      final edited = await channel.invokeMapMethod<String, Object?>('save', {
        'kind': 'alarms',
        ...destination,
        'id': ids.first,
        'name': 'Destino editado',
        'latitude': 1.0,
        'longitude': 2.0,
        'radius': 900.0,
        'days': 65,
      });
      expect(edited, containsPair('id', ids.first));
      expect(edited, containsPair('enabled', false));
      expect(edited, containsPair('latitude', destination['latitude']));
      expect(edited, containsPair('longitude', destination['longitude']));
      expect(edited, containsPair('name', 'Destino editado'));
      expect(edited, containsPair('radius', 900.0));
      expect(edited, containsPair('days', 65));

      final favorite = await channel.invokeMapMethod<String, Object?>('save', {
        'kind': 'alarms',
        'id': ids.first,
        'favorite': true,
      });
      expect(favorite, {
        ...edited!,
        'favorite': true,
        'updatedAt': favorite!['updatedAt'],
      });
      final alarms = (await rows(
        'alarms',
      )).where((row) => ids.contains(row['id']));
      expect(alarms, hasLength(5));
      expect(alarms.singleWhere((row) => row['id'] == ids.first), favorite);
    } finally {
      for (final id in ids) {
        await channel.invokeMethod<void>('delete', {
          'kind': 'alarms',
          'id': id,
        });
      }
    }
  }, skip: !Platform.isAndroid);

  testWidgets('El puente rechaza altas con campos obligatorios vacíos', (
    _,
  ) async {
    final before = await rows('alarms');
    for (final fields in <Map<String, Object?>>[
      {'name': '', 'destinationLabel': 'Parada'},
      {'name': '  ', 'destinationLabel': '  '},
      {'destinationLabel': ''},
      {'destinationLabel': '  '},
      {'destinationLabel': null},
      {},
    ]) {
      await expectLater(
        channel.invokeMapMethod<String, Object?>('save', {
          'kind': 'alarms',
          ...destination,
          ...fields,
        }),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'invalid_operation',
          ),
        ),
      );
    }
    expect(await rows('alarms'), before);
  }, skip: !Platform.isAndroid);

  testWidgets('SQLite registra el cierre simulado en el historial', (_) async {
    final id = await channel.invokeMethod<int>('save', {
      'kind': 'history',
      ...destination,
      'phase': 'completed',
    });
    final trip = (await rows('history')).singleWhere((row) => row['id'] == id);
    expect(trip['simulated'], isTrue);
    expect(trip['phase'], 'completed');
  }, skip: !Platform.isAndroid);

  Future<Map<String, Object?>?> alertStatus() =>
      channel.invokeMapMethod<String, Object?>('alertPlaybackStatus', {
        'token': 'preview',
      });

  Future<Map<String, Object?>?> waitForAlert() async {
    for (var attempt = 0; attempt < 80; attempt++) {
      final status = await alertStatus();
      if (!const {
        'preparing',
        'focusDelayed',
      }.contains(status?['audioState'])) {
        return status;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('El tono no alcanzó un estado final.');
  }

  testWidgets('Un tono inaccesible reproduce GeoAlarm sin vibrar', (_) async {
    try {
      final result = await channel
          .invokeMapMethod<String, Object?>('startAlertPreview', {
            'sound': true,
            'vibration': false,
            'toneUri': 'content://com.geoalarm.missing/no-audio',
          });
      expect(result?['audioState'], anyOf('preparing', 'focusDelayed'));
      expect(result?['vibrationRequested'], isFalse);
      final ready = await waitForAlert();
      expect(ready?['fallback'], isTrue);
      expect(ready?['playing'], isTrue);
    } finally {
      await channel.invokeMethod<void>('stopAlertPreview');
    }
  }, skip: !Platform.isAndroid);

  testWidgets('Detener invalida la apertura y cualquier fallback pendiente', (
    _,
  ) async {
    try {
      final pending = await channel
          .invokeMapMethod<String, Object?>('startAlertPreview', {
            'sound': true,
            'vibration': true,
            'toneUri': 'content://com.geoalarm.missing/cancelled',
          });
      expect(pending?['audioState'], anyOf('preparing', 'focusDelayed'));
      expect(pending?['playing'], isFalse);
      expect(pending?['vibrationEnabled'], isTrue);
    } finally {
      await channel.invokeMethod<void>('stopAlertPreview');
    }
    expect(await alertStatus(), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await alertStatus(), isNull);
  }, skip: !Platform.isAndroid);

  testWidgets('La prueba nativa inicia MediaPlayer y conserva el historial', (
    _,
  ) async {
    final before = await rows('history');
    try {
      final result = await channel.invokeMapMethod<String, Object?>(
        'startAlertPreview',
        {'sound': true, 'vibration': false},
      );
      expect(result?['audioState'], anyOf('preparing', 'focusDelayed'));
      expect(result?['alarmVolume'], isA<int>());
      expect((await waitForAlert())?['playing'], isTrue);
    } finally {
      await channel.invokeMethod<void>('stopAlertPreview');
    }
    expect(await rows('history'), before);
  }, skip: !Platform.isAndroid);

  testWidgets('La simulación se detiene por ID sin escribir en SQLite', (
    _,
  ) async {
    final history = await rows('history');
    final alarms = await rows('alarms');
    final first = await channel.invokeMapMethod<String, Object?>(
      'startSimulationArrival',
      {'name': 'Simulación de prueba', 'sound': false, 'vibration': false},
    );
    final id = first!['id'] as int;
    try {
      await channel.invokeMethod<void>('stopSimulationArrival', {'id': id - 1});
      final active = await channel.invokeMethod<Object?>(
        'simulationArrivalStatus',
        {'id': id},
      );
      expect(active, isA<Map<Object?, Object?>>());
      await channel.invokeMethod<void>('stopSimulationArrival', {'id': id});
      expect(
        await channel.invokeMethod<Object?>('simulationArrivalStatus', {
          'id': id,
        }),
        isNull,
      );
      expect(await rows('history'), history);
      expect(await rows('alarms'), alarms);
    } finally {
      await channel.invokeMethod<void>('stopSimulationArrival', {'id': id});
    }
  }, skip: !Platform.isAndroid);
}
