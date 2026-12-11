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
import 'alarm_tone_field.dart';
import 'alarm_cards.dart';
import 'glass.dart';
import 'history.dart';
import 'native.dart';

class AlarmPage extends ConsumerStatefulWidget {
  const AlarmPage({super.key});

  @override
  ConsumerState<AlarmPage> createState() => _AlarmPageState();
}

class _AlarmPageState extends ConsumerState<AlarmPage>
    with WidgetsBindingObserver {
  final _map = MapController();
  final _mapKey = GlobalKey();
  StreamSubscription<Fields>? _mapLocations;
  Timer? _locateTimeout;
  double? _accuracy;
  Duration? _fixLifetime;
  final _fixAge = Stopwatch();
  String? _locationStatus;
  bool _foreground = true;
  bool _following = false;
  bool _locationRequested = false;
  bool _centerAtLocationZoom = false;
  bool _locating = false;
  String? _previewStatus;
  StreamSubscription<Fields>? _simulationAudio;
  int? _simulationArrivalId;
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
  bool _attached = true;
  bool _simulationFinished = false;
  bool _busy = false;
  bool _tileError = false;
  bool _mapReady = false;
  bool _searchOpen = false;
  final _saveHelp = OverlayPortalController();
  final _saveAnchor = LayerLink();
  Timer? _saveHelpTimer;

  void _hideSaveHelp() {
    _saveHelpTimer?.cancel();
    if (_saveHelp.isShowing) _saveHelp.hide();
  }

  String? _error;
  String? _syncError;
  int _tab = 0;
  Object? _highlightedAlarm;
  Timer? _calendarRefresh;

  void _refreshSchedule() {
    ref.invalidate(libraryProvider('alarms'));
    ref.invalidate(monitoringProvider);
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _calendarRefresh?.cancel();
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    _calendarRefresh = Timer(midnight.difference(now), _refreshSchedule);
  }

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
        if (mounted && _attached) {
          setState(() => _syncError = _message(error));
        }
      },
    );
    unawaited(_refresh());
    _scheduleMidnight();
  }

  @override
  void deactivate() {
    _attached = false;
    _stopMapLocations();
    _revision++;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _attached = true;
    unawaited(_refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_foreground != foreground) {
      setState(() => _foreground = foreground);
      if (!foreground) _stopMapLocations();
    }
    if (mounted && _attached && state == AppLifecycleState.resumed) {
      unawaited(_refresh());
      _refreshSchedule();
      ref.invalidate(settingsProvider);
    }
  }

  void _receive(Fields snapshot) {
    if (!mounted || !_attached) return;
    _revision++;
    final phaseChanged = snapshot['phase'] != _phase;
    if (snapshot['phase'] == 'active' || snapshot['phase'] == 'triggered') {
      _timer?.cancel();
      _simulationFinished = true;
      _simulationArrivalId = null;
      unawaited(_simulationAudio?.cancel());
    }
    setState(() {
      _trip = snapshot;
      _syncError = null;
    });
    if (phaseChanged) {
      if (_inTrip) _revealTrip();
      ref.invalidate(libraryProvider('history'));
    }
  }

  void _revealTrip() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _attached && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _refresh() async {
    final revision = _revision;
    try {
      final snapshot = await Native.read('snapshot');
      if (mounted && _attached && revision == _revision) _receive(snapshot);
    } catch (error) {
      if (mounted && _attached && revision == _revision) {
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
    'destinationLabel': name,
    'enabled': true,
    'days': 127,
    'latitude': point.latitude,
    'longitude': point.longitude,
    'radius': 500.0,
  };

  Future<Fields?> _savedAt(LatLng point) async {
    try {
      final rows = await Native.send('list', {'kind': 'alarms'});
      if (rows is! List) throw const FormatException();
      Fields? match;
      for (final row in rows) {
        final alarm = Map<String, Object?>.from(row as Map);
        final coordinate = _point(alarm);
        if (coordinate == null || alarm['id'] is! int) {
          throw const FormatException();
        }
        if (coordinate == point) match ??= alarm;
      }
      return match;
    } catch (_) {
      throw PlatformException(
        code: 'alarm_list_unverified',
        message:
            'No se pudieron verificar las alarmas guardadas. Inténtalo de nuevo.',
      );
    }
  }

  Future<void> _selectPoint(Fields draft, {bool center = true}) =>
      _run(() async {
        final saved = await _savedAt(_point(draft)!);
        if (mounted && _tab == 0 && !_showTrip) {
          _select(saved ?? draft, center: center);
        }
      });

  Future<void> _createAt(Fields draft) async {
    _hideSaveHelp();
    var canCreate = false;
    await _run(() async {
      final saved = await _savedAt(_point(draft)!);
      if (!mounted || _tab != 0 || _showTrip) return;
      if (saved == null) {
        canCreate = true;
      } else {
        _select(saved);
      }
    });
    if (mounted && canCreate) await _edit(draft);
  }

  void _select(Fields item, {bool center = true}) {
    final point = _point(item);
    if (point == null) return;
    _hideSaveHelp();
    if (item['id'] == null) {
      _saveHelp.show();
      _saveHelpTimer = Timer(const Duration(seconds: 3), _hideSaveHelp);
    }
    setState(() {
      _stopFollowing();
      _draft = item;
      _searchOpen = false;
      _tab = 0;
      _results = null;
    });
    if (center && _mapReady) _map.move(point, 15);
  }

  void _syncMapLocations(bool visible) {
    if (!visible) {
      _stopMapLocations();
      return;
    }
    _mapLocations ??= Native.mapLocations.listen(
      _receiveMapLocation,
      onError: (Object _) => _receiveMapLocation({'status': 'gps_unavailable'}),
    );
  }

  void _stopMapLocations() {
    _mapLocations?.cancel();
    _mapLocations = null;
    _locationExpiry?.cancel();
    _stopFollowing();
    _located = null;
    _locationStatus = null;
  }

  void _stopFollowing() {
    _following = false;
    _locationRequested = false;
    _locating = false;
    _locateTimeout?.cancel();
  }

  bool get _hasRecentPosition =>
      _located != null && _fixAge.elapsed < _fixLifetime!;

  void _receiveMapLocation(Fields update) {
    if (!mounted || !_attached || _mapLocations == null) return;
    final status = update['status'];
    if (status is String) {
      if (status == 'waiting') {
        if (_locationStatus != null) setState(() => _locationStatus = null);
        return;
      }
      _locationExpiry?.cancel();
      setState(() {
        _located = null;
        _locationStatus = status;
        if (_locationRequested && status != 'location_permission') {
          _stopFollowing();
        }
      });
      return;
    }
    final point = _point(update);
    final accuracy = update['accuracy'];
    final validForMs = update['validForMs'];
    if (point == null ||
        accuracy is! num ||
        !accuracy.isFinite ||
        accuracy < 0 ||
        validForMs is! int ||
        validForMs <= 0 ||
        validForMs > 15000) {
      return;
    }

    final lifetime = Duration(milliseconds: validForMs);
    _fixAge
      ..reset()
      ..start();
    _locationExpiry?.cancel();
    _locationExpiry = Timer(lifetime, () {
      if (!mounted) return;
      setState(() {
        _located = null;
        _locationStatus = 'gps_unavailable';
      });
    });
    setState(() {
      _located = point;
      _accuracy = accuracy.toDouble();
      _fixLifetime = lifetime;
      _locationStatus = null;
      if (_following) {
        _locating = false;
        _locateTimeout?.cancel();
      }
    });
    _centerOnLocation();
  }

  Future<void> _locate() async {
    setState(() {
      _following = true;
      _locationRequested = true;
      _centerAtLocationZoom = true;
      _locating = !_hasRecentPosition;
      _error = null;
    });
    if (!_hasRecentPosition) {
      // The native stream resumes acquiring fixes after permission is granted.
      try {
        await Native.send('requestMapLocationPermission');
      } catch (error) {
        if (mounted && _locationRequested) {
          setState(() {
            _stopFollowing();
            _error = _message(error);
          });
        }
        return;
      }
      if (!mounted || !_following || !_locationRequested) return;
      if (!_hasRecentPosition) {
        if (_locationStatus == 'gps_disabled') {
          setState(_stopFollowing);
          return;
        }
        _locateTimeout?.cancel();
        _locateTimeout = Timer(const Duration(seconds: 15), () {
          setState(() {
            _stopFollowing();
            _locationStatus = 'gps_unavailable';
          });
        });
      }
    }

    _centerOnLocation();
    _revealMap();
  }

  void _revealMap() {
    final context = _mapKey.currentContext;
    if (context != null && context.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 260),
          alignment: 0.15,
        ),
      );
    }
  }

  void _centerOnLocation() {
    if (!_following || !_mapReady || !_hasRecentPosition) return;
    _map.move(_located!, _centerAtLocationZoom ? 16 : _map.camera.zoom);
    _centerAtLocationZoom = false;
  }

  Future<void> _search() => _run(() async {
    final query = _query.text.trim();
    if (query.length < 2 || query.length > 200) {
      setState(
        () => _error = 'Escribe entre 2 y 200 caracteres o elige en el mapa.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _results = null);
    final point = _hasRecentPosition ? _located : null;
    final inPanama =
        point != null &&
        point.latitude >= 7 &&
        point.latitude <= 10 &&
        point.longitude >= -83.1 &&
        point.longitude <= -77;
    final results = await Native.rows('search', {
      'query': query,
      if (inPanama) 'latitude': point.latitude,
      if (inPanama) 'longitude': point.longitude,
    });
    if (mounted && _searchOpen && _query.text.trim() == query) {
      setState(
        () => _results = results.where((row) => _point(row) != null).toList(),
      );
    }
  });

  Future<void> _manual() async {
    _hideSaveHelp();
    final point = await showGlassDialog<LatLng>(
      context: context,
      builder: (_) => const _ManualCoordinatesDialog(),
    );
    if (!mounted || point == null) return;
    await _createAt(_destination(point, 'Destino seleccionado'));
  }

  Future<void> _edit(Fields item) async {
    final defaults = ref.read(settingsProvider).valueOrNull;
    final select = _tab == 0;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x99040a15),
      builder: (context) => GlassCard(
        padding: EdgeInsets.zero,
        elevated: true,
        blur: true,
        child: _DestinationForm(
          initial: item,
          defaults: defaults,
          onSave: (fields) => _saveAlarm(fields, select: select),
          errorMessage: _message,
        ),
      ),
    );
  }

  bool _flag(Fields row, String key) => row[key] == true || row[key] == 1;
  String _name(Fields row) => row['name']?.toString() ?? 'Destino';
  String _label(Fields row) =>
      row['destinationLabel']?.toString() ?? _name(row);

  Future<void> _saveAlarm(Fields alarm, {required bool select}) async {
    if (alarm['id'] == null) {
      final point = _point(alarm);
      if (point == null) throw const FormatException();
      final duplicate = await _savedAt(point);
      if (!mounted) return;
      if (duplicate != null) {
        throw PlatformException(
          code: 'alarm_already_saved',
          message: 'Ya existe una alarma en estas coordenadas.',
        );
      }
    }

    final payload = <String, Object?>{
      for (final key in const [
        'id',
        'name',
        'destinationLabel',
        'latitude',
        'longitude',
        'radius',
        'days',
        'favorite',
        'sound',
        'vibration',
        'toneUri',
        'toneTitle',
      ])
        if (alarm.containsKey(key)) key: alarm[key],
      'kind': 'alarms',
    };
    final result = await Native.send('save', payload);
    if (result is! Map ||
        result['id'] is! int ||
        (result['id'] as int) <= 0 ||
        (alarm['id'] != null && result['id'] != alarm['id']) ||
        result['name'] is! String ||
        result['radius'] is! num ||
        _point(Map<String, Object?>.from(result)) == null) {
      throw PlatformException(
        code: 'save_unconfirmed',
        message: 'Android no pudo confirmar el guardado.',
      );
    }
    final saved = Map<String, Object?>.from(result);
    final monitorSyncFailed = saved.remove('monitorSyncFailed') == true;
    if (!mounted) return;
    if (select && alarm.containsKey('name')) _select(saved, center: !_showTrip);
    setState(() {
      _error = null;
      if (_draft case final draft?
          when !alarm.containsKey('name') && draft['id'] == saved['id']) {
        _draft = {...draft, 'favorite': saved['favorite']};
      } else if (!select && _draft?['id'] == saved['id']) {
        _draft = saved;
      }
      if (!select) _highlightedAlarm = saved['id'];
    });
    _refreshSchedule();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          monitorSyncFailed
              ? 'Alarma guardada. No se pudo actualizar el monitoreo.'
              : _flag(saved, 'favorite')
              ? 'Alarma guardada en tus favoritos'
              : 'Alarma guardada',
        ),
      ),
    );
  }

  Future<void> _favorite(Fields row) {
    final favorite = !_flag(row, 'favorite');
    if (row['id'] == null) return _edit({...row, 'favorite': favorite});
    return _run(
      () => _saveAlarm({
        'id': row['id'],
        'favorite': favorite,
      }, select: identical(row, _draft)),
    );
  }

  void _openAlarm(Fields row) {
    _hideSaveHelp();
    setState(() {
      _tab = 1;
      _highlightedAlarm = row['id'];
    });
    _revealTrip();
  }

  Future<void> _changeState(Fields row) async {
    String? mode = 'enable';
    if (_flag(row, 'enabled') && row['pausedDate'] != _today()) {
      mode = await showGlassDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text('Desactivar ${_name(row)}'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'today'),
              child: const Text('Desactivar solo por hoy'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'always'),
              child: const Text('Desactivar siempre'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );
    } else if (_flag(row, 'enabled')) {
      mode = await showGlassDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(_name(row)),
          children: [
            for (final option in const {
              'enable': 'Reanudar hoy',
              'always': 'Desactivar siempre',
            }.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, option.key),
                child: Text(option.value),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );
    }
    if (!mounted || mode == null) return;
    try {
      await _run(() async {
        await Native.send('setAlarmState', {'id': row['id'], 'mode': mode});
      });
    } finally {
      if (mounted) _refreshSchedule();
    }
  }

  String _today() => DateTime.now().toIso8601String().split('T').first;

  Future<void> _deleteAlarm(Fields row) async {
    final confirmed = await confirmAlarmDeletion(context, _name(row));
    if (confirmed != true || !mounted) {
      return;
    }
    await _run(() async {
      await Native.send('delete', {'kind': 'alarms', 'id': row['id']});
      if (!mounted) return;
      setState(() {
        if (_draft?['id'] == row['id']) _draft = null;
        if (_highlightedAlarm == row['id']) _highlightedAlarm = null;
      });
      _refreshSchedule();
    });
  }

  void _simulate() {
    _hideSaveHelp();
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
        unawaited(_startSimulationArrival(draft));
      }
    }

    _previewStatus = null;
    _simulation = monitor;
    _simulationFinished = false;
    _tab = 0;
    tick();
    _revealTrip();
    _timer = Timer.periodic(const Duration(milliseconds: 650), (_) => tick());
  }

  String _alertStatus(Object? response) {
    final status = response is Map ? response : const {};
    final notes = <String>[
      if (status['soundEnabled'] == true && status['alarmVolume'] == 0)
        'El volumen de alarmas de Android está en cero.',
      ?alertAudioMessage(status),
      if (status['soundEnabled'] == true &&
          status['audioState'] == null &&
          status['playing'] != true)
        'Android no pudo iniciar el tono.',
      if (status['vibrationEnabled'] == true &&
          status['vibrationRequested'] != true)
        'Android no pudo iniciar la vibración.',
      if (status['soundEnabled'] == false &&
          status['vibrationEnabled'] == false)
        'El sonido y la vibración están desactivados.',
    ];
    return notes.join(' ');
  }

  Future<void> _startSimulationArrival(Fields draft) async {
    final simulation = _simulation;
    await _simulationAudio?.cancel();
    if (!mounted || !_simulating || !identical(_simulation, simulation)) return;
    try {
      final response = await Native.send('startSimulationArrival', {
        'name': draft['destinationLabel'] ?? draft['name'],
        'distance': simulation?.lastDistance,
        if (draft['sound'] is bool) 'sound': draft['sound'],
        if (draft['vibration'] is bool) 'vibration': draft['vibration'],
        'toneUri': draft['toneUri'],
      });
      if (response is! Map || response['id'] is! int) {
        throw StateError('Android no confirmó la alarma simulada.');
      }
      final id = response['id'] as int;
      if (!mounted) return;
      if (!_simulating || !identical(_simulation, simulation)) {
        await Native.send('stopSimulationArrival', {'id': id});
        return;
      }
      _simulationArrivalId = id;
      final status = Map<String, Object?>.from(response);
      setState(() => _previewStatus = _alertStatus(status));
      _simulationAudio = Native.simulationStates(id, status).listen(
        (update) {
          if (!mounted || !_simulating || !identical(_simulation, simulation)) {
            return;
          }
          if (update['stopped'] == true) {
            setState(() {
              simulation?.acknowledge();
              _simulationArrivalId = null;
              _simulationFinished = true;
            });
          } else {
            setState(() => _previewStatus = _alertStatus(update));
          }
        },
        onError: (Object error) {
          if (mounted && _simulating && identical(_simulation, simulation)) {
            setState(() => _previewStatus = _message(error));
          }
        },
      );
    } catch (error) {
      if (mounted && _simulating && identical(_simulation, simulation)) {
        setState(() => _previewStatus = _message(error));
      }
    }
  }

  Future<void> _testAlarm() async {
    Object? initial;
    var started = false;
    await _run(() async {
      initial = await Native.send('startAlertPreview');
      started = true;
    });
    if (!started) return;
    final updates = Native.alertStates('preview', initial);
    try {
      if (!mounted) return;
      await showGlassDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Prueba de alarma'),
          content: StreamBuilder<Fields>(
            stream: updates,
            builder: (context, snapshot) {
              final status = _alertStatus(snapshot.data ?? initial);
              return Text(
                snapshot.hasError
                    ? 'No se pudo consultar el estado del audio.'
                    : status.isEmpty
                    ? 'Comprueba el sonido y la vibración en este teléfono.'
                    : status,
              );
            },
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Detener alarma'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        await _run(() async {
          await Native.send('stopAlertPreview');
        });
      } else {
        await Native.send('stopAlertPreview');
      }
    }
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
    unawaited(_simulationAudio?.cancel());
    final id = _simulationArrivalId;
    _simulationArrivalId = null;
    if (id != null) {
      await _run(() async {
        await Native.send('stopSimulationArrival', {'id': id});
      });
    }
  }

  Future<void> _command(String method, [Fields? args]) => _run(() async {
    await Native.send(method, args);
    await _refresh();
  });

  @override
  void dispose() {
    _saveHelpTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    _stopMapLocations();
    unawaited(_simulationAudio?.cancel());
    _timer?.cancel();
    _locationExpiry?.cancel();
    _calendarRefresh?.cancel();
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
    final realAudio = _trip?['alertAudio'];
    final audioNote = simulation != null
        ? _previewStatus
        : arrived && realAudio is Map
        ? alertAudioMessage(realAudio)
        : null;
    return _glass(
      Column(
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
          else if (simulation != null)
            OutlinedButton(
              onPressed: _busy ? null : _finishSimulation,
              child: const Text('Detener simulación'),
            ),
          if (audioNote != null && audioNote.isNotEmpty) Text(audioNote),
        ],
      ),
    );
  }

  Widget _mapView(List<Fields> alarms) {
    final active = alarms
        .where((row) => _flag(row, 'activeToday') && _point(row) != null)
        .toList();
    final target = _inTrip && _trip?['destination'] is Map
        ? Map<String, Object?>.from(_trip!['destination'] as Map)
        : _draft;
    final destination = _point(target);
    final position = _located;
    final scheme = Theme.of(context).colorScheme;
    final viewport = MediaQuery.sizeOf(context);
    final mapHeight = (viewport.height * .54).clamp(220.0, 560.0).toDouble();
    return GlassCard(
      key: _mapKey,
      padding: EdgeInsets.zero,
      elevated: true,
      child: SizedBox(
        height: mapHeight,
        child: FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: destination ?? const LatLng(8.98, -79.52),
            initialZoom: destination == null ? 12 : 15,
            onMapReady: () {
              _mapReady = true;
              _centerOnLocation();
            },
            onPositionChanged: (_, hasGesture) {
              if (hasGesture && _following) setState(_stopFollowing);
            },
            onTap: (_, point) {
              if (!_showTrip && !_busy) {
                _selectPoint(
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
            CircleLayer(
              circles: [
                if (position != null)
                  CircleMarker(
                    point: position,
                    radius: _accuracy!,
                    useRadiusInMeter: true,
                    color: Colors.blue.withAlpha(42),
                    borderColor: Colors.blue,
                    borderStrokeWidth: 1.5,
                  ),
                for (final row in active)
                  CircleMarker(
                    point: _point(row)!,
                    radius: (row['radius'] as num).toDouble(),
                    useRadiusInMeter: true,
                    color: scheme.primary.withAlpha(30),
                    borderColor: scheme.primary,
                    borderStrokeWidth: 1.5,
                  ),
                if (destination != null)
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
                for (final row in active)
                  Marker(
                    point: _point(row)!,
                    width: 48,
                    height: 48,
                    child: IconButton.filled(
                      tooltip: 'Abrir ${_name(row)}',
                      onPressed: _showTrip || _busy
                          ? null
                          : () => _openAlarm(row),
                      icon: const Icon(Icons.alarm),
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
            if (!_showTrip && !_searchOpen)
              Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHigh,
                      foregroundColor: scheme.onSurface,
                      elevation: 3,
                      side: BorderSide(color: scheme.outlineVariant),
                    ),
                    tooltip: 'Abrir buscador',
                    onPressed: _busy
                        ? null
                        : () => setState(() => _searchOpen = true),
                    icon: const Icon(Icons.search),
                  ),
                ),
              ),
            if (active.isNotEmpty && !_showTrip && !_searchOpen)
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHigh,
                      foregroundColor: scheme.onSurface,
                      elevation: 3,
                      side: BorderSide(color: scheme.outlineVariant),
                    ),
                    tooltip: 'Centrar alarmas activas',
                    icon: const Icon(Icons.radar),
                    onPressed: () {
                      if (!_mapReady) return;
                      setState(_stopFollowing);
                      final points = active.map((row) => _point(row)!).toSet();
                      if (points.length == 1) {
                        _map.move(points.first, 14);
                      } else {
                        _map.fitCamera(
                          CameraFit.coordinates(
                            coordinates: points.toList(),
                            padding: const EdgeInsets.all(54),
                            maxZoom: 14,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomRight,
              child: Material(
                color: Colors.transparent,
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
                  child: const Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(
                      color: Color(0xffdedede),
                      fontWeight: FontWeight.w600,
                      shadows: [
                        Shadow(color: Colors.black, offset: Offset(-1, -1)),
                        Shadow(color: Colors.black, offset: Offset(1, -1)),
                        Shadow(color: Colors.black, offset: Offset(-1, 1)),
                        Shadow(color: Colors.black, offset: Offset(1, 1)),
                        Shadow(color: Colors.black, blurRadius: 3),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (!_showTrip && _searchOpen)
              Positioned(
                top: 4,
                left: 8,
                right: 8,
                bottom: 48,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _searchOverlay(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _glass(Widget child, {bool highlighted = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: GlassCard(elevated: highlighted, child: child),
  );

  Widget _section(String title) => GlassSectionHeading(title: title);

  Future<void> _confirmResult(Fields result) async {
    final point = _point(result);
    if (point == null) return;
    final name = _name(result);
    final address = result['address']?.toString();
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(name),
        content: address == null || address == name ? null : Text(address),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.place_outlined),
            label: const Text('Elegir destino'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _selectPoint({
      ..._destination(point, name),
      'destinationLabel': address ?? name,
    });
  }

  ButtonStyle _raisedControlStyle({bool emphasized = false}) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton.styleFrom(
      minimumSize: const Size.square(48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: emphasized
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHigh,
      disabledBackgroundColor: scheme.surfaceContainer,
      foregroundColor: emphasized
          ? scheme.onSecondaryContainer
          : scheme.onSurface,
      side: BorderSide(color: scheme.outlineVariant),
      elevation: 2,
      shadowColor: scheme.shadow.withValues(alpha: .30),
    );
  }

  Widget _locationButton() => OutlinedButton.icon(
    style: _raisedControlStyle(emphasized: true),
    onPressed: _busy || _locating ? null : _locate,
    icon: const Icon(Icons.my_location),
    label: Text(_locating ? 'Buscando ubicación…' : 'Mi ubicación'),
  );

  static const _homeActionStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size.square(48)),
  );

  Widget _searchOverlay() => GlassCard(
    elevated: true,
    blur: true,
    padding: const EdgeInsets.all(8),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _query,
                  enabled: !_busy,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) {
                    if (_results != null) setState(() => _results = null);
                  },
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    labelText: 'Buscar en Panamá',
                    suffixIcon: IconButton(
                      tooltip: 'Buscar destino',
                      onPressed: _busy ? null : _search,
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Cerrar buscador',
                icon: const Icon(Icons.close),
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  setState(() {
                    _searchOpen = false;
                    _results = null;
                  });
                },
              ),
            ],
          ),
          if (_results case final results?) ...[
            const SizedBox(height: 8),
            if (results.isEmpty)
              const Text('Sin resultados en Panamá. Toca el mapa para escoger.')
            else ...[
              const Text('Destinos sugeridos'),
              for (final result in results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.place_outlined),
                  title: Text(_name(result)),
                  subtitle: result['address']?.toString() == _name(result)
                      ? null
                      : Text(result['address']?.toString() ?? ''),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : () => _confirmResult(result),
                ),
            ],
          ],
        ],
      ),
    ),
  );

  List<Widget> _home(AsyncValue<List<Fields>> alarms) {
    final rows = alarms.valueOrNull ?? [];
    final draft = _draft;
    final favorites = rows.where((row) => _flag(row, 'favorite')).toList();
    return [
      if (_showTrip) _tripPanel(),
      _mapView(rows),
      const SizedBox(height: 12),
      if (_showTrip)
        Align(alignment: Alignment.centerLeft, child: _locationButton()),
      if (_locationStatus == 'gps_disabled')
        const Text('Activa el GPS para ver tu ubicación.'),
      if (_locationStatus == 'gps_unavailable')
        const Text('No hay una ubicación reciente. Intenta con mejor señal.'),
      if (_locationStatus == 'location_permission')
        const Text(
          'Concede el permiso de ubicación precisa para ver tu posición.',
        ),
      if (_tileError)
        const Text('El mapa puede estar incompleto. Puedes usar coordenadas.'),
      if (!_showTrip) ...[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _locationButton()),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: _raisedControlStyle(),
                  onPressed: _busy ? null : _manual,
                  icon: const Icon(Icons.pin_drop_outlined),
                  label: const Text('Manualmente'),
                ),
              ),
            ],
          ),
        ),
        if (draft != null)
          _glass(
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _name(draft),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${(draft['radius'] as num).round()} m',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                CompositedTransformTarget(
                  link: _saveAnchor,
                  child: OverlayPortal(
                    controller: _saveHelp,
                    overlayChildBuilder: (context) => Positioned(
                      width: 200,
                      child: CompositedTransformFollower(
                        link: _saveAnchor,
                        showWhenUnlinked: false,
                        targetAnchor: Alignment.topRight,
                        followerAnchor: Alignment.bottomRight,
                        offset: const Offset(0, -4),
                        child: const IgnorePointer(
                          child: GlassCard(
                            elevated: true,
                            padding: EdgeInsets.all(10),
                            child: Text('Guarda este punto como alarma'),
                          ),
                        ),
                      ),
                    ),
                    child: IconButton.filled(
                      tooltip: 'Guardar alarma',
                      style: _homeActionStyle,
                      onPressed: _busy || draft['id'] != null
                          ? null
                          : () => _createAt(draft),
                      icon: const Icon(Icons.save_outlined),
                    ),
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Simular viaje',
                  style: _homeActionStyle,
                  onPressed: _busy ? null : _simulate,
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              ],
            ),
          ),
        if (favorites.isNotEmpty) ...[
          _section('Favoritas'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final row in favorites)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GlassCard(
                      padding: EdgeInsets.zero,
                      child: TextButton.icon(
                        style: _homeActionStyle,
                        onPressed: _busy
                            ? null
                            : () {
                                _select(row);
                                _revealMap();
                              },
                        icon: Icon(
                          Icons.favorite,
                          size: 18,
                          color: GlassTheme.favorite(context),
                        ),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            _name(row),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    ];
  }

  List<Widget> _alarms(AsyncValue<List<Fields>> alarms) => alarms.when(
    loading: () => [const Center(child: CircularProgressIndicator())],
    error: (error, _) => [
      Text(_message(error)),
      TextButton(onPressed: _refreshSchedule, child: const Text('Reintentar')),
    ],
    data: (rows) {
      if (rows.isEmpty) {
        return [
          _glass(const Text('Crea una alarma eligiendo un destino en Inicio.')),
        ];
      }
      final favorites = rows.where((row) => _flag(row, 'favorite')).toList();
      final others = rows.where((row) => !_flag(row, 'favorite')).toList();
      void prioritize(List<Fields> group) {
        final index = group.indexWhere((row) => row['id'] == _highlightedAlarm);
        if (index > 0) group.insert(0, group.removeAt(index));
      }

      prioritize(favorites);
      prioritize(others);
      return [
        if (favorites.isNotEmpty) ...[
          _section('Favoritas'),
          ...favorites.map(_alarmCard),
        ],
        if (others.isNotEmpty) ...[
          if (favorites.isNotEmpty) const Divider(),
          _section(favorites.isEmpty ? 'Tus geocercas' : 'Otras alarmas'),
          ...others.map(_alarmCard),
        ],
      ];
    },
  );

  Widget _alarmCard(Fields row) {
    final weekday = DateTime.now().weekday - 1;
    final enabled = _flag(row, 'enabled');
    final days = (row['days'] as int?) ?? 127;
    final activeToday =
        enabled &&
        (days & (1 << weekday)) != 0 &&
        row['pausedDate'] != _today();
    return AlarmCard(
      key: ValueKey(row['id'] as int),
      name: _name(row),
      destination: _label(row),
      radius: (row['radius'] as num).round(),
      days: days,
      today: weekday,
      activeToday: activeToday,
      enabled: enabled,
      favorite: _flag(row, 'favorite'),
      highlighted: _highlightedAlarm == row['id'],
      onFavorite: _busy ? null : () => _favorite(row),
      onToggle: _busy ? null : () => _changeState(row),
      onDelete: _busy ? null : () => _deleteAlarm(row),
      onEdit: _busy ? null : () => _edit(row),
      onMap: _busy ? null : () => _select(row),
    );
  }

  List<Widget> _history() {
    final history = ref.watch(libraryProvider('history'));
    return history.when(
      loading: () => [const Center(child: CircularProgressIndicator())],
      error: (error, _) => [
        Text(_message(error)),
        TextButton(
          onPressed: () => ref.invalidate(libraryProvider('history')),
          child: const Text('Reintentar'),
        ),
      ],
      data: (rows) => [ArrivalHistory(rows: rows)],
    );
  }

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
                  'arrivalNotification':
                      settings['arrivalNotification'] != false,
                  ...changes,
                });
                if (mounted) ref.invalidate(settingsProvider);
              }),
            );
          }

          return [
            _section('Alertas y apariencia'),
            OutlinedButton.icon(
              style: _raisedControlStyle(emphasized: true),
              onPressed: _busy ? null : _testAlarm,
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Probar alarma'),
            ),
            const Text(
              'Sonido y vibración se aplican a la prueba y sirven como valores iniciales al crear alarmas. Cada alarma programada conserva sus propios ajustes.',
            ),
            _glass(
              Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.volume_up_outlined),
                    title: const Text('Sonido'),
                    value: settings['sound'] != false,
                    onChanged: _busy
                        ? null
                        : (value) => update({'sound': value}),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.vibration),
                    title: const Text('Vibración'),
                    value: settings['vibration'] != false,
                    onChanged: _busy
                        ? null
                        : (value) => update({'vibration': value}),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.notifications_active_outlined),
                    title: const Text('Notificación de llegada'),
                    subtitle: const Text(
                      'Muestra una notificación cuando entras en la geocerca.',
                    ),
                    value: settings['arrivalNotification'] != false,
                    onChanged: _busy
                        ? null
                        : (value) => update({'arrivalNotification': value}),
                  ),
                  const Divider(height: 1),
                  DropdownButton<String>(
                    value: theme,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'system',
                        child: Text('Tema del sistema'),
                      ),
                      DropdownMenuItem(
                        value: 'light',
                        child: Text('Tema claro'),
                      ),
                      DropdownMenuItem(
                        value: 'dark',
                        child: Text('Tema oscuro'),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) update({'theme': value});
                          },
                  ),
                ],
              ),
            ),
            ..._monitoring(),
          ];
        },
      );

  List<Widget> _monitoring() => [
    const SizedBox(height: 12),
    _section('Permisos y monitoreo'),
    _glass(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ref
              .watch(monitoringProvider)
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton.icon(
                  onPressed: () => ref.invalidate(monitoringProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Consultar estado del servicio'),
                ),
                data: (status) {
                  final age = status['lastFixAgeMs'];
                  final accuracy = status['lastFixAccuracyM'];
                  final reading = age is int && accuracy is num
                      ? '${accuracy.toStringAsFixed(0)} m de precisión, hace '
                            '${age ~/ 1000} s'
                      : 'Aún no se recibió una posición válida';
                  final recovery = switch (status['recovery']) {
                    'gps_fix' => 'Primera posición válida recibida',
                    'gps_subscribed' => 'Suscripción GPS iniciada',
                    'gps_waiting_enabled' =>
                      'Servicio a la espera de que actives el GPS',
                    'arrival_restored' =>
                      'Llegada pendiente recuperada sin repetir la alerta',
                    'boot_received' ||
                    'start_requested' ||
                    'foreground_started' => 'Arranque pendiente de posición',
                    'no_schedules' => 'Sin alarmas habilitadas',
                    'precise_required' => 'Concede ubicación precisa',
                    'background_required' => 'Selecciona Permitir siempre',
                    'gps_disabled' => 'Activa el GPS y abre GeoAlarm',
                    'security_rejected' =>
                      'Android rechazó el acceso a ubicación',
                    'storage_error' => 'No se pudieron restaurar las alarmas',
                    'start_rejected' ||
                    'start_error' => 'Abre GeoAlarm para reintentar el inicio',
                    _ => 'Sin registro',
                  };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: status['serviceRunning'] == true
                              ? alarmStateColor(context, true)
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                        status['serviceRunning'] == true
                            ? 'Servicio en ejecución'
                            : 'Servicio detenido',
                      ),
                      Text(
                        status['gpsRecent'] == true
                            ? 'GPS con posición reciente'
                            : status['gpsSubscribed'] == true
                            ? 'GPS suscrito · Sin posición reciente'
                            : 'GPS sin suscripción',
                      ),
                      Text(reading),
                      Text(
                        'Alarmas elegibles hoy: ${status['eligibleAlarms'] ?? 'Sin datos'}',
                      ),
                      Text('Recuperación tras reinicio: $recovery'),
                      const SizedBox(height: 8),
                      for (final item in const {
                        'gps': 'GPS del dispositivo',
                        'location': 'Ubicación precisa',
                        'notifications': 'Notificaciones Android',
                        'background': 'Ubicación en segundo plano',
                        'batteryExempt': 'Exención de optimización de batería',
                        'batterySaver': 'Ahorro de batería del sistema',
                      }.entries)
                        Text(
                          '${item.value}: ${switch (status[item.key]) {
                            true => 'Sí',
                            false => 'No',
                            _ => 'Sin datos',
                          }}',
                        ),
                      if (status['notifications'] == false ||
                          status['arrivalChannelHigh'] == false)
                        const Text(
                          'Para mostrar la alarma sobre el bloqueo y detenerla '
                          'desde el aviso, habilita las notificaciones de '
                          'GeoAlarm y las alertas del canal Llegadas GeoAlarm.',
                        ),
                      if (status['fullScreenAllowed']
                          case final bool allowed) ...[
                        const SizedBox(height: 8),
                        Text(
                          allowed
                              ? 'Pantalla de alarma: permitida por Android'
                              : 'Pantalla de alarma: acceso no concedido',
                        ),
                        if (!allowed) ...[
                          const Text(
                            'Permite pantalla completa para mostrar la alarma '
                            'sobre el bloqueo. También se puede detener desde '
                            'la notificación de llegada.',
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _run(() async {
                                    await Native.send('openFullScreenSettings');
                                  }),
                            icon: const Icon(Icons.fullscreen),
                            label: const Text('Permitir pantalla de alarma'),
                          ),
                        ],
                      ],
                      if (status['honor'] == true) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'HONOR: en Ajustes > Batería > Inicio de aplicaciones, '
                          'selecciona gestión manual para GeoAlarm y habilita '
                          'inicio automático, inicio secundario y ejecución en '
                          'segundo plano. Confirma estos ajustes en MagicOS.',
                        ),
                      ],
                    ],
                  );
                },
              ),
          OutlinedButton.icon(
            onPressed: () => ref.invalidate(monitoringProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('Actualizar diagnóstico'),
          ),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    final log = await Native.send('exportMonitoringLog');
                    if (log is! String || log.isEmpty) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Aún no hay eventos')),
                        );
                      }
                      return;
                    }
                    await Clipboard.setData(ClipboardData(text: log));
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Registro copiado')),
                      );
                    }
                  }),
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copiar registro técnico'),
          ),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await Native.send('openNotificationSettings');
                    if (mounted) ref.invalidate(monitoringProvider);
                  }),
            icon: const Icon(Icons.notifications_outlined),
            label: const Text('Ajustes de notificaciones'),
          ),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await Native.send('openBackgroundSettings');
                    if (mounted) ref.invalidate(monitoringProvider);
                  }),
            icon: const Icon(Icons.location_on_outlined),
            label: const Text('Permisos de ubicación'),
          ),
          const Text(
            'Para recuperar la vigilancia tras reiniciar el teléfono, abre Permisos de ubicación y selecciona «Permitir siempre».',
          ),
          const SizedBox(height: 8),
          const Text(
            'Si fuerzas la detención desde Android, vuelve a abrir GeoAlarm para reactivar el monitoreo.',
          ),
        ],
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tab = _showTrip ? 0 : _tab;
    final alarms = ref.watch(libraryProvider('alarms'));
    if (tab != 0) _mapReady = false;
    final mapVisible = tab == 0 && (ModalRoute.isCurrentOf(context) ?? true);
    _syncMapLocations(mapVisible && _foreground && _attached);
    return Scaffold(
      appBar: AppBar(
        title: Text(['GeoAlarm', 'Alarmas', 'Historial', 'Ajustes'][tab]),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(10),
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
                  1 => _alarms(alarms),
                  2 => _history(),
                  3 => _settings(),
                  _ => _home(alarms),
                },
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _showTrip
          ? null
          : GlassNavigationBar(
              child: NavigationBar(
                selectedIndex: tab,
                height: MediaQuery.textScalerOf(context).scale(12) > 16
                    ? 76
                    : null,
                onDestinationSelected: _busy
                    ? null
                    : (value) {
                        if (value != 0) _hideSaveHelp();
                        setState(() => _tab = value);
                        if (value == 1) _refreshSchedule();
                        _revealTrip();
                      },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.map_outlined),
                    label: 'Inicio',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.alarm_outlined),
                    selectedIcon: Icon(Icons.alarm),
                    label: 'Alarmas',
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
            ),
    );
  }
}

