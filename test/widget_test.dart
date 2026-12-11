// Flutter conserva esta biblioteca para Material 3 en la versión fijada.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';
import 'package:geoalarm/presentation/alarm_cards.dart';
import 'package:geoalarm/presentation/glass.dart';

void main() {
  testWidgets('Guardar conserva el formulario tras un error y edita el ID', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    final writes = <Map<String, Object?>>[];
    Map<String, Object?>? alarm;
    var listFails = false;
    var externalDuplicate = false;
    const verificationError =
        'No se pudieron verificar las alarmas guardadas. Inténtalo de nuevo.';
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'list':
          if (call.arguments['kind'] == 'alarms' && listFails) {
            throw PlatformException(code: 'storage');
          }
          if (call.arguments['kind'] == 'alarms' && externalDuplicate) {
            return [
              {
                'id': 42,
                'name': 'Guardada mientras se editaba',
                'latitude': 8.75,
                'longitude': -79.91,
                'radius': 500,
              },
            ];
          }
          return call.arguments['kind'] == 'alarms' && alarm != null
              ? [alarm]
              : <Object?>[];
        case 'settings':
        case 'snapshot':
        case 'monitoringStatus':
          return <String, Object?>{};
        case 'search':
          return [
            {
              'name':
                  'Sugerencia de prueba con un nombre muy largo para el mapa',
              'latitude': 8.75,
              'longitude': -79.91,
            },
          ];
        case 'save':
          final fields = Map<String, Object?>.from(call.arguments as Map);
          writes.add(fields);
          if (writes.length == 1) {
            throw PlatformException(
              code: 'storage',
              message: 'Error de prueba',
            );
          }
          return alarm = {
            if (fields['id'] == 41 && alarm != null) ...alarm!,
            ...fields,
            'id': 41,
            'enabled': fields['id'] == null ? true : alarm!['enabled'],
          };
        default:
          throw MissingPluginException(call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    listFails = true;
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text(verificationError), findsOneWidget);
    expect(find.byTooltip('Guardar alarma'), findsNothing);
    expect(writes, isEmpty);
    listFails = false;
    final attribution = find.text('© OpenStreetMap contributors');
    expect(attribution.hitTestable(), findsOneWidget);
    expect(tester.widget<Text>(attribution).style!.shadows, isNotEmpty);
    expect(
      tester
          .widget<TextButton>(
            find.ancestor(of: attribution, matching: find.byType(TextButton)),
          )
          .onPressed,
      isNotNull,
    );
    await tap(find.byTooltip('Abrir buscador'));
    expect(find.byType(TextField), findsOneWidget);
    await tap(find.byTooltip('Cerrar buscador'));
    expect(find.byType(TextField), findsNothing);
    await tap(find.byTooltip('Abrir buscador'));
    await tester.enterText(find.byType(TextField), 'Destino');
    await tap(find.byTooltip('Buscar destino'));
    expect(
      find.text('Sugerencia de prueba con un nombre muy largo para el mapa'),
      findsOneWidget,
    );
    await tap(
      find.text('Sugerencia de prueba con un nombre muy largo para el mapa'),
    );
    await tap(find.text('Elegir destino'));
    expect(find.byType(TextField), findsNothing);
    expect(
      find.text('Sugerencia de prueba con un nombre muy largo para el mapa'),
      findsOneWidget,
    );
    expect(find.byTooltip('Guardar alarma').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Simular viaje').hitTestable(), findsOneWidget);
    expect(find.text('Historial').hitTestable(), findsOneWidget);
    final selectedLabel = tester.widget<Text>(
      find.text('Sugerencia de prueba con un nombre muy largo para el mapa'),
    );
    expect(selectedLabel.maxLines, 1);
    expect(selectedLabel.overflow, TextOverflow.ellipsis);
    await tap(find.byTooltip('Guardar alarma'));
    expect(find.byType(Form), findsOneWidget);
    final draftName = find.widgetWithText(TextFormField, 'Nombre de la alarma');
    final draftDestination = find.widgetWithText(TextFormField, 'Destino');
    await tester.enterText(draftName, 'Mi alarma');
    await tester.enterText(draftDestination, 'Mi parada');
    await tap(find.text('Cancelar'));
    await tap(find.text('Continuar editando'));
    expect(
      tester.widget<TextFormField>(draftName).controller!.text,
      'Mi alarma',
    );
    expect(
      tester.widget<TextFormField>(draftDestination).controller!.text,
      'Mi parada',
    );
    expect(writes, isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(find.text('Descartar'));
    expect(find.byType(Form), findsNothing);
    expect(writes, isEmpty);
    expect(find.text('Manualmente'), findsOneWidget);
    expect(find.byIcon(Icons.pin_drop_outlined), findsOneWidget);
    await tap(find.text('Manualmente'));
    final manualFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(manualFields.first, '91');
    await tester.enterText(manualFields.last, '-79,91');
    await tap(find.text('Usar coordenadas'));
    expect(find.text('Ingresa un valor entre -90 y 90'), findsOneWidget);
    await tester.enterText(manualFields.first, '8,75');
    listFails = true;
    await tap(find.text('Usar coordenadas'));
    expect(find.text(verificationError), findsOneWidget);
    expect(find.byType(Form), findsNothing);
    expect(writes, isEmpty);
    listFails = false;
    await tap(find.text('Manualmente'));
    await tester.enterText(manualFields.first, '8,75');
    await tester.enterText(manualFields.last, '-79,91');
    await tap(find.text('Usar coordenadas'));
    final form = find.byType(Form);
    final fields = find.descendant(
      of: form,
      matching: find.byType(TextFormField),
    );
    final name = fields.first;
    final destination = fields.at(1);
    expect(tester.widget<TextFormField>(name).controller!.text, isEmpty);
    expect(tester.widget<TextFormField>(destination).controller!.text, isEmpty);
    await tester.enterText(name, '   ');
    await tester.enterText(destination, '   ');
    await tap(find.descendant(of: form, matching: find.text('Guardar alarma')));
    expect(find.text('Introduce el nombre de la alarma'), findsOneWidget);
    expect(find.text('Introduce el destino'), findsOneWidget);
    expect(writes, isEmpty);
    await tester.enterText(name, 'Alarma de prueba');
    await tap(find.descendant(of: form, matching: find.text('Guardar alarma')));
    expect(find.text('Introduce el destino'), findsOneWidget);
    expect(writes, isEmpty);
    await tester.enterText(destination, ' Campus Central ');
    void expectLockedCoordinates() {
      for (final (index, value) in [(2, '8.75'), (3, '-79.91')]) {
        final field = tester.widget<TextField>(
          find.descendant(
            of: fields.at(index),
            matching: find.byType(TextField),
          ),
        );
        expect(field.readOnly, isTrue);
        expect(field.controller!.text, value);
      }
    }

    expectLockedCoordinates();
    final submit = find.descendant(
      of: form,
      matching: find.text('Guardar alarma'),
    );
    listFails = true;
    await tap(submit);
    expect(find.text(verificationError), findsOneWidget);
    expect(writes, isEmpty);
    listFails = false;
    externalDuplicate = true;
    await tap(submit);
    expect(
      find.text('Ya existe una alarma en estas coordenadas.'),
      findsOneWidget,
    );
    expect(writes, isEmpty);
    externalDuplicate = false;

    await tap(submit);
    expect(find.text('Error de prueba'), findsOneWidget);
    expect(find.text('Alarma de prueba'), findsOneWidget);
    expect(writes.single['id'], isNull);
    expect(alarm, isNull);

    await tap(submit);
    expect(form, findsNothing);
    expect(writes[1], writes[0]);
    expect(alarm!['id'], 41);
    expect(alarm!['enabled'], isTrue);
    expect(writes.last['destinationLabel'], 'Campus Central');
    alarm!['enabled'] = false;
    expect(
      find.text('Sugerencia de prueba con un nombre muy largo para el mapa'),
      findsNothing,
    );
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.mapController!.camera.center.latitude, closeTo(8.75, .0001));
    expect(map.mapController!.camera.center.longitude, closeTo(-79.91, .0001));

    for (final (label, icon) in [
      ('Guardar alarma', Icons.save_outlined),
      ('Simular viaje', Icons.play_arrow_rounded),
    ]) {
      final control = find.byTooltip(label);
      expect(find.text(label), findsNothing);
      expect(
        find.descendant(of: control, matching: find.byIcon(icon)),
        findsOneWidget,
      );
      expect(tester.getSize(control).shortestSide, greaterThanOrEqualTo(48));
    }
    expect(find.byTooltip('Configurar'), findsNothing);
    expect(find.byTooltip('Guardar en favoritos'), findsNothing);
    final save = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Guardar alarma',
    );
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    await tap(find.byTooltip('Abrir buscador'));
    await tap(find.byTooltip('Buscar destino'));
    await tap(
      find.text('Sugerencia de prueba con un nombre muy largo para el mapa'),
    );
    await tap(find.text('Elegir destino'));
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    expect(writes, hasLength(2));

    await tap(find.text('Alarmas'));
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AlarmCard && widget.name == 'Alarma de prueba',
      ),
      findsOneWidget,
    );
    await tap(find.byTooltip('Expandir alarma').first);
    await tap(find.byTooltip('Editar alarma'));
    expectLockedCoordinates();
    expect(
      tester.widget<TextFormField>(name).controller!.text,
      'Alarma de prueba',
    );
    expect(
      tester.widget<TextFormField>(destination).controller!.text,
      'Campus Central',
    );
    await tester.enterText(name, 'Alarma editada');
    await tap(find.descendant(of: form, matching: find.byTooltip('Martes')));
    await tap(find.text('Guardar cambios'));
    expect(writes.last['id'], 41);
    expect(writes.last['days'], 125);
    expect(writes.last.containsKey('enabled'), isFalse);
    expect(alarm!['enabled'], isFalse);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AlarmCard && widget.name == 'Alarma editada',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AlarmCard && widget.name == 'Alarma de prueba',
      ),
      findsNothing,
    );
    await tap(find.text('Inicio'));
    expect(find.text('Alarma editada'), findsOneWidget);

    await tap(find.text('Alarmas'));
    final addFavorite = find.byTooltip('Añadir a favoritos').first;
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: addFavorite,
              matching: find.byIcon(Icons.favorite_border),
            ),
          )
          .color,
      Theme.of(tester.element(addFavorite)).colorScheme.onSurfaceVariant,
    );
    await tap(addFavorite);
    expect(writes.last, {'id': 41, 'favorite': true, 'kind': 'alarms'});
    final removeFavorite = find.byTooltip('Quitar de favoritos').first;
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: removeFavorite,
              matching: find.byIcon(Icons.favorite),
            ),
          )
          .color,
      GlassTheme.favorite(tester.element(removeFavorite)),
    );
    await tap(find.text('Inicio'));
    expect(find.byTooltip('Quitar de favoritos'), findsNothing);
    await tap(find.text('Alarmas'));
    expect(find.byTooltip('Quitar de favoritos'), findsWidgets);
    await tap(find.byTooltip('Quitar de favoritos').first);
    expect(writes.last, {'id': 41, 'favorite': false, 'kind': 'alarms'});
    expect(find.byTooltip('Añadir a favoritos'), findsWidgets);

    alarm!['destinationLabel'] = null;
    await tap(find.text('Inicio'));
    await tap(find.text('Alarmas'));
    final expandLegacy = find.byTooltip('Expandir alarma');
    if (expandLegacy.evaluate().isNotEmpty) await tap(expandLegacy.first);
    await tap(find.byTooltip('Editar alarma'));
    expect(tester.widget<TextFormField>(destination).controller!.text, isEmpty);
    await tap(find.descendant(of: form, matching: find.byTooltip('Lunes')));
    await tap(find.text('Guardar cambios'));
    expect(form, findsNothing);
    expect(writes.last['id'], 41);
    expect(writes.last['days'], 124);
    expect(writes.last['destinationLabel'], isNull);
    expect(alarm!['enabled'], isFalse);
  });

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
      'days': 1 | (1 << 2) | (1 << 4) | (1 << (DateTime.now().weekday - 1)),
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

    expect(find.byType(Switch), findsNothing);
    final arrow = find.byTooltip('Expandir alarma');
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(find.text('Activa hoy'), findsOneWidget);
    expect(find.byTooltip('Lunes: programado'), findsOneWidget);
    expect(find.byTooltip('Miércoles: programado'), findsOneWidget);
    expect(find.byTooltip('Viernes: programado'), findsOneWidget);
    expect(find.byTooltip('Quitar de favoritos'), findsOneWidget);
    expect(find.text('Iniciar viaje manual'), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(modes, isEmpty);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desactivar solo por hoy'));
    await tester.pumpAndSettle();
    expect(find.text('Desactiva hoy'), findsOneWidget);
    expect(find.text('Iniciar viaje manual'), findsNothing);

    await tester.tap(find.byType(Switch));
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
    var focusState = 'focusDelayed';
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'list' => <Object?>[],
        'settings' || 'snapshot' || 'monitoringStatus' => <String, Object?>{},
        'startAlertPreview' => {
          'soundEnabled': true,
          'audioState': 'focusDelayed',
          'alarmVolume': 4,
          'vibrationEnabled': true,
          'vibrationRequested': true,
        },
        'alertPlaybackStatus' => {'audioState': focusState},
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
    expect(
      find.text('Esperando que Android permita reproducir el tono.'),
      findsOneWidget,
    );
    focusState = 'focusDenied';
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Android no concedió el foco de audio.'), findsOneWidget);
    await tester.tap(find.text('Detener alarma'));
    await tester.pumpAndSettle();
    expect(calls.where((name) => name.endsWith('AlertPreview')), [
      'startAlertPreview',
      'stopAlertPreview',
    ]);
    expect(calls, isNot(contains('locate')));
  });

  testWidgets('Inicio sigue posiciones recientes hasta mover el mapa', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const methods = MethodChannel('geoalarm/native');
    const locations = EventChannel('geoalarm/map_location');
    final messenger = tester.binding.defaultBinaryMessenger;
    late MockStreamHandlerEventSink fixes;
    var subscriptions = 0;
    var cancellations = 0;
    var permissionRequests = 0;
    messenger.setMockStreamHandler(
      locations,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          subscriptions++;
          fixes = sink;
        },
        onCancel: (_) => cancellations++,
      ),
    );
    messenger.setMockMethodCallHandler(methods, (call) async {
      switch (call.method) {
        case 'list':
          return <Object?>[];
        case 'settings':
        case 'snapshot':
          return <String, Object?>{};
        case 'requestMapLocationPermission':
          permissionRequests++;
          return null;
        default:
          throw MissingPluginException(call.method);
      }
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(locations, null);
    });

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pumpAndSettle();
    expect(subscriptions, 1);
    final map = find.byType(FlutterMap);
    final controller = tester.widget<FlutterMap>(map).mapController!;
    await tester.ensureVisible(map);
    await tester.tapAt(tester.getCenter(map) + const Offset(-45, -30));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    Marker marker(String label) => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .singleWhere((marker) => (marker.child as Icon).semanticLabel == label);

    final destination = marker('Destino').point;
    final initialCenter = controller.camera.center;

    Future<void> fix(
      double latitude,
      double accuracy, {
      int lifetime = 15000,
    }) async {
      fixes.success({
        'latitude': latitude,
        'longitude': -79.64,
        'accuracy': accuracy,
        'validForMs': lifetime,
      });
      await tester.pump();
      await tester.pump();
    }

    await fix(8.91, 27);
    expect(controller.camera.center, initialCenter);
    expect(marker('Ubicación actual').point.latitude, 8.91);
    expect(
      tester.widget<CircleLayer>(find.byType(CircleLayer)).circles.first.radius,
      27,
    );

    final locate = find.text('Mi ubicación');
    await tester.ensureVisible(locate);
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(controller.camera.center.latitude, closeTo(8.91, .0001));
    expect(controller.camera.center.longitude, closeTo(-79.64, .0001));
    expect(permissionRequests, 0);

    await fix(8.92, 12);
    expect(controller.camera.center.latitude, closeTo(8.92, .0001));
    expect(
      tester.widget<CircleLayer>(find.byType(CircleLayer)).circles.first.radius,
      12,
    );

    await tester.dragFrom(tester.getCenter(map), const Offset(90, 0));
    await tester.pumpAndSettle();
    final manualCenter = controller.camera.center;
    expect(manualCenter.longitude, isNot(closeTo(-79.64, .0001)));

    await fix(8.93, 6);
    expect(controller.camera.center, manualCenter);
    expect(marker('Ubicación actual').point.latitude, 8.93);
    expect(marker('Destino').point, destination);
    await fix(8.99, 1, lifetime: 0);
    expect(marker('Ubicación actual').point.latitude, 8.93);

    fixes.success({'status': 'gps_disabled'});
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      hasLength(1),
    );
    expect(find.text('Activa el GPS para ver tu ubicación.'), findsOneWidget);

    fixes.success({'status': 'location_permission'});
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(locate);
    await tester.tap(locate);
    await tester.pump();
    expect(permissionRequests, 1);
    await tester.pump(const Duration(seconds: 15));
    expect(
      find.text('No hay una ubicación reciente. Intenta con mejor señal.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Historial').last);
    await tester.pumpAndSettle();
    expect(cancellations, 1);
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(subscriptions, 2);
    expect(marker('Destino').point, destination);

    await fix(8.94, 8, lifetime: 500);
    await tester.pump(const Duration(milliseconds: 501));
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      hasLength(1),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(cancellations, 2);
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
          'startSimulationArrival' || 'simulationArrivalStatus' => {
            'id': -2,
            'playing': true,
            'alarmVolume': 4,
          },
          'stopSimulationArrival' || 'save' => null,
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
      await tester.ensureVisible(find.byTooltip('Simular viaje'));
      await tester.tap(find.byTooltip('Simular viaje'));
      for (var step = 0; step < 31; step++) {
        await tester.pump(const Duration(milliseconds: 650));
      }
      expect(
        calls.where((call) => call.method == 'startSimulationArrival'),
        hasLength(1),
      );
      expect(calls.where((call) => call.method == 'save'), isEmpty);
      await tester.tap(find.text('Detener alarma'));
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.method == 'save'), isEmpty);
      expect(
        calls.where((call) => call.method == 'stopSimulationArrival'),
        hasLength(1),
      );
    },
  );
}
