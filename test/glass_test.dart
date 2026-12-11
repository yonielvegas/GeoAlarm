// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoalarm/presentation/glass.dart';

void main() {
  test('Los textos del sistema Glass cumplen AA en ambos temas', () {
    double contrast(Color first, Color second) {
      final a = first.computeLuminance();
      final b = second.computeLuminance();
      return a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
    }

    for (final brightness in Brightness.values) {
      final scheme = GlassTheme.scheme(brightness);
      final surfaces = [
        scheme.surface,
        scheme.surfaceContainerLow,
        Color.alphaBlend(
          scheme.surfaceContainer.withValues(alpha: .88),
          scheme.surfaceContainerLow,
        ),
        Color.alphaBlend(
          scheme.surfaceContainerHigh.withValues(alpha: .88),
          scheme.surface,
        ),
      ];
      for (final surface in surfaces) {
        expect(contrast(scheme.onSurface, surface), greaterThanOrEqualTo(4.5));
        expect(
          contrast(scheme.onSurfaceVariant, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(
        contrast(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('Glass elevado y modal caben con texto al 200%', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: GlassBackground(
            child: Center(
              child: GlassCard(
                elevated: true,
                blur: true,
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showGlassDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Confirmación'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Cancelar'),
                          ),
                        ],
                      ),
                    ),
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmación'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
