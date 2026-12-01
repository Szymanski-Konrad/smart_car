import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_bluetooth_classic_serial/flutter_bluetooth_classic.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/navigation/navigation.dart';
import 'package:smart_car_old/app/navigation/routes.dart';
import 'package:smart_car_old/app/resources/constants.dart';
import 'package:smart_car_old/app/resources/strings.dart';
import 'package:smart_car_old/models/settings.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_cubit.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_state.dart';
import 'package:smart_car_old/pages/live_data/ui/live_data_page.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_cubit.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_state.dart';
import 'package:smart_car_old/pages/settings/ui/raw_obd_capture_section.dart';
import 'package:smart_car_old/utils/obd_line_ending.dart';
import 'package:smart_car_old/utils/ui/bluetooth_log_view.dart';
import 'package:smart_car_old/utils/validators.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SettingsCubit, SettingsState>(
      listener: (context, state) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(Strings.settingsSaved)));
        context.read<SettingsCubit>().changeSaved(false);
      },

      listenWhen: (prev, current) => !prev.isSaved && current.isSaved,
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(title: const Text(Strings.settings)),
          body: _SettingsBody(state: state),
        );
      },
    );
  }
}

class _SettingsBody extends StatelessWidget {
  const _SettingsBody({required this.state});

  final SettingsState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SettingsCubit>();

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // ── Bluetooth / Device ───────────────────────────────────────────
        _SectionHeader(title: 'Urządzenie OBD II'),
        _SettingsCard(
          children: [_DeviceTile(state: state, cubit: cubit)],
        ),
        const SizedBox(height: 18),

        // ── Diagnostyka / surowe ramki ──────────────────────────────────
        const _SectionHeader(title: 'Diagnostyka'),
        _ObdLineEndingSection(state: state, cubit: cubit),
        const SizedBox(height: 10),
        const RawObdCaptureSection(),
        const SizedBox(height: 18),

