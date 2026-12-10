import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';

const _alarm = {
  'id': 7,
  'name': 'Estación de intercambio del Corredor Sur',
  'destinationLabel': 'Ciudad de Panamá',
  'latitude': 8.98,
  'longitude': -79.52,
  'radius': 400.0,
  'days': 127,
  'enabled': true,
  'activeToday': true,
  'favorite': true,
};

void _mockNative(WidgetTester tester, {List<String>? calls}) {
  const channel = MethodChannel('geoalarm/native');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls?.add(call.method);
    return switch (call.method) {
      'list' when call.arguments['kind'] == 'alarms' => [_alarm],
      'list' => [],
      'settings' || 'snapshot' => <String, Object?>{},
      'monitoringStatus' => {'fullScreenAllowed': false},
      'openFullScreenSettings' => null,
      _ => throw MissingPluginException(call.method),
    };
  });
  const tripChannel = MethodChannel('geoalarm/trip');
  messenger.setMockMethodCallHandler(tripChannel, (_) async => null);
  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(tripChannel, null);
  });
}

void main() {
  testWidgets('Inicio, Alarmas y Ajustes a 320 dp y texto al 200 %', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final calls = <String>[];
    _mockNative(tester, calls: calls);

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FlutterMap)).height, greaterThan(340));
    final center = find.byTooltip('Centrar alarmas activas');
    expect(tester.getSize(center).shortestSide, greaterThanOrEqualTo(48));
    expect(center.hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('© OpenStreetMap contributors'));

    expect(
      find.text('© OpenStreetMap contributors').hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Alarmas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Expandir alarma'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Editar alarma'));
    expect(find.byTooltip('Editar alarma').hitTestable(), findsOneWidget);
    expect(
      tester.getSize(find.byTooltip('Editar alarma')).shortestSide,
      greaterThanOrEqualTo(48),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Notificación de llegada'));
    expect(find.text('Notificación de llegada').hitTestable(), findsOneWidget);
    final permission = find.text('Permitir pantalla de alarma');
    await tester.ensureVisible(permission);
    expect(permission.hitTestable(), findsOneWidget);
    await tester.tap(permission);
    await tester.pumpAndSettle();
    expect(calls, contains('openFullScreenSettings'));
    expect(tester.takeException(), isNull);
  });
}
