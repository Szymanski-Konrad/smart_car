import 'package:flutter/material.dart';
import 'package:smart_car_old/services/bluetooth_debug_logger.dart';

/// Widok na żywo wpisów logu komunikacji Bluetooth / OBD.
class BluetoothLogView extends StatefulWidget {
  const BluetoothLogView({super.key});

  @override
  State<BluetoothLogView> createState() => _BluetoothLogViewState();
}

class _BluetoothLogViewState extends State<BluetoothLogView> {
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    BluetoothDebugLogger.instance.entries.addListener(_scrollToBottom);
  }

  @override
  void dispose() {
    BluetoothDebugLogger.instance.entries.removeListener(_scrollToBottom);
    _controller.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_controller.hasClients) {
        _controller.jumpTo(_controller.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BtLogEntry>>(
      valueListenable: BluetoothDebugLogger.instance.entries,
      builder: (context, logs, _) {
        if (logs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Brak wpisów. Połącz się z urządzeniem OBD, aby zobaczyć '
                'komunikację Bluetooth na żywo.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          );
        }

        return ListView.builder(
          controller: _controller,
          padding: const EdgeInsets.all(12),
          itemCount: logs.length,
          itemBuilder: (context, index) => _LogRow(entry: logs[index]),
        );
      },
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.entry});

  final BtLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = _levelColor(entry.level, cs);
    final time = entry.timeLabel.substring(11); // czas z dokładnością do ms

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            time,
            style: tt.bodySmall?.copyWith(
              fontFamily: 'monospace',
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              entry.level.label,
              style: tt.labelSmall?.copyWith(
                fontFamily: 'monospace',
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              entry.message,
              style: tt.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _levelColor(BtLogLevel level, ColorScheme cs) {
    switch (level) {
      case BtLogLevel.error:
        return cs.error;
      case BtLogLevel.success:
        return Colors.green;
      case BtLogLevel.connect:
        return Colors.blue;
      case BtLogLevel.sent:
        return Colors.orange;
      case BtLogLevel.received:
        return Colors.cyan;
      case BtLogLevel.info:
        return cs.onSurfaceVariant;
    }
  }
}

/// Przyciski sterowania logiem: udostępnij, e-mail, wyczyść.
class BluetoothLogControls extends StatelessWidget {
  const BluetoothLogControls({super.key});

  @override
  Widget build(BuildContext context) {
    final logger = BluetoothDebugLogger.instance;

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      alignment: WrapAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: () => _share(context, logger),
          icon: const Icon(Icons.share, size: 18),
          label: const Text('Udostępnij'),
        ),
        OutlinedButton.icon(
          onPressed: () => _email(context, logger),
          icon: const Icon(Icons.mail_outline, size: 18),
          label: const Text('E-mail'),
        ),
        OutlinedButton.icon(
          onPressed: () => _clear(context, logger),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Wyczyść'),
        ),
      ],
    );
  }

  Future<void> _share(
    BuildContext context,
    BluetoothDebugLogger logger,
  ) async {
    try {
      await logger.shareLogs();
    } catch (e) {
      if (!context.mounted) return;
      _showMessage(context, 'Błąd udostępniania: $e');
    }
  }

  Future<void> _email(
    BuildContext context,
    BluetoothDebugLogger logger,
  ) async {
    try {
      await logger.emailLogs();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Przygotowano e-mail z logami')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      _showMessage(context, 'Błąd wysyłania e-mail: $e');
    }
  }

  Future<void> _clear(
    BuildContext context,
    BluetoothDebugLogger logger,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wyczyść logi'),
        content: const Text('Czy na pewno usunąć wszystkie zapisane logi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Wyczyść', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await logger.clearLogs();
    }
  }

  void _showMessage(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
