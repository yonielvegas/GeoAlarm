// Flutter conserva esta biblioteca para Material 3 en la versión fijada.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';

void main() {
  testWidgets('GeoAlarm abre sin red y con almacenamiento vacío', (
    tester,
  ) async {
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'list' => <Map<String, Object?>>[],
        'settings' => <String, Object?>{},
        'snapshot' => <String, Object?>{},
        _ => throw MissingPluginException(call.method),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    // La vinculación de flutter_test devuelve HTTP 400 sin acceder a la red.
    await tester.pumpWidget(const ProviderScope(child: GeoAlarmApp()));
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'GeoAlarm');
    expect(find.byType(Scaffold), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La pérdida de GPS retira la distancia del viaje', (
    tester,
  ) async {
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'snapshot' => <String, Object?>{
          'id': 1,
          'name': 'Parada de prueba',
          'phase': 'active',
          'gps': 'stale',
          'distance': 1200.0,
        },
        'list' => <Map<String, Object?>>[],
        'settings' => <String, Object?>{},
        _ => throw MissingPluginException(call.method),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pump();

    expect(find.text('Viaje a Parada de prueba'), findsOneWidget);
    expect(find.text('Se perdió la señal GPS'), findsOneWidget);
    expect(find.textContaining('en línea recta'), findsNothing);
    expect(find.text('Cancelar viaje'), findsOneWidget);
  });
}
