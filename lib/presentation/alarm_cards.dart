// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'glass.dart';

class AlarmCard extends StatefulWidget {
  const AlarmCard({
    required this.name,
    required this.destination,
    required this.radius,
    required this.days,
    required this.today,
    required this.activeToday,
    required this.enabled,
    required this.favorite,
    required this.onFavorite,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
    required this.onMap,
    this.highlighted = false,
    super.key,
  });

  final String name;
  final String destination;
  final int radius;
  final int days;
  final int today;
  final bool activeToday;
  final bool enabled;
  final bool favorite;
  final bool highlighted;
  final VoidCallback? onFavorite;
  final VoidCallback? onToggle;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;
  final VoidCallback? onMap;

  @override
  State<AlarmCard> createState() => _AlarmCardState();
}

class _AlarmCardState extends State<AlarmCard> {
  static const motion = Duration(milliseconds: 200);
  static const letters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  static const names = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  bool expanded = false;

  Widget days({required bool compact}) {
    final scheme = Theme.of(context).colorScheme;
    final active = alarmStateColor(context, true);
    return Row(
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var index = 0; index < 7; index++)
          Tooltip(
            message:
                '${names[index]}: ${scheduled(index) ? 'programado' : 'sin programar'}',
            child: Padding(
              padding: compact
                  ? EdgeInsets.only(right: index == 6 ? 0 : 3)
                  : EdgeInsets.zero,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.today == index && widget.activeToday
                      ? active.withValues(alpha: .14)
                      : scheduled(index)
                      ? scheme.surfaceContainerHigh
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? (index == 0 ? 0 : 2) : 4,
                    2,
                    compact ? 2 : 4,
                    2,
                  ),
                  child: Text(
                    letters[index],
                    style: TextStyle(
                      fontSize: compact ? 11 : 15,
                      color: widget.today == index && widget.activeToday
                          ? active
                          : scheduled(index)
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                      fontWeight: scheduled(index)
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  bool scheduled(int index) => (widget.days & (1 << index)) != 0;

  Widget get favorite => IconButton(
    tooltip: widget.favorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
    onPressed: widget.onFavorite,
    icon: Icon(
      widget.favorite ? Icons.favorite : Icons.favorite_border,
      color: widget.favorite
          ? GlassTheme.favorite(context)
          : Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  Widget action(
    String label,
    String tooltip,
    IconData icon,
    VoidCallback? onPressed,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: tooltip,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        onPressed: onPressed,
        icon: Icon(icon),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, style: Theme.of(context).textTheme.labelSmall),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = alarmStateColor(context, true);
    final inactive = alarmStateColor(context, false);
    final name = Text(
      widget.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: GlassCard(
        elevated: widget.highlighted,
        padding: const EdgeInsets.only(left: 10, top: 4, bottom: 4),
        child: AnimatedSize(
          alignment: Alignment.topCenter,
          duration: motion,
          curve: Curves.easeInOut,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final radius = Text(
                          '${widget.radius} m',
                          style: theme.textTheme.bodySmall,
                        );
                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  name,
                                  Text(
                                    widget.destination,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (expanded)
                              radius
                            else
                              SizedBox(
                                width: MediaQuery.textScalerOf(context)
                                    .scale(108)
                                    .clamp(0.0, constraints.maxWidth * .60)
                                    .toDouble(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: days(compact: true),
                                    ),
                                    radius,
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (!expanded) favorite,
                  IconButton(
                    tooltip: expanded ? 'Contraer alarma' : 'Expandir alarma',
                    onPressed: () => setState(() => expanded = !expanded),
                    icon: AnimatedRotation(
                      turns: expanded ? .5 : 0,
                      duration: motion,
                      child: const Icon(Icons.expand_more),
                    ),
                  ),
                ],
              ),
              if (expanded) ...[
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Días'),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: widget.activeToday ? active : inactive,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                widget.activeToday
                                    ? 'Activa hoy'
                                    : 'Desactiva hoy',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: widget.activeToday ? active : inactive,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    favorite,
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: days(compact: false),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 80,
                      child: Column(
                        children: [
                          Semantics(
                            label: 'Estado global de la alarma',
                            child: Switch(
                              value: widget.enabled,
                              onChanged: widget.onToggle == null
                                  ? null
                                  : (_) => widget.onToggle!(),
                              activeTrackColor: active,
                              inactiveTrackColor: inactive,
                              thumbColor: const WidgetStatePropertyAll(
                                Colors.white,
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.enabled ? 'Activa' : 'Inactiva',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 152),
                        child: Row(
                          children: [
                            Expanded(
                              child: action(
                                'Editar',
                                'Editar alarma',
                                Icons.edit_outlined,
                                widget.onEdit,
                              ),
                            ),
                            Expanded(
                              child: action(
                                'Ver',
                                'Ver en el mapa',
                                Icons.map_outlined,
                                widget.onMap,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Eliminar alarma',
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      onPressed: widget.onDelete,
                      icon: Icon(Icons.delete_outline, color: inactive),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Color alarmStateColor(BuildContext context, bool active) {
  if (GlassTheme.isDark(context)) {
    return active ? const Color(0xff86efac) : const Color(0xffff9b9b);
  }
  return active ? const Color(0xff11643a) : const Color(0xffa12738);
}

Future<bool?> confirmAlarmDeletion(BuildContext context, String name) =>
    showGlassDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        child: GlassCard(
          elevated: true,
          blur: true,
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '¿ESTÁ SEGURO DE QUE DESEA ELIMINAR «$name»?',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: alarmStateColor(context, false),
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancelar'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: alarmStateColor(context, true),
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Estoy seguro'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
