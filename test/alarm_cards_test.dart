// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/main.dart';
import 'package:geoalarm/presentation/alarm_cards.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Alinea días, radio y acciones en $brightness a 320 dp', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final actions = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: Column(
              children: [
                for (final (name, radius) in [
                  ('Casa', 100),
                  ('Una alarma con un nombre muy largo', 5000),
                ])
                  AlarmCard(
                    key: ValueKey(radius),
                    name: name,
                    destination: 'Un destino con un nombre muy largo',
                    radius: radius,
                    days: 127,
                    today: 0,
                    activeToday: true,
                    enabled: true,
                    favorite: radius == 100,
                    onFavorite: () {},
                    onToggle: () => actions.add('switch'),
                    onDelete: () => actions.add('delete'),
                    onEdit: () => actions.add('edit'),
                    onMap: () => actions.add('map'),
                  ),
              ],
            ),
          ),
        ),
      );
      Finder inCard(int radius, Finder target) =>
          find.descendant(of: find.byKey(ValueKey(radius)), matching: target);
      final x = tester.getTopLeft(find.text('100 m')).dx;
      for (final radius in [100, 5000]) {
        expect(
          tester.getTopLeft(inCard(radius, find.text('L'))).dx,
          closeTo(x, .01),
        );
        expect(tester.getTopLeft(find.text('$radius m')).dx, closeTo(x, .01));
      }
      expect(
        tester.widget<Icon>(find.byIcon(Icons.favorite)).color,
        brightness == Brightness.dark
            ? const Color(0xffff385b)
            : const Color(0xffe11d48),
      );
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      await tester.tap(inCard(100, find.byTooltip('Expandir alarma')));
      await tester.pumpAndSettle();
      final controls = [
        find.byType(Switch),
        find.byTooltip('Editar alarma'),
        find.byTooltip('Ver en el mapa'),
        find.byTooltip('Eliminar alarma'),
      ];
      for (var i = 0; i < controls.length; i++) {
        final control = controls[i];
        expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
        if (i > 0) {
          expect(
            tester.getCenter(control).dx,
            greaterThan(tester.getCenter(controls[i - 1]).dx),
          );
        }
        await tester.tap(control);
      }
      expect(actions, ['switch', 'edit', 'map', 'delete']);
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Ver'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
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
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(inCard(1, find.byTooltip('Contraer alarma')), findsOneWidget);
      final addFavorite = inCard(2, find.byTooltip('Añadir a favoritos'));
      await tap(addFavorite);
      expect(rows.last['favorite'], true);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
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
