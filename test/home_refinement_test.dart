// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';

const _saved = {
  'id': 1,
  'name': 'Parada favorita',
  'destinationLabel': 'Terminal',
  'latitude': 8.75,
  'longitude': -79.91,
  'radius': 300.0,
  'days': 127,
  'enabled': false,
  'activeToday': false,
  'favorite': true,
};

Future<void> _open(
  WidgetTester tester,
  List<Map<String, Object>> alarms,
) async {
  const native = MethodChannel('geoalarm/native');
  const trip = MethodChannel('geoalarm/trip');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    native,
    (call) async => switch (call.method) {
      'list' => call.arguments['kind'] == 'alarms' ? alarms : [],
      'save' => throw StateError('Selecting a favorite must not write storage'),
      _ => <String, Object?>{},
    },
  );
  messenger.setMockMethodCallHandler(trip, (_) async => null);
  addTearDown(() {
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(trip, null);
  });
  await tester.pumpWidget(const GeoAlarmApp());
  await tester.pumpAndSettle();
}

const _help = 'Guarda este punto como alarma';

void main() {
  testWidgets('favoritas se actualizan y el mapa reutiliza la alarma', (
    tester,
  ) async {
    final alarms = [Map<String, Object>.of(_saved)];
    await _open(tester, alarms);
    final favorite = find.widgetWithText(TextButton, 'Parada favorita');
    await tester.ensureVisible(favorite);
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect(find.text('300 m'), findsOneWidget);
    expect(find.text(_help), findsNothing);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.save_outlined),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.mapController?.camera.center.latitude, closeTo(8.75, .0001));
    await tester.tap(find.text('Alarmas'));
    await tester.pumpAndSettle();
    alarms[0]['favorite'] = false;
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alarmas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Favoritas'), findsNothing);
  });

  testWidgets('revela el mapa al seleccionar una favorita desplazada', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, [Map<String, Object>.of(_saved)]);

    final map = find.byType(FlutterMap);
    final navigation = find.byType(NavigationBar);
    final favorite = find.widgetWithText(TextButton, 'Parada favorita');
    final mapTop = tester.getTopLeft(map).dy;
    final navBounds = tester.getRect(navigation);
    await tester.ensureVisible(favorite);
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    await tester.ensureVisible(favorite);
    expect(tester.getTopLeft(map).dy, lessThan(mapTop));
    await tester.tap(favorite);
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(map).dy, closeTo(mapTop, 16));
    expect(tester.getRect(navigation), navBounds);
    expect(tester.widget<NavigationBar>(navigation).selectedIndex, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('buscador compacto y acciones equilibradas a 320 dp', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, []);
    final map = find.byType(FlutterMap);
    final location = find.widgetWithText(OutlinedButton, 'Mi ubicación');
    final manual = find.widgetWithText(OutlinedButton, 'Manualmente');
    expect(tester.getSize(location), tester.getSize(manual));
    expect(
      tester.getRect(location).top - tester.getRect(map).bottom,
      greaterThanOrEqualTo(12),
    );
    expect(tester.getSize(location).width * 2 + 8, tester.getSize(map).width);
    final input = find.byType(TextField);
    expect(input, findsNothing);
    await tester.tap(find.byTooltip('Abrir buscador'));
    await tester.pumpAndSettle();
    expect(input, findsOneWidget);
    final close = find.byTooltip('Cerrar buscador');
    expect(
      tester.getRect(close).left,
      greaterThanOrEqualTo(tester.getRect(input).right),
    );
    expect(
      tester.getRect(input).overlaps(tester.getRect(close).translate(-8, 0)),
      isTrue,
    );
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ayuda aparece al tocar punto, caduca y se limpia al navegar', (
    tester,
  ) async {
    await _open(tester, []);
    final map = find.byType(FlutterMap);
    await tester.tapAt(tester.getCenter(map));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text(_help), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(_help), findsNothing);
    await tester.tapAt(tester.getCenter(map) + const Offset(30, -20));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text(_help), findsOneWidget);
    await tester.tap(find.text('Alarmas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(find.text(_help), findsNothing);
  });
}
