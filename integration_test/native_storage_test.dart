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

  for (final kind in ['alarms', 'favorites']) {
    testWidgets('SQLite guarda, actualiza y elimina en $kind', (_) async {
      final id = await channel.invokeMethod<int>('save', {
        'kind': kind,
        ...destination,
      });
      try {
        final saved = (await rows(kind)).singleWhere((row) => row['id'] == id);
        expect(saved['radius'], 750);
        await channel.invokeMethod<int>('save', {
          'kind': kind,
          ...destination,
          'id': id,
          'radius': 5000.0,
        });
        expect(
          (await rows(kind)).singleWhere((row) => row['id'] == id)['radius'],
          5000,
        );
      } finally {
        await channel.invokeMethod<void>('delete', {'kind': kind, 'id': id});
      }
      expect((await rows(kind)).any((row) => row['id'] == id), isFalse);
    }, skip: !Platform.isAndroid);
  }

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

  testWidgets('Un tono inaccesible reproduce GeoAlarm sin vibrar', (_) async {
    try {
      final result = await channel.invokeMapMethod<String, Object?>(
        'startAlertPreview',
        {
          'sound': true,
          'vibration': false,
          'toneUri': 'content://com.geoalarm.missing/no-audio',
        },
      );
      expect(result?['fallback'], isTrue);
      expect(result?['playing'], isTrue);
      expect(result?['vibrationRequested'], isFalse);
    } finally {
      await channel.invokeMethod<void>('stopAlertPreview');
    }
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
      expect(result?['playing'], isTrue);
      expect(result?['alarmVolume'], isA<int>());
    } finally {
      await channel.invokeMethod<void>('stopAlertPreview');
    }
    expect(await rows('history'), before);
  }, skip: !Platform.isAndroid);
}
