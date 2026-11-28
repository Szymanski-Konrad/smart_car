import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_classic_serial/flutter_bluetooth_classic.dart';
import 'package:smart_car_old/pages/device_search/ui/bluetooth_device_entry.dart';
import 'package:smart_car_old/utils/bluetooth_permissions.dart';
import 'package:smart_car_old/utils/logger.dart';

class SelectBondedDevicePage extends StatefulWidget {
  const SelectBondedDevicePage({Key? key});

  @override
  _SelectBondedDevicePage createState() => _SelectBondedDevicePage();
}

class _SelectBondedDevicePage extends State<SelectBondedDevicePage> {
  _SelectBondedDevicePage();

  final FlutterBluetoothClassic _bluetooth = FlutterBluetoothClassic();
  List<BluetoothDevice> devices = List<BluetoothDevice>.empty(growable: true);

  @override
  void initState() {
    super.initState();
    _loadPairedDevices();
  }

  Future<void> _loadPairedDevices() async {
    if (!await BluetoothPermissions.ensureGranted()) {
      _showError('Bluetooth permissions are required to find devices.');
      return;
    }

    try {
      final pairedDevices = await _bluetooth.getPairedDevices();
      if (!mounted) return;
      setState(() => devices = pairedDevices);
    } catch (e) {
      Logger.logToFile('Failed to load paired devices: $e');
      _showError('Could not load paired devices. Please try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Select device')),
      body: ListView(
        children: devices
            .map(
              (device) => BluetoothDeviceListEntry(
                device: device,
                onTap: () => Navigator.of(context).pop(device),
              ),
            )
            .toList(),
      ),
    );
  }
}
