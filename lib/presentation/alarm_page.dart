import 'dart:async';

// Flutter conserva esta biblioteca para Material 3 en la versión fijada.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/geofence.dart';
import 'native.dart';

class AlarmPage extends ConsumerStatefulWidget {
  const AlarmPage({super.key});

  @override
  ConsumerState<AlarmPage> createState() => _AlarmPageState();
}

class _AlarmPageState extends ConsumerState<AlarmPage>
    with WidgetsBindingObserver {
  final _map = MapController();
  final _scroll = ScrollController();
  final _query = TextEditingController();
  StreamSubscription<Fields>? _events;
  Fields? _trip;
  Fields? _draft;
  LatLng? _located;
  List<Fields>? _results;
  Timer? _timer;
  Timer? _locationExpiry;
  GeofenceMonitor? _simulation;
  bool _simulationFinished = false;
  bool _busy = false;
  bool _tileError = false;
  bool _mapReady = false;
  String? _error;
  String? _syncError;
  int _tab = 0;
  int _revision = 0;

  String? get _phase => _trip?['phase'] as String?;
  bool get _inTrip => _phase == 'active' || _phase == 'triggered';
  bool get _simulating => !_simulationFinished && _simulation != null;
  bool get _showTrip => _inTrip || _simulating;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events = Native.trips.listen(
      _receive,
      onError: (Object error) {
        if (mounted) setState(() => _syncError = _message(error));
      },
    );
    unawaited(_refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  void _receive(Fields snapshot) {
    if (!mounted) return;
    _revision++;
    final phaseChanged = snapshot['phase'] != _phase;
    if (snapshot['phase'] == 'active' || snapshot['phase'] == 'triggered') {
      _timer?.cancel();
      _simulationFinished = true;
    }
    setState(() {
      _trip = snapshot;
      if (_inTrip) _located = null;
      _syncError = null;
    });
    if (_inTrip && phaseChanged) _revealTrip();
    ref.invalidate(libraryProvider('history'));
  }

  void _revealTrip() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _refresh() async {
    final revision = _revision;
    try {
      final snapshot = await Native.read('snapshot');
      if (mounted && revision == _revision) _receive(snapshot);
    } catch (error) {
      if (mounted && revision == _revision) {
        setState(() => _syncError = _message(error));
      }
    }
  }

  String _message(Object error) {
    if (error is MissingPluginException) {
      return 'Servicio Android no disponible.';
    }
    if (error is PlatformException) {
      return error.message ?? 'Android no pudo realizar la operación.';
    }
    return 'No se pudo realizar la operación. Inténtalo de nuevo.';
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  LatLng? _point(Fields? data) {
    final lat = data?['latitude'];
    final lon = data?['longitude'];
    if (lat is! num ||
        lon is! num ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      return null;
    }
    return LatLng(lat.toDouble(), lon.toDouble());
  }

  Fields _destination(LatLng point, String name) => {
    'name': name,
    'latitude': point.latitude,
    'longitude': point.longitude,
    'radius': 500.0,
  };

  void _select(Fields item, {bool center = true}) {
    final point = _point(item);
    if (point == null) return;
    setState(() {
      _draft = item;
      _tab = 0;
      _results = null;
    });
    if (center && _mapReady) _map.move(point, 15);
  }

  Future<void> _locate() => _run(() async {
    final location = await Native.read('locate');
    final point = _point(location);
    if (point == null) {
      throw PlatformException(
        code: 'NO_LOCATION',
        message:
            'No hay ubicación reciente. Revisa el GPS y el permiso de ubicación.',
      );
    }
    if (!mounted) return;
    _locationExpiry?.cancel();
    setState(() => _located = point);
    _locationExpiry = Timer(
      Duration(milliseconds: (location['validForMs'] as int?) ?? 20000),
      () {
        if (mounted) setState(() => _located = null);
      },
    );
    if (_mapReady) _map.move(point, 15);
  });

  Future<void> _search() => _run(() async {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _results = null);
    final results = await Native.rows('search', {'query': query});
    if (mounted) setState(() => _results = results);
  });

  Future<void> _edit([Fields? item]) async {
    final fields = await showModalBottomSheet<Fields>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _DestinationForm(initial: item),
    );
    if (mounted && fields != null) _select(fields);
  }

  Future<void> _store(String kind) => _run(() async {
    final draft = _draft;
    if (draft == null) return;
    final fields = {...draft, 'kind': kind};
    if (kind == 'favorites') fields.remove('id');
    final id = await Native.send('save', fields);
    if (mounted && kind == 'alarms' && id is int && identical(_draft, draft)) {
      setState(() => _draft = {...draft, 'id': id});
    }
    if (!mounted) return;
    ref.invalidate(libraryProvider(kind));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Guardado')));
  });

  Future<bool> _confirm(String title, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  void _simulate() {
    final draft = _draft;
    final point = _point(draft);
    if (point == null || _inTrip) return;
    final destination = GeoPoint(point.latitude, point.longitude);
    final monitor = GeofenceMonitor(
      GeoAlarm(
        name: draft!['name'] as String,
        destination: destination,
        radiusMeters: (draft['radius'] as num?)?.toDouble() ?? 500,
      ),
    )..start();
    _timer?.cancel();
    var step = 0;
    void tick() {
      final offset = 0.07 * (1 - step / 30);
      final direction = destination.latitude > 0 ? -1 : 1;
      final triggered = monitor.update(
        GeoPoint(
          destination.latitude + direction * offset,
          destination.longitude,
        ),
      );
      step++;
      setState(() {});
      if (triggered) {
        _timer?.cancel();
        unawaited(SystemSound.play(SystemSoundType.alert));
        unawaited(HapticFeedback.heavyImpact());
      }
    }

    _simulation = monitor;
    _simulationFinished = false;
    _tab = 0;
    tick();
    _revealTrip();
    _timer = Timer.periodic(const Duration(milliseconds: 650), (_) => tick());
  }

  Future<void> _finishSimulation() async {
    final simulation = _simulation;
    if (simulation == null || _simulationFinished) return;
    _timer?.cancel();
    final arrived = simulation.state == AlarmState.triggered;
    setState(() {
      if (arrived) {
        simulation.acknowledge();
      } else {
        simulation.cancel();
      }
      _simulationFinished = true;
    });
    final alarm = simulation.alarm;
    await _run(() async {
      await Native.send('save', {
        'kind': 'history',
        'phase': arrived ? 'completed' : 'cancelled',
        'name': alarm.name,
        'latitude': alarm.destination.latitude,
        'longitude': alarm.destination.longitude,
        'radius': alarm.radiusMeters,
      });
      if (mounted) ref.invalidate(libraryProvider('history'));
    });
  }

  Future<void> _cancel() async {
    if (!await _confirm('¿Cancelar el viaje?', 'Cancelar viaje') || !mounted) {
      return;
    }
    if (_simulating) {
      await _finishSimulation();
    } else if (_phase == 'active') {
      await _command('cancel', {'id': _trip?['id']});
    }
  }

  Future<void> _command(String method, [Fields? args]) => _run(() async {
    await Native.send(method, args);
    await _refresh();
  });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    _timer?.cancel();
    _locationExpiry?.cancel();
    _query.dispose();
    _map.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Widget _tripPanel() {
    final simulation = _simulating ? _simulation : null;
    final arrived = simulation == null
        ? _phase == 'triggered'
        : simulation.state == AlarmState.triggered;
    final gps = _syncError == null ? (_trip?['gps']) : 'stale';
    final distance = simulation != null
        ? simulation.lastDistance
        : gps == 'available'
        ? (_trip?['distance'] as num?)
        : null;
    final status = switch (gps) {
      'available' => 'GPS disponible',
      'stale' => 'Se perdió la señal GPS',
      'disabled' => 'Activa la ubicación del dispositivo',
      'permission' => 'Concede el permiso de ubicación en Ajustes',
      _ => 'Buscando señal GPS',
    };
    final name = simulation?.alarm.name ?? _trip?['name'] ?? 'Destino';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              arrived ? 'Estás cerca de $name' : 'Viaje a $name',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(simulation == null ? status : 'Modo de prueba · Sin GPS real'),
            if (!arrived && distance != null)
              Text(
                distance < 1000
                    ? '${distance.round()} m en línea recta'
                    : '${(distance / 1000).toStringAsFixed(2)} km en línea recta',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            const SizedBox(height: 8),
            if (arrived)
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : simulation != null
                    ? _finishSimulation
                    : () => _command('acknowledge', {'id': _trip?['id']}),
                icon: const Icon(Icons.notifications_off_outlined),
                label: const Text('Detener alarma'),
              )
            else
              OutlinedButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('Cancelar viaje'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _mapView() {
    final target = _inTrip && _trip?['destination'] is Map
        ? Map<String, Object?>.from(_trip!['destination'] as Map)
        : _draft;
    final destination = _point(target);
    final position = _inTrip
        ? (_syncError == null && _trip?['gps'] == 'available'
              ? _point(_trip)
              : null)
        : _located;
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 300,
        child: FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter:
                destination ?? position ?? const LatLng(8.98, -79.52),
            initialZoom: destination == null ? 12 : 15,
            onMapReady: () => _mapReady = true,
            onTap: (_, point) {
              if (!_showTrip && !_busy) {
                _select(
                  _destination(point, 'Destino seleccionado'),
                  center: false,
                );
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: const String.fromEnvironment(
                'GEOALARM_TILE_URL',
                defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              ),
              userAgentPackageName: 'com.geoalarm.geoalarm',
              maxNativeZoom: 19,
              errorTileCallback: (_, error, stackTrace) {
                if (_tileError) return;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_tileError) setState(() => _tileError = true);
                });
              },
            ),
            if (destination != null)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: destination,
                    radius: (target?['radius'] as num?)?.toDouble() ?? 500,
                    useRadiusInMeter: true,
                    color: scheme.primary.withAlpha(45),
                    borderColor: scheme.primary,
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (destination != null)
                  Marker(
                    point: destination,
                    width: 44,
                    height: 44,
                    child: Icon(
                      Icons.place,
                      color: scheme.primary,
                      size: 36,
                      semanticLabel: 'Destino',
                    ),
                  ),
                if (position != null)
                  Marker(
                    point: position,
                    child: const Icon(
                      Icons.my_location,
                      color: Colors.blue,
                      semanticLabel: 'Ubicación actual',
                    ),
                  ),
              ],
            ),
            Align(
              alignment: Alignment.bottomRight,
              child: Material(
                color: scheme.surface,
                child: TextButton(
                  onPressed: () async {
                    final opened = await launchUrl(
                      Uri.parse('https://www.openstreetmap.org/copyright'),
                      mode: LaunchMode.externalApplication,
                    );
                    if (!opened && mounted) {
                      setState(
                        () => _error = 'No se pudo abrir la atribución.',
                      );
                    }
                  },
                  child: const Text('© OpenStreetMap contributors'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _home() {
    final draft = _draft;
    return [
      if (_showTrip) _tripPanel(),
      if (!_showTrip) ...[
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _query,
                enabled: !_busy,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: const InputDecoration(labelText: 'Buscar destino'),
              ),
            ),
            IconButton(
              tooltip: 'Buscar destino',
              onPressed: _busy ? null : _search,
              icon: const Icon(Icons.search),
            ),
          ],
        ),
        if (_results case final results?)
          if (results.isEmpty)
            const ListTile(title: Text('Sin resultados'))
          else
            ...results.map(
              (result) => ListTile(
                title: Text(result['name']?.toString() ?? 'Destino'),
                onTap: _busy
                    ? null
                    : () {
                        final point = _point(result);
                        if (point != null) {
                          _select(
                            _destination(
                              point,
                              result['name']?.toString() ?? 'Destino',
                            ),
                          );
                        }
                      },
              ),
            ),
      ],
      const SizedBox(height: 12),
      _mapView(),
      if (_tileError)
        const Text('El mapa puede estar incompleto. Puedes usar coordenadas.'),
      if (!_showTrip) ...[
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _locate,
              icon: const Icon(Icons.my_location),
              label: const Text('Mi ubicación'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _edit(draft),
              child: Text(
                draft == null ? 'Ingresar coordenadas' : 'Editar destino',
              ),
            ),
          ],
        ),
        if (draft != null) ...[
          Text(
            draft['name'].toString(),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            'Radio de alerta: ${(draft['radius'] as num?)?.round() ?? 500} m',
          ),
          Slider(
            min: 100,
            max: 5000,
            divisions: 49,
            value: ((draft['radius'] as num?)?.toDouble() ?? 500)
                .clamp(100.0, 5000.0)
                .toDouble(),
            onChanged: _busy
                ? null
                : (radius) {
                    setState(() => _draft = {...draft, 'radius': radius});
                  },
          ),
          FilledButton.icon(
            onPressed: _busy || _syncError != null || _trip == null
                ? null
                : () => _command('start', draft),
            icon: const Icon(Icons.directions_bus_outlined),
            label: const Text('Iniciar viaje'),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: _busy ? null : () => _store('alarms'),
                child: const Text('Guardar alarma'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _store('favorites'),
                child: const Text('Guardar favorito'),
              ),
              TextButton(
                onPressed: _busy ? null : _simulate,
                child: const Text('Simular viaje'),
              ),
            ],
          ),
        ],
        const Divider(),
        Text(
          'Alarmas guardadas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        ..._library('alarms', 'Todavía no hay alarmas guardadas.'),
      ],
    ];
  }

  List<Widget> _library(String kind, String empty) => ref
      .watch(libraryProvider(kind))
      .when(
        loading: () => [const Center(child: CircularProgressIndicator())],
        error: (error, _) => [
          Text(_message(error)),
          TextButton(
            onPressed: () => ref.invalidate(libraryProvider(kind)),
            child: const Text('Reintentar'),
          ),
        ],
        data: (rows) => rows.isEmpty
            ? [Text(empty)]
            : [
                for (final row in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row['name']?.toString() ?? 'Destino'),
                    subtitle: kind == 'history'
                        ? Text(
                            [
                              switch (row['phase'] ?? row['state']) {
                                'completed' => 'Completado',
                                'cancelled' => 'Cancelado',
                                'triggered' => 'Llegada registrada',
                                'active' => 'Activo',
                                _ => 'Viaje registrado',
                              },
                              if (row['simulated'] == true ||
                                  row['simulated'] == 1)
                                'Simulación',
                            ].join(' · '),
                          )
                        : null,
                    onTap: _showTrip || _busy || kind == 'history'
                        ? null
                        : () => _select({
                            if (kind == 'alarms' && row['id'] != null)
                              'id': row['id'],
                            'name': row['name'],
                            'latitude': row['latitude'],
                            'longitude': row['longitude'],
                            'radius': row['radius'] ?? 500.0,
                          }),
                    trailing: kind == 'history' || row['id'] == null
                        ? null
                        : IconButton(
                            tooltip: 'Eliminar ${row['name']}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _busy
                                ? null
                                : () async {
                                    if (!await _confirm(
                                          '¿Eliminar este destino?',
                                          'Eliminar',
                                        ) ||
                                        !mounted) {
                                      return;
                                    }
                                    await _run(() async {
                                      await Native.send('delete', {
                                        'kind': kind,
                                        'id': row['id'],
                                      });
                                      if (!mounted) return;
                                      if (kind == 'alarms' &&
                                          _draft?['id'] == row['id']) {
                                        setState(() => _draft = null);
                                      }
                                      ref.invalidate(libraryProvider(kind));
                                    });
                                  },
                          ),
                  ),
              ],
      );

  List<Widget> _settings() => ref
      .watch(settingsProvider)
      .when(
        loading: () => [const Center(child: CircularProgressIndicator())],
        error: (error, _) => [
          Text(_message(error)),
          TextButton(
            onPressed: () => ref.invalidate(settingsProvider),
            child: const Text('Reintentar'),
          ),
        ],
        data: (settings) {
          final theme = switch (settings['theme']) {
            'light' => 'light',
            'dark' => 'dark',
            _ => 'system',
          };
          void update(Fields changes) {
            unawaited(
              _run(() async {
                await Native.send('saveSettings', {
                  'sound': settings['sound'] != false,
                  'vibration': settings['vibration'] != false,
                  'theme': theme,
                  ...changes,
                });
                if (mounted) ref.invalidate(settingsProvider);
              }),
            );
          }

          return [
            SwitchListTile(
              title: const Text('Sonido'),
              value: settings['sound'] != false,
              onChanged: _busy ? null : (value) => update({'sound': value}),
            ),
            SwitchListTile(
              title: const Text('Vibración'),
              value: settings['vibration'] != false,
              onChanged: _busy ? null : (value) => update({'vibration': value}),
            ),
            DropdownButton<String>(
              value: theme,
              isExpanded: true,
              items: const [
                DropdownMenuItem(
                  value: 'system',
                  child: Text('Tema del sistema'),
                ),
                DropdownMenuItem(value: 'light', child: Text('Tema claro')),
                DropdownMenuItem(value: 'dark', child: Text('Tema oscuro')),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) update({'theme': value});
                    },
            ),
          ];
        },
      );

  @override
  Widget build(BuildContext context) {
    final tab = _showTrip ? 0 : _tab;
    if (tab != 0) _mapReady = false;
    return Scaffold(
      appBar: AppBar(
        title: Text(['GeoAlarm', 'Favoritos', 'Historial', 'Ajustes'][tab]),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_trip?['gps'] == 'storage_error')
                const ListTile(
                  leading: Icon(Icons.storage_outlined),
                  title: Text('No se pudo guardar el estado del viaje.'),
                ),
              if (_error case final error?)
                ListTile(
                  title: Text(error),
                  leading: const Icon(Icons.error_outline),
                ),
              if (_syncError case final error?)
                ListTile(
                  title: Text(error),
                  trailing: TextButton(
                    onPressed: _busy ? null : _refresh,
                    child: const Text('Reintentar'),
                  ),
                ),
              ...switch (tab) {
                1 => _library(
                  'favorites',
                  'Todavía no hay destinos favoritos.',
                ),
                2 => _library('history', 'Todavía no hay viajes registrados.'),
                3 => _settings(),
                _ => _home(),
              },
            ],
          ),
        ),
      ),
      bottomNavigationBar: _showTrip
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: _busy
                  ? null
                  : (value) => setState(() => _tab = value),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.map_outlined),
                  label: 'Inicio',
                ),
                NavigationDestination(
                  icon: Icon(Icons.favorite_outline),
                  label: 'Favoritos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'Historial',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  label: 'Ajustes',
                ),
              ],
            ),
    );
  }
}

