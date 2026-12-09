// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/presentation/alarm_cards.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Tarjeta y modal a 320 dp, texto al 200%, oscuro=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const name =
          'Estación de intercambio metropolitano del corredor occidental y centro de conexiones del distrito';
      bool? confirmed;
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  AlarmCard(
                    name: name,
                    destination: 'Terminal Metropolitana de Panamá Oeste',
                    radius: 5000,
                    days: 127,
                    today: 2,
                    activeToday: true,
                    enabled: true,
                    favorite: true,
                    onFavorite: () {},
                    onToggle: () {},
                    onDelete: () async =>
                        confirmed = await confirmAlarmDeletion(context, name),
                    onEdit: () {},
                    onMap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.text(name)).overflow,
        TextOverflow.ellipsis,
      );
      await tester.tap(find.byTooltip('Expandir alarma'));
      await tester.pumpAndSettle();
      final days = [
        for (final day in [
          'Lunes',
          'Martes',
          'Miércoles',
          'Jueves',
          'Viernes',
          'Sábado',
          'Domingo',
        ])
          find.byTooltip('$day: programado'),
      ];
      final centers = days.map(tester.getCenter).toList();
      expect(centers.map((center) => center.dy).toSet(), hasLength(1));
      expect(
        centers.map((center) => center.dx),
        orderedEquals([...centers.map((center) => center.dx)]..sort()),
      );
      expect(find.text('Activa hoy'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Eliminar alarma'));
      await tester.pumpAndSettle();
      expect(
        find.text('¿ESTÁ SEGURO DE QUE DESEA ELIMINAR «$name»?'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Estoy seguro'));
      await tester.pumpAndSettle();
      expect(find.text('Estoy seguro').hitTestable(), findsOneWidget);
      await tester.ensureVisible(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelar').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(confirmed, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
