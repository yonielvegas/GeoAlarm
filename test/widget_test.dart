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

  testWidgets('Navegación y desactivación de una alarma semanal', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    final modes = <String>[];
    final today = DateTime.now().toIso8601String().split('T').first;
    final alarm = <String, Object?>{
      'id': 8,
      'name': 'La Espiga',
      'destinationLabel': 'Panamá Oeste',
      'latitude': 8.87,
      'longitude': -79.77,
      'radius': 400.0,
      'days': 1 | (1 << 2) | (1 << 4),
      'enabled': true,
      'activeToday': true,
      'favorite': true,
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'list':
          return call.arguments['kind'] == 'alarms' ? [alarm] : <Object?>[];
        case 'settings':
        case 'snapshot':
          return <String, Object?>{};
        case 'setAlarmState':
          expect(call.arguments['id'], 8);
          final mode = call.arguments['mode'] as String;
          modes.add(mode);
          alarm['pausedDate'] = mode == 'today' ? today : null;
          alarm['enabled'] = mode != 'always';
          alarm['activeToday'] = false;
          return {'running': mode != 'always'};
        default:
          throw MissingPluginException(call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pump();
    final navigation = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(
      navigation.destinations.cast<NavigationDestination>().map(
        (item) => item.label,
      ),
      ['Inicio', 'Alarmas', 'Historial', 'Ajustes'],
    );
    await tester.ensureVisible(find.byTooltip('Centrar alarmas activas'));
    await tester.tap(find.byTooltip('Centrar alarmas activas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Abrir La Espiga'));
    await tester.pumpAndSettle();

    expect(find.text('Activa hoy'), findsOneWidget);
    expect(find.byTooltip('Lunes'), findsOneWidget);
    expect(find.byTooltip('Miércoles'), findsOneWidget);
    expect(find.byTooltip('Viernes'), findsOneWidget);
    expect(find.byTooltip('Martes'), findsNothing);
    expect(find.byTooltip('Quitar de favoritos'), findsOneWidget);
    expect(find.text('Iniciar viaje manual'), findsOneWidget);

    await tester.tap(find.text('Desactivar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(modes, isEmpty);

    await tester.tap(find.text('Desactivar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desactivar solo por hoy'));
    await tester.pumpAndSettle();
    expect(find.text('Pausada hoy'), findsOneWidget);
    expect(find.text('Iniciar viaje manual'), findsNothing);

    await tester.tap(find.text('Opciones de pausa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desactivar siempre'));
    await tester.pumpAndSettle();
    expect(find.text('Inactiva'), findsOneWidget);
    expect(modes, ['today', 'always']);
  });
}