        // ── Logi komunikacji Bluetooth ───────────────────────────────────
        _SectionHeader(title: 'Logi komunikacji Bluetooth'),
        _SettingsCard(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: BluetoothLogControls(),
            ),
            const SizedBox(height: 400, child: BluetoothLogView()),
            const SizedBox(height: 8),
          ],
        ),
        const SizedBox(height: 18),

        // ── Engine ───────────────────────────────────────────────────────
        _SectionHeader(title: 'Silnik'),
        _SettingsCard(
          children: [
            _TextFieldTile(
              icon: Icons.speed,
              label: Strings.engineCapacity,
              value: state.settings.engineCapacity.toString(),
              suffix: 'cm³',
              onEdit: cubit.updateEngineCapacity,
            ),
            const _Divider(),
            _TextFieldTile(
              icon: Icons.bolt,
              label: Strings.enginePower,
              value: state.settings.horsepower.toString(),
              suffix: 'KM',
              onEdit: cubit.updateHorsepower,
            ),
            const _Divider(),
            _FuelTypeTile(
              value: state.settings.fuelType,
              onChanged: cubit.updateFuelType,
            ),
          ],
        ),
        const SizedBox(height: 18),

        // ── Fuel ─────────────────────────────────────────────────────────
        _SectionHeader(title: 'Paliwo'),
        _SettingsCard(
          children: [
            _TextFieldTile(
              icon: Icons.payments_outlined,
              label: Strings.fuelPrice,
              value: state.settings.fuelPrice.toString(),
              suffix: 'zł/L',
              onEdit: cubit.updateFuelPrice,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            const _Divider(),
            _TextFieldTile(
              icon: Icons.local_gas_station_outlined,
              label: Strings.tankCapacity,
              value: state.settings.tankSize.toString(),
              suffix: 'L',
              onEdit: cubit.updateTankSize,
            ),
            const _Divider(),
            _ReadOnlyTile(
              icon: Icons.water_drop_outlined,
              label: 'Pozostałe paliwo',
              value: '${state.settings.leftFuel} %',
            ),
          ],
        ),
        const SizedBox(height: 18),

        // ── Vehicle ──────────────────────────────────────────────────────
        _SectionHeader(title: 'Pojazd'),
        _SettingsCard(
          children: [
            _TextFieldTile(
              icon: Icons.tag,
              label: 'VIN',
              value: state.settings.vin ?? '',
              suffix: '',
              onEdit: cubit.updateVin,
              keyboardType: TextInputType.text,
            ),
          ],
        ),
        const SizedBox(height: 18),

        // ── Tryb lokalny ─────────────────────────────────────────────────────
        _SectionHeader(title: 'Tryb lokalny'),
        _SettingsCard(
          children: [
            _LocalFileTile(state: state, cubit: cubit),
            const _Divider(),
            _LocalModeButton(state: state),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// ─── Section header ───────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: tt.titleSmall?.copyWith(
          fontWeight: FontWeight.w900,
          color: cs.onSurfaceVariant,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

// ─── Card wrapper ─────────────────────────────────────────────────────────────

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, indent: 16, endIndent: 0);
}

// ─── Device tile ──────────────────────────────────────────────────────────────

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.state, required this.cubit});
  final SettingsState state;
  final SettingsCubit cubit;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final settings = state.settings;
    final hasDevice = settings.deviceAddress != null;

    return BlocBuilder<LiveDataCubit, LiveDataState>(
      bloc: GlobalBlocs.liveData,
      builder: (context, liveState) {
        final connected = liveState.isObdConnected;
        final connecting = liveState.isConnecting;
        final busy = connecting || liveState.isTripClosing;
        final canChangeDevice = !connected && !busy;
        final statusText = !hasDevice
            ? Strings.noSelectedDevice
            : connected
            ? Strings.deviceConnected
            : connecting
            ? Strings.connectionInProgress
            : liveState.isConnectingError
            ? Strings.connectionFailed(liveState.connectionError)
            : Strings.deviceDisconnected;
        final statusColor = connected
            ? const Color(0xFF34C759)
            : connecting
            ? const Color(0xFFFF9F0A)
            : liveState.isConnectingError
            ? cs.error
            : cs.onSurfaceVariant;
        final statusIcon = connected
            ? Icons.bluetooth_connected
            : liveState.isConnectingError
            ? Icons.bluetooth_disabled
            : Icons.bluetooth;

        Future<void> connect() async {
          final success = await GlobalBlocs.liveData.connectSelectedDevice(
            newAddress: settings.deviceAddress,
            localFile: settings.selectedJson,
            fuelPrice: settings.fuelPrice,
            tankSize: settings.tankSize,
          );
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                success
                    ? Strings.deviceConnected
                    : Strings.connectionFailed(
                        GlobalBlocs.liveData.state.connectionError,
                      ),
              ),
            ),
          );
        }

        Future<void> startTrip() async {
          final success = await GlobalBlocs.liveData.startLiveTrip(
            localFile: settings.selectedJson,
            fuelPrice: settings.fuelPrice,
            tankSize: settings.tankSize,
          );
          if (!success || !context.mounted) return;
          Navigation.instance.push(
            SharedRoutes.liveData,
            arguments: LiveDataPageArguments(isLocalMode: false),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: Icon(
                statusIcon,
                color: hasDevice ? statusColor : cs.onSurfaceVariant,
              ),
              title: Text(
                settings.deviceDescription,
                style: tt.bodyMedium?.copyWith(
                  color: hasDevice ? cs.onSurface : cs.onSurfaceVariant,
                ),
              ),
              subtitle: Text(
                '${Strings.selectedDevice} · $statusText',
                style: tt.bodySmall?.copyWith(color: statusColor),
              ),
              trailing: FilledButton.tonal(
                onPressed: canChangeDevice
                    ? () async {
                        final BluetoothDevice device = await Navigation.instance
                            .push(SharedRoutes.selectBoundedDevice);
                        cubit.updateDevice(device);
                      }
                    : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Zmień'),
              ),
            ),
            if (hasDevice) ...[
              const Divider(height: 1, indent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: connecting ? null : connect,
                      icon: const Icon(Icons.bluetooth_searching, size: 18),
                      label: Text(
                        connected ? 'Połącz ponownie' : Strings.connectToObd,
                      ),
                    ),
                    if (connected)
                      OutlinedButton.icon(
                        onPressed: () =>
                            GlobalBlocs.liveData.disconnectSelectedDevice(),
                        icon: const Icon(Icons.link_off, size: 18),
                        label: const Text(Strings.disconnectFromObd),
                      ),
                    FilledButton.tonal(
                      onPressed: connected && !busy ? startTrip : null,
                      child: const Text(Strings.startLiveTrip),
                    ),
                  ],
                ),
              ),
              if (!connected && !connecting)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    Strings.connectionRequired,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              if (connected)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    'Rozłącz urządzenie, aby wybrać inne.',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

// ─── Local file tile ──────────────────────────────────────────────────────────

class _LocalFileTile extends StatelessWidget {
  const _LocalFileTile({required this.state, required this.cubit});
  final SettingsState state;
  final SettingsCubit cubit;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.folder_outlined, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(child: Text(Strings.selectFile, style: tt.bodyMedium)),
          DropdownButton<String>(
            value: state.settings.selectedJson,
            onChanged: cubit.updateJson,
            underline: const SizedBox.shrink(),
            style: tt.bodyMedium?.copyWith(color: cs.primary),
            isDense: true,
            items: Constants.localFiles
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
          ),
        ],
      ),
    );
  }
}