const _week = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
const _weekNames = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

double? _parseCoordinate(String? raw) =>
    double.tryParse(raw?.trim().replaceAll(',', '.') ?? '');

String? _validateCoordinate(String? raw, double limit) {
  final value = _parseCoordinate(raw);
  return value == null || !value.isFinite || value.abs() > limit
      ? 'Ingresa un valor entre -${limit.round()} y ${limit.round()}'
      : null;
}

class _ManualCoordinatesDialog extends StatefulWidget {
  const _ManualCoordinatesDialog();

  @override
  State<_ManualCoordinatesDialog> createState() =>
      _ManualCoordinatesDialogState();
}

class _ManualCoordinatesDialogState extends State<_ManualCoordinatesDialog> {
  final _form = GlobalKey<FormState>();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController controller, String label, double limit) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        validator: (raw) => _validateCoordinate(raw, limit),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ingresar coordenadas'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _field(_latitude, 'Latitud', 90),
          const SizedBox(height: 12),
          _field(_longitude, 'Longitud', 180),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            LatLng(
              _parseCoordinate(_latitude.text)!,
              _parseCoordinate(_longitude.text)!,
            ),
          );
        },
        child: const Text('Usar coordenadas'),
      ),
    ],
  );
}

class _DestinationForm extends StatefulWidget {
  const _DestinationForm({
    this.initial,
    this.defaults,
    required this.onSave,
    required this.errorMessage,
  });
  final Fields? initial;
  final Fields? defaults;
  final Future<void> Function(Fields) onSave;
  final String Function(Object) errorMessage;

