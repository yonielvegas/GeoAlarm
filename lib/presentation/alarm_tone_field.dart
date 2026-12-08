import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'native.dart';

class AlarmToneField extends StatefulWidget {
  const AlarmToneField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final Fields value;
  final ValueChanged<Fields> onChanged;

  @override
  State<AlarmToneField> createState() => _AlarmToneFieldState();
}

class _AlarmToneFieldState extends State<AlarmToneField> {
  bool _busy = false;
  bool _playing = false;
  bool _previewRequested = false;

  Future<void> _stop() async {
    if (!_previewRequested) return;
    await Native.send('stopTonePreview');
    _previewRequested = false;
    _playing = false;
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) _message('No se pudo acceder al audio.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _select(String source) => _run(() async {
    await _stop();
    if (!mounted) return;
    if (source == 'default') {
      widget.onChanged({'toneUri': null, 'toneTitle': null});
      return;
    }
    final selected = await Native.send(source, {
      'toneUri': widget.value['toneUri'],
    });
    if (mounted && selected is Map) {
      widget.onChanged(Map<String, Object?>.from(selected));
    }
  });

  Future<void> _togglePreview() => _run(() async {
    if (_playing) {
      await _stop();
      return;
    }
    _previewRequested = true;
    final status = await Native.send('startTonePreview', {
      'toneUri': widget.value['toneUri'],
    });
    if (!mounted) return;
    _playing = status is Map && status['playing'] == true;
    if (!_playing) {
      _message('No se pudo reproducir el tono.');
    } else if (status is Map && status['fallback'] == true) {
      _message('Audio inaccesible. Se está reproduciendo el tono de GeoAlarm.');
    }
  });

  @override
  void dispose() {
    if (_previewRequested) unawaited(_stop().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Tono de alarma'),
    subtitle: Text(widget.value['toneTitle'] as String? ?? 'Tono de GeoAlarm'),
    trailing: Wrap(
      children: [
        IconButton(
          tooltip: _playing ? 'Detener previsualización' : 'Previsualizar tono',
          icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
          onPressed: _busy ? null : _togglePreview,
        ),
        PopupMenuButton<String>(
          tooltip: 'Elegir tono',
          enabled: !_busy,
          onSelected: _select,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'default', child: Text('Tono de GeoAlarm')),
            PopupMenuItem(
              value: 'pickAndroidTone',
              child: Text('Tonos de Android'),
            ),
            PopupMenuItem(
              value: 'pickAudioDocument',
              child: Text('Archivo de audio'),
            ),
          ],
        ),
      ],
    ),
  );
}