class _DestinationForm extends StatefulWidget {
  const _DestinationForm({this.initial});
  final Fields? initial;

  @override
  State<_DestinationForm> createState() => _DestinationFormState();
}

class _DestinationFormState extends State<_DestinationForm> {
  final _form = GlobalKey<FormState>();
  late final _name = _controller('name');
  late final _latitude = _controller('latitude');
  late final _longitude = _controller('longitude');

  TextEditingController _controller(String key) =>
      TextEditingController(text: widget.initial?[key]?.toString());

  double? _number(String? raw) =>
      double.tryParse(raw?.trim().replaceAll(',', '.') ?? '');

  Widget _coordinate(
    TextEditingController controller,
    String label,
    double limit,
  ) => TextFormField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(
      signed: true,
      decimal: true,
    ),
    decoration: InputDecoration(labelText: label),
    validator: (raw) {
      final value = _number(raw);
      return value == null || !value.isFinite || value.abs() > limit
          ? 'Ingresa un valor entre -${limit.round()} y ${limit.round()}'
          : null;
    },
  );

  @override
  void dispose() {
    _name.dispose();
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Configurar destino',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Ingresa el nombre del destino'
                  : null,
            ),
            const SizedBox(height: 12),
            _coordinate(_latitude, 'Latitud', 90),
            const SizedBox(height: 12),
            _coordinate(_longitude, 'Longitud', 180),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                Navigator.pop(context, <String, Object?>{
                  ...?widget.initial,
                  'name': _name.text.trim(),
                  'latitude': _number(_latitude.text)!,
                  'longitude': _number(_longitude.text)!,
                  'radius': widget.initial?['radius'] ?? 500.0,
                });
              },
              child: const Text('Aplicar destino'),
            ),
          ],
        ),
      ),
    ),
  );
}
