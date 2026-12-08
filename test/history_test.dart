import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';

void main() {
  testWidgets('El historial agrupa llegadas locales y abre su instantánea', (
    tester,
  ) async {
    Map<String, Object?> arrival(
      String name,
      DateTime? activation, {
      String phase = 'completed',
      bool simulated = false,
    }) => {
      'name': name,
      'phase': phase,
      'simulated': simulated,
      'triggeredAt': activation?.toUtc().millisecondsSinceEpoch,
      'startedAt': 10,
      'endedAt': 20,
      'latitude': 8.91,
      'longitude': -79.71,
      'radius': 350.0,
    };

    final history = [
      arrival('Antes de medianoche', DateTime(2026, 12, 13, 23, 55)),
      arrival('Alarma anterior', null),
      arrival('Simulación', DateTime(2026, 12, 14, 14), simulated: true),
      arrival('Después de medianoche', DateTime(2026, 12, 14, 0, 5)),
      arrival('Cancelación', DateTime(2026, 12, 15), phase: 'cancelled'),
      arrival('Viaje activo', null, phase: 'active'),
      arrival(
        'Llegada actual',
        DateTime(2026, 12, 14, 10, 30),
        phase: 'triggered',
      ),
    ];
    const channel = MethodChannel('geoalarm/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    var empty = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'list' when call.arguments['kind'] == 'history' && !empty => history,
        'list' => <Object?>[],
        'settings' || 'snapshot' => <String, Object?>{},
        _ => throw MissingPluginException(call.method),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const GeoAlarmApp());
    await tester.pump();
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();

    expect(find.text('Simulación'), findsNothing);
    expect(find.text('Cancelación'), findsNothing);
    expect(find.text('Viaje activo'), findsNothing);
    expect(find.text('14 de diciembre de 2026'), findsOneWidget);
    expect(find.text('13 de diciembre de 2026'), findsOneWidget);
    expect(find.text('Fecha de activación desconocida'), findsOneWidget);
    expect(find.text('Hora de activación desconocida'), findsOneWidget);
    expect(find.text('10:30'), findsOneWidget);
    expect(find.text('00:05'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Llegada actual')).dy,
      lessThan(tester.getTopLeft(find.text('Después de medianoche')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Después de medianoche')).dy,
      lessThan(tester.getTopLeft(find.text('13 de diciembre de 2026')).dy),
    );
    final mapButton = find.byTooltip(
      'Ver destino de Llegada actual en el mapa',
    );
    expect(tester.getSize(mapButton).shortestSide, greaterThanOrEqualTo(48));
    expect(find.text('Ver destino de Llegada actual en el mapa'), findsNothing);
    await tester.tap(mapButton);
    await tester.pumpAndSettle();

    expect(find.text('Destino histórico'), findsOneWidget);
    expect(find.text('Radio de Llegada actual · 350 m'), findsOneWidget);
    final circle = tester
        .widget<CircleLayer>(find.byType(CircleLayer))
        .circles
        .single;
    expect(circle.point.latitude, 8.91);
    expect(circle.point.longitude, -79.71);
    expect(circle.radius, 350);
    expect(circle.useRadiusInMeter, isTrue);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Llegada actual'), findsOneWidget);

    empty = true;
    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hay llegadas registradas.'), findsOneWidget);
  });
}
