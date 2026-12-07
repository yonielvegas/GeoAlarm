// Flutter conserva esta biblioteca para Material 3 en la versión fijada.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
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
    expect(find.text('Cancelar viaje'), findsNothing);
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
    expect(find.text('Iniciar viaje manual'), findsNothing);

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

  testWidgets('Probar alarma usa el puente nativo y detiene la prueba', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final calls = <String>[];
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'list' => <Object?>[],
        'settings' || 'snapshot' || 'monitoringStatus' => <String, Object?>{},
        'startAlertPreview' => {
          'soundEnabled': true,
          'playing': true,
          'alarmVolume': 4,
          'vibrationEnabled': true,
          'vibrationRequested': true,
        },
        'stopAlertPreview' => null,
        _ => throw MissingPluginException(call.method),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pump();
    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Probar alarma'));
    await tester.pumpAndSettle();
    expect(find.text('Prueba de alarma'), findsOneWidget);
    await tester.tap(find.text('Detener alarma'));
    await tester.pumpAndSettle();
    expect(calls.where((name) => name.endsWith('AlertPreview')), [
      'startAlertPreview',
      'stopAlertPreview',
    ]);
    expect(calls, isNot(contains('locate')));
  });

  testWidgets('Mi ubicación obtiene una posición y centra el mapa', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'list' => <Object?>[],
        'settings' || 'snapshot' => <String, Object?>{},
        'locate' => {
          'latitude': 8.91,
          'longitude': -79.64,
          'validForMs': 15000,
        },
        _ => throw MissingPluginException(call.method),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Mi ubicación'));
    await tester.tap(find.text('Mi ubicación'));
    await tester.pumpAndSettle();
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.mapController!.camera.center.latitude, closeTo(8.91, .0001));
    expect(map.mapController!.camera.center.longitude, closeTo(-79.64, .0001));
    expect(find.byIcon(Icons.my_location), findsWidgets);
    expect(find.text('Guardar alarma'), findsNothing);
  });

  testWidgets(
    'La llegada simulada inicia la alerta y registra solo al detener',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final calls = <MethodCall>[];
      const channel = MethodChannel('geoalarm/native');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'list' => <Object?>[],
          'settings' || 'snapshot' => <String, Object?>{},
          'startAlertPreview' => {'playing': true, 'alarmVolume': 4},
          'stopAlertPreview' || 'save' => null,
          _ => throw MissingPluginException(call.method),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const GeoAlarmApp());
      await tester.pumpAndSettle();
      await tester.tapAt(
        tester.getTopLeft(find.byType(FlutterMap)) + const Offset(80, 140),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Simular viaje'));
      await tester.tap(find.text('Simular viaje'));
      for (var step = 0; step < 31; step++) {
        await tester.pump(const Duration(milliseconds: 650));
      }
      expect(
        calls.where((call) => call.method == 'startAlertPreview'),
        hasLength(1),
      );
      expect(calls.where((call) => call.method == 'save'), isEmpty);
      await tester.tap(find.text('Detener alarma'));
      await tester.pumpAndSettle();
      final save = calls.singleWhere((call) => call.method == 'save');
      expect(save.arguments['kind'], 'history');
      expect(save.arguments['phase'], 'completed');
      expect(
        calls.where((call) => call.method == 'stopAlertPreview'),
        hasLength(1),
      );
    },
  );
}