// ─── Local mode button tile ────────────────────────────────────────────────────

class _LocalModeButton extends StatelessWidget {
  const _LocalModeButton({required this.state});
  final SettingsState state;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.tonal(
          onPressed: () {
            final settings = state.settings;
            GlobalBlocs.liveData.createConnection(
              newAddress: null,
              fuelPrice: settings.fuelPrice,
              tankSize: settings.tankSize,
              localFile: settings.selectedJson,
              isLocalMode: true,
            );
            Navigation.instance.push(
              SharedRoutes.liveData,
              arguments: LiveDataPageArguments(isLocalMode: true),
            );
          },
          child: const Text('Uruchom lokalny przejazd'),
        ),
      ),
    );
  }
}

// ─── Fuel type tile ───────────────────────────────────────────────────────────

class _FuelTypeTile extends StatelessWidget {
  const _FuelTypeTile({required this.value, required this.onChanged});
  final FuelType value;
  final ValueChanged<FuelType?> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.local_gas_station, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(child: Text(Strings.fuelType, style: tt.bodyMedium)),
          DropdownButton<FuelType>(
            value: value,
            onChanged: onChanged,
            underline: const SizedBox.shrink(),
            style: tt.bodyMedium?.copyWith(color: cs.primary),
            isDense: true,
            items: FuelType.values
                .map((e) => DropdownMenuItem(value: e, child: Text(e.name)))
                .toList(),
          ),
        ],
      ),
    );
  }
}

// ─── Read-only tile ───────────────────────────────────────────────────────────

class _ReadOnlyTile extends StatelessWidget {
  const _ReadOnlyTile({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: tt.bodyMedium)),
          Text(
            value,
            style: tt.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Editable text field tile ─────────────────────────────────────────────────

class _TextFieldTile extends StatelessWidget {
  const _TextFieldTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.suffix,
    required this.onEdit,
    this.keyboardType = TextInputType.number,
  });

  final IconData icon;
  final String label;
  final String value;
  final String suffix;
  final Function(String) onEdit;
  final TextInputType keyboardType;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: tt.bodyMedium)),
          SizedBox(
            width: 90,
            child: SettingsTextField(
              initalValue: value,
              onEdit: onEdit,
              keyboardType: keyboardType,
            ),
          ),
          if (suffix.isNotEmpty) ...[
            const SizedBox(width: 6),
            SizedBox(
              width: 34,
              child: Text(
                suffix,
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Text field ───────────────────────────────────────────────────────────────

class SettingsTextField extends StatefulWidget {
  const SettingsTextField({
    super.key,
    required this.initalValue,
    required this.onEdit,
    this.validator,
    this.keyboardType = TextInputType.number,
  });

  final String initalValue;
  final Function(String) onEdit;
  final String? Function(String?)? validator;
  final TextInputType keyboardType;

  @override
  State<SettingsTextField> createState() => _SettingsTextFieldState();
}

class _SettingsTextFieldState extends State<SettingsTextField> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextFormField(
      initialValue: widget.initalValue,
      keyboardType: widget.keyboardType,
      textAlign: TextAlign.end,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: cs.onSurface,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: cs.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: cs.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: cs.error),
        ),
        errorStyle: const TextStyle(fontSize: 9, height: 0.8),
      ),
      inputFormatters: [
        if (widget.keyboardType == TextInputType.number)
          FilteringTextInputFormatter.digitsOnly,
        if (widget.keyboardType.index == 2)
          FilteringTextInputFormatter.deny(
            RegExp(r','),
            replacementString: '.',
          ),
      ],
      validator: widget.validator ?? Validators.positiveNumberValidator,
      onChanged: widget.onEdit,
      autovalidateMode: AutovalidateMode.onUserInteraction,
    );
  }
}

class _ObdLineEndingSection extends StatelessWidget {
  const _ObdLineEndingSection({required this.state, required this.cubit});

  final SettingsState state;
  final SettingsCubit cubit;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      children: [
        RadioGroup<ObdLineEnding>(
          groupValue: state.settings.obdLineEnding,
          onChanged: (value) {
            if (value != null) cubit.updateObdLineEnding(value);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Zakończenie linii komendy OBD',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              for (final ending in ObdLineEnding.values)
                ListTile(
                  title: Text(ending.label),
                  subtitle: Text(ending.description),
                  leading: Radio<ObdLineEnding>(value: ending),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
