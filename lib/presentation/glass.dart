import 'dart:ui' show ImageFilter;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

abstract final class GlassTheme {
  static ColorScheme scheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return ColorScheme.fromSeed(
      seedColor: const Color(0xff2563a6),
      brightness: brightness,
    ).copyWith(
      surface: dark ? const Color(0xff101820) : const Color(0xffeef2f7),
      surfaceContainerLow: dark
          ? const Color(0xff172431)
          : const Color(0xffdfe8f3),
      surfaceContainer: dark
          ? const Color(0xff243240)
          : const Color(0xfff8fafd),
      surfaceContainerHigh: dark ? const Color(0xff2d4052) : Colors.white,
      onSurface: dark ? const Color(0xfff0f4f8) : const Color(0xff172334),
      onSurfaceVariant: dark
          ? const Color(0xffb4c0cf)
          : const Color(0xff52647a),
      outline: dark ? const Color(0xff8394a8) : const Color(0xff718398),
      outlineVariant: dark ? const Color(0xff425469) : const Color(0xffcfd9e5),
      primary: dark ? const Color(0xff86b8ef) : const Color(0xff2563a6),
      onPrimary: dark ? const Color(0xff142739) : Colors.white,
      secondaryContainer: dark
          ? const Color(0xff254969)
          : const Color(0xffcbdff5),
      onSecondaryContainer: dark
          ? const Color(0xfff0f4f8)
          : const Color(0xff173657),
    );
  }

  static Color favorite(BuildContext context) =>
      isDark(context) ? const Color(0xffff385b) : const Color(0xffe11d48);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}

class GlassBackground extends StatelessWidget {
  const GlassBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.surfaceContainerLow, colors.surface],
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
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(elevated ? 20 : 16);
    final fill = elevated
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainer;
    final colors = [fill.withValues(alpha: .96), fill.withValues(alpha: .88)];
    final surface = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: scheme.outlineVariant),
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
            color: scheme.shadow.withValues(alpha: elevated ? .14 : .08),
            blurRadius: elevated ? 16 : 8,
            offset: Offset(0, elevated ? 8 : 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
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
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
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

class GlassSectionHeading extends StatelessWidget {
  const GlassSectionHeading({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(2),
        ),
        child: const SizedBox(width: 3, height: 16),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
    ],
  );
}
