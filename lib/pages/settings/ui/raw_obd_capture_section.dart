import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/resources/strings.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_cubit.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_state.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_cubit.dart';
import 'package:smart_car_old/services/obd_diagnostics.dart';
import 'package:smart_car_old/services/raw_obd_capture.dart';

/// Panel diagnostyczny: pozwala nagrać surową wymianę z ELM327 i ją udostępnić.
///
/// Nagrywanie odbywa się w [RawObdCapture] niezależnie od połączenia — hooki w
/// `bt_connection.dart` zapisują każdy tx/rx zanim trafi do logiki aplikacji.
class RawObdCaptureSection extends StatefulWidget {
  const RawObdCaptureSection({super.key});

  @override
  State<RawObdCaptureSection> createState() => _RawObdCaptureSectionState();
}

class _RawObdCaptureSectionState extends State<RawObdCaptureSection> {
  bool _capturing = RawObdCapture.instance.isCapturing;
  List<File> _sessions = <File>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    try {
      final List<File> sessions = await RawObdCapture.instance.listSessions();
      if (mounted) {
        setState(() => _sessions = sessions);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Nie udało się wczytać sesji: $e');
      }
    }
  }

  Future<void> _start() async {
    try {
      final String? vin = context.read<SettingsCubit>().state.settings.vin;
      await RawObdCapture.instance.startCapture(
        vin: (vin == null || vin.isEmpty) ? null : vin,
        note: 'Przechwycenie surowej komunikacji OBD-II',
      );
      if (mounted) {
        setState(() {
          _capturing = true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Nie udało się rozpocząć: $e');
      }
    }
  }

  Future<void> _stop() async {
    await RawObdCapture.instance.stopCapture();
    if (mounted) {
      setState(() => _capturing = false);
    }
    await _loadSessions();
  }

  Future<void> _share(File file, {required bool redacted}) async {
    try {
      await RawObdCapture.instance.shareSession(file, includeVin: !redacted);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Nie udało się udostępnić: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final File? last = _sessions.isEmpty ? null : _sessions.first;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ListTile(
            leading: Icon(
              _capturing ? Icons.radio_button_checked : Icons.radio_button_off,
              color: _capturing ? Colors.red : null,
            ),
            title: const Text('Surowa komunikacja OBD-II'),
            subtitle: ValueListenableBuilder<int>(
              valueListenable: RawObdCapture.instance.frameCountNotifier,
              builder: (context, frameCount, _) => Text(
                _capturing
                    ? 'Nagrywanie... ($frameCount ramek${RawObdCapture.instance.lastFrame != null ? ', ostatnia: ${RawObdCapture.instance.lastFrame}' : ''})'
                    : 'Zapisuje każdą ramkę TX/RX do pliku JSONL',
              ),
            ),
            trailing: _capturing
                ? TextButton(onPressed: _stop, child: const Text('Zakończ'))
                : TextButton(
                    onPressed: _start,
                    child: const Text('Rozpocznij'),
                  ),
          ),
          const Divider(height: 1),
          BlocBuilder<LiveDataCubit, LiveDataState>(
            bloc: GlobalBlocs.liveData,
            builder: (context, liveState) {
              final connected = liveState.isObdConnected;
              return ListTile(
                leading: Icon(
                  Icons.fact_check_outlined,
                  color: connected
                      ? null
                      : Theme.of(context).colorScheme.outline,
                ),
                title: const Text('Wyślij komendy diagnostyczne'),
                subtitle: Text(
                  connected
                      ? 'PID-y wspierane, VIN, DTC, dane silnika — odpowiedzi trafią do nagrania'
                      : Strings.diagnosticCommandsRequireConnection,
                ),
                onTap: connected
                    ? () async {
                        try {
                          await ObdDiagnostics.instance.runSweep();
                        } catch (e) {
                          if (mounted) {
                            setState(() => _error = 'Błąd diagnostyki: $e');
                          }
                        }
                      }
                    : null,
              );
            },
          ),
          if (last != null) ...<Widget>[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('Wyślij surową sesję'),
              subtitle: Text(last.path.split('/').last),
              onTap: () => _share(last, redacted: false),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Wyślij bez VIN (zacenzurowaną)'),
              subtitle: const Text('Zalecane przed wysłaniem do analizy'),
              onTap: () => _share(last, redacted: true),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
        ],
      ),
    );
  }
}
