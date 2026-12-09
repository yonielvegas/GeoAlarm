import 'dart:ui' show ImageFilter;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

abstract final class GlassTheme {
  static const midnight = Color(0xff061125);
  static const ambient = Color(0xff183965);
  static const elevated = Color(0xff41658c);
  static const action = Color(0xff93c5fd);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}

class GlassBackground extends StatelessWidget {
  const GlassBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = GlassTheme.isDark(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-.72, -.75),
          radius: 1.28,
          colors: dark
              ? const [
                  Color(0xff355c89),
                  GlassTheme.ambient,
                  GlassTheme.midnight,
                ]
              : const [Color(0xfff9fcff), Color(0xffccdef6), Color(0xff9bb9df)],
        ),
      ),
      child: SizedBox.expand(child: child),
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.elevated = false,
    this.blur = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool elevated;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final dark = GlassTheme.isDark(context);
    final radius = BorderRadius.circular(elevated ? 20 : 16);
    final colors = dark
        ? elevated
              ? const [Color(0xf5406289), Color(0xf51a3254)]
              : const [Color(0xa03a5e87), Color(0x99102542)]
        : elevated
        ? const [Color(0xfff2f8ff), Color(0xf5d8e8fb)]
        : const [Color(0xb8ffffff), Color(0x90dceaff)];
    final surface = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: dark
              ? Color(elevated ? 0x99b8dcff : 0x55b8dcff)
              : Color(elevated ? 0xe0ffffff : 0xbbffffff),
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(elevated ? 0x55030d1b : 0x18030d1b),
            blurRadius: elevated ? 22 : 8,
            offset: Offset(0, elevated ? 8 : 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: surface,
              )
            : surface,
      ),
    );
  }
}

Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierColor: const Color(0x99040a15),
  builder: (context) => BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
    child: Theme(
      data: Theme.of(context).copyWith(
        dialogTheme: DialogThemeData(
          backgroundColor: GlassTheme.isDark(context)
              ? GlassTheme.elevated
              : const Color(0xffedf5ff),
          surfaceTintColor: Colors.transparent,
          shadowColor: const Color(0xaa030d1b),
        ),
      ),
      child: builder(context),
    ),
  ),
);

class GlassNavigationBar extends StatelessWidget {
  const GlassNavigationBar({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: EdgeInsets.zero,
    elevated: true,
    child: NavigationBarTheme(
      data: NavigationBarTheme.of(context).copyWith(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      child: child,
    ),
  );
}