  @override
  State<_DestinationForm> createState() => _DestinationFormState();
}

class _DestinationFormState extends State<_DestinationForm> {
  final _form = GlobalKey<FormState>();
  late final _name = _identityController('name');
  late final _label = _identityController('destinationLabel');
  bool get _requiresLabel =>
      widget.initial?['id'] == null ||
      (widget.initial?['destinationLabel']?.toString().trim().isNotEmpty ??
          false);
  late final _latitude = _controller('latitude');
  late int _days = widget.initial?['days'] as int? ?? 127;
  late double _radius = (widget.initial?['radius'] as num?)?.toDouble() ?? 500;
  late bool _sound =
      (widget.initial?['sound'] ?? widget.defaults?['sound']) != false;
  late bool _vibration =
      (widget.initial?['vibration'] ?? widget.defaults?['vibration']) != false;
  late final _longitude = _controller('longitude');
  late Fields _tone = {
    'toneUri': widget.initial?['toneUri'],
    'toneTitle': widget.initial?['toneTitle'],
  };

  TextEditingController _identityController(String key) =>
      widget.initial?['id'] == null
      ? TextEditingController()
      : _controller(key);

  TextEditingController _controller(String key) =>
      TextEditingController(text: widget.initial?[key]?.toString());

  Widget _coordinate(
    TextEditingController controller,
    String label,
    double limit,
  ) => TextFormField(
    controller: controller,
    readOnly: true,
    decoration: InputDecoration(labelText: label),
    validator: (raw) => _validateCoordinate(raw, limit),
  );

