// Flutter conserva esta biblioteca para Material 3 en la versión fijada.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'glass.dart';
import 'native.dart';

class ArrivalHistory extends StatelessWidget {
  const ArrivalHistory({super.key, required this.rows});

  final List<Fields> rows;

  @override
  Widget build(BuildContext context) {
    final arrivals =
        rows
            .where(
              (row) =>
                  row['simulated'] == false &&
                  (row['phase'] == 'triggered' || row['phase'] == 'completed'),
            )
            .toList()
          ..sort(
            (a, b) => ((b['triggeredAt'] as int?) ?? -1).compareTo(
              (a['triggeredAt'] as int?) ?? -1,
            ),
          );

    if (arrivals.isEmpty) {
      return const Text('Todavía no hay llegadas registradas.');
    }

    final groups = <DateTime?, List<Fields>>{};
    for (final arrival in arrivals) {
      final activation = _activation(arrival);
      final date = activation == null ? null : DateUtils.dateOnly(activation);
      (groups[date] ??= []).add(arrival);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Semantics(
              header: true,
              child: GlassSectionHeading(title: _dateLabel(group.key)),
            ),
          ),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (index, row) in group.value.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 12, endIndent: 12),
                  _ArrivalRow(row: row),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

DateTime? _activation(Fields row) => switch (row['triggeredAt']) {
  final int milliseconds => DateTime.fromMillisecondsSinceEpoch(milliseconds),
  _ => null,
};

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

String _dateLabel(DateTime? date) => date == null
    ? 'Fecha de activación desconocida'
    : '${date.day} de ${_months[date.month - 1]} de ${date.year}';

String _localTimeLabel(DateTime activation) {
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  final hour = (activation.hour + 11) % 12 + 1;
  final period = activation.hour < 12 ? 'AM' : 'PM';
  return '${twoDigits(hour)}:${twoDigits(activation.minute)}:'
      '${twoDigits(activation.second)} $period';
}

class _ArrivalRow extends StatelessWidget {
  const _ArrivalRow({required this.row});

  final Fields row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = row['name'] as String;
    final activation = _activation(row);
    final time = activation == null
        ? 'Hora de activación desconocida'
        : _localTimeLabel(activation);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
      child: Row(
        children: [
          Icon(
            Icons.place_outlined,
            color: theme.colorScheme.primary,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.titleSmall),
                Text(
                  time,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Ver destino de $name en el mapa',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.map_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _ArrivalMap(
                  name: name,
                  destination: LatLng(
                    (row['latitude'] as num).toDouble(),
                    (row['longitude'] as num).toDouble(),
                  ),
                  radius: (row['radius'] as num).toDouble(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArrivalMap extends StatelessWidget {
  const _ArrivalMap({
    required this.name,
    required this.destination,
    required this.radius,
  });

  final String name;
  final LatLng destination;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Destino histórico')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: destination,
                  initialZoom: switch (radius) {
                    <= 500 => 14,
                    <= 2000 => 12,
                    _ => 11,
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: const String.fromEnvironment(
                      'GEOALARM_TILE_URL',
                      defaultValue:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    ),
                    userAgentPackageName: 'com.geoalarm.geoalarm',
                    maxNativeZoom: 19,
                  ),
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: destination,
                        radius: radius,
                        useRadiusInMeter: true,
                        color: scheme.primary.withAlpha(45),
                        borderColor: scheme.primary,
                        borderStrokeWidth: 2,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: destination,
                        child: Icon(
                          Icons.place,
                          color: scheme.primary,
                          semanticLabel: name,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () async {
                final opened = await launchUrl(
                  Uri.parse('https://www.openstreetmap.org/copyright'),
                  mode: LaunchMode.externalApplication,
                );
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('No se pudo abrir la atribución.'),
                    ),
                  );
                }
              },
              child: const Text('© OpenStreetMap contributors'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Text('Radio de $name · ${radius.round()} m'),
            ),
          ],
        ),
      ),
    );
  }
}
