import 'package:flutter/material.dart';
import 'package:smart_car_old/utils/ui/bluetooth_log_view.dart';

/// Zakładka z na żywo aktualizowanym logiem komunikacji Bluetooth / OBD.
class BluetoothLogsTab extends StatelessWidget {
  const BluetoothLogsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: BluetoothLogControls(),
        ),
        const Expanded(child: BluetoothLogView()),
      ],
    );
  }
}