  @override
  void dispose() {
    _name.dispose();
    _label.dispose();
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  bool _saving = false;
  String? _error;

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final name = _name.text.trim();
    final label = _label.text.trim();
    try {
      await widget.onSave({
        ...?widget.initial,
        'name': name,
        'latitude': _parseCoordinate(_latitude.text)!,
        'longitude': _parseCoordinate(_longitude.text)!,
        'radius': _radius,
        if (label.isNotEmpty) 'destinationLabel': label,
        'days': _days,
        'sound': _sound,
        'vibration': _vibration,
        ..._tone,
      });
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = widget.errorMessage(error);
        });
      }
    }
  }

  bool _confirmingDiscard = false;
  bool get _isNew => widget.initial?['id'] == null;

  Future<void> _cancel() async {
    if (_saving || _confirmingDiscard) return;
    if (!_isNew) {
      Navigator.pop(context);
      return;
    }

    _confirmingDiscard = true;
    final discard = await showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Descartar nueva alarma'),
        content: const Text('Se perderán los datos que introdujiste.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Continuar editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    _confirmingDiscard = false;
    if (mounted && discard == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving && !_isNew,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _isNew) _cancel();
    },
    child: AbsorbPointer(absorbing: _saving, child: _buildForm(context)),
  );

  Widget _buildForm(BuildContext context) => Padding(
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
              decoration: const InputDecoration(
                labelText: 'Nombre de la alarma',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Introduce el nombre de la alarma'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'Destino'),
              validator: (value) =>
                  _requiresLabel && (value == null || value.trim().isEmpty)
                  ? 'Introduce el destino'
                  : null,
            ),
            const SizedBox(height: 12),
            _coordinate(_latitude, 'Latitud', 90),
            const SizedBox(height: 12),
            _coordinate(_longitude, 'Longitud', 180),
            const SizedBox(height: 16),
            Text('Radio · ${_radius.round()} m'),
            Slider(
              value: _radius,
              min: 100,
              max: 5000,
              divisions: 49,
              onChanged: (value) => setState(() => _radius = value),
            ),
            Text(
              'Días activos',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 6,
              children: [
                for (var day = 0; day < _week.length; day++)
                  FilterChip(
                    label: Text(_week[day]),
                    tooltip: _weekNames[day],
                    selected: (_days & (1 << day)) != 0,
                    onSelected: (_) => setState(() => _days ^= 1 << day),
                  ),
              ],
            ),
            if (_days == 0) const Text('Selecciona al menos un día.'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sonido'),
              value: _sound,
              onChanged: (value) => setState(() => _sound = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Vibración'),
              value: _vibration,
              onChanged: (value) => setState(() => _vibration = value),
            ),
            AlarmToneField(
              value: _tone,
              onChanged: (value) => setState(() => _tone = value),
            ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton.icon(
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: _saving || _days == 0 ? null : _submit,
              label: Text(
                _saving
                    ? 'Guardando...'
                    : widget.initial?['id'] == null
                    ? 'Guardar alarma'
                    : 'Guardar cambios',
              ),
            ),
            TextButton(
              onPressed: _saving ? null : _cancel,
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    ),
  );
}
