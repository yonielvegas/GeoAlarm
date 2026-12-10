// Flutter conserva esta biblioteca para Material 3 en la versión fijada.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'presentation/alarm_page.dart';
import 'presentation/native.dart';

void main() => runApp(const GeoAlarmApp());

class GeoAlarmApp extends StatelessWidget {
  const GeoAlarmApp({super.key});

  @override
  Widget build(BuildContext context) => const ProviderScope(child: _App());
}

class _App extends ConsumerWidget {
  const _App();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    ThemeData theme(Brightness brightness) => ThemeData(
      colorSchemeSeed: const Color(0xFF1859CB),
      brightness: brightness,
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        toolbarHeight: 52,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(
          iconSize: WidgetStatePropertyAll(20),
          minimumSize: WidgetStatePropertyAll(Size.square(48)),
          padding: WidgetStatePropertyAll(EdgeInsets.all(8)),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 4,
        horizontalTitleGap: 10,
        contentPadding: EdgeInsets.symmetric(horizontal: 8),
      ),
      chipTheme: const ChipThemeData(
        padding: EdgeInsets.zero,
        labelPadding: EdgeInsets.symmetric(horizontal: 6),
      ),
      navigationBarTheme: const NavigationBarThemeData(height: 64),
      bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
    );

    return MaterialApp(
      title: 'GeoAlarm',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: switch (settings?['theme']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      home: const AlarmPage(),
    );
  }
}
