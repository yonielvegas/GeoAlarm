// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';
import 'package:geoalarm/presentation/alarm_cards.dart';

void main() {
  testWidgets(
    'Favoritas reordenan sin cerrar tarjetas; borrar requiere confirmación',
    (tester) async {
      tester.view.physicalSize = const Size(720, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final rows = [
        for (final id in [1, 2])
          <String, Object?>{
            'id': id,
            'name': 'Alarma $id con un nombre muy largo',
            'destinationLabel': 'Destino $id con una descripción muy larga',
            'latitude': 8.98,
            'longitude': -79.52,
            'radius': 400,
            'days': 127,
            'enabled': true,
            'favorite': id == 1,
          },
      ];
      const native = MethodChannel('geoalarm/native');
      const trip = MethodChannel('geoalarm/trip');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(trip, (_) async => null);
      messenger.setMockMethodCallHandler(native, (call) async {
        final args = call.arguments;
        switch (call.method) {
          case 'list':
            return args['kind'] == 'alarms' ? rows : [];
          case 'save':
            final saved = rows.singleWhere((row) => row['id'] == args['id']);
            saved['favorite'] = args['favorite'];
            return saved;
          case 'delete':
            rows.removeWhere((row) => row['id'] == args['id']);
            return null;
          case 'snapshot':
          case 'settings':
          case 'monitoringStatus':
            return <String, Object?>{};
          default:
            throw MissingPluginException(call.method);
        }
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(native, null);
        messenger.setMockMethodCallHandler(trip, null);
      });
      Future<void> tap(Finder target) async {
        await Scrollable.ensureVisible(tester.element(target), alignment: .35);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Finder inCard(int id, Finder target) =>
          find.descendant(of: find.byKey(ValueKey(id)), matching: target);

      await tester.pumpWidget(const GeoAlarmApp());
      await tester.pumpAndSettle();
      await tap(find.text('Alarmas'));
      expect(find.byType(AlarmCard), findsNWidgets(2));
      expect(find.byType(Switch), findsNothing);
      await tap(inCard(1, find.byTooltip('Expandir alarma')));
      final favorite = inCard(1, find.byTooltip('Quitar de favoritos'));
      await tap(favorite);
      expect(rows.first['favorite'], false);
      expect(inCard(1, find.byTooltip('Contraer alarma')), findsOneWidget);
      final addFavorite = inCard(
        2,
        find.byWidgetPredicate(
          (widget) =>
              widget is IconButton && widget.tooltip == 'Añadir a favoritos',
        ),
      );
      tester.widget<IconButton>(addFavorite).onPressed!();
      await tester.pumpAndSettle();
      expect(rows.last['favorite'], true);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey(2))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey(1))).dy),
      );

      final remove = inCard(1, find.byTooltip('Eliminar alarma'));
      await tap(remove);
      await tap(find.text('Cancelar'));
      expect(rows.length, 2);
      await tap(remove);
      await tap(find.text('Estoy seguro'));
      expect(rows.single['id'], 2);
      expect(tester.takeException(), isNull);
    },
  );
}
