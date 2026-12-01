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
  final BluetoothDebugLogger _logger = BluetoothDebugLogger.instance;

  List<BtLogEntry> _logs = const <BtLogEntry>[];
  bool _autoScroll = true;
  bool _scrollAfterBuild = false;

  @override
  void initState() {
    super.initState();
    _logs = List<BtLogEntry>.from(_logger.entries.value);
    _logger.entries.addListener(_onEntriesChanged);
    _controller.addListener(_onScrollChanged);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _jumpToBottom(force: true),
    );
  }

  @override
  void dispose() {
    _logger.entries.removeListener(_onEntriesChanged);
    _controller.removeListener(_onScrollChanged);
    _controller.dispose();
    super.dispose();
  }

  /// Synchronizuje widok z wpisami dodawanymi przez [BluetoothDebugLogger].
  void _onEntriesChanged() {
    if (!mounted) return;
    final atBottom = _isAtBottom();
    setState(() {
      _logs = List<BtLogEntry>.from(_logger.entries.value);
      // Nie wyrywamy widoku użytkownikowi, który przewinął w górę.
      _autoScroll = atBottom || _logs.isEmpty;
      _scrollAfterBuild = _autoScroll;
    });
  }

  void _onScrollChanged() {
    if (!mounted || !_controller.hasClients) return;
    final atBottom = _isAtBottom();
    if (atBottom != _autoScroll) {
      setState(() => _autoScroll = atBottom);
    }
  }

  bool _isAtBottom() {
    if (!_controller.hasClients) return true;
    return _controller.position.extentAfter <= 80;
  }

  void _scheduleScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToBottom());
  }

  void _jumpToBottom({bool force = false}) {
    if (!mounted || !_controller.hasClients) return;
    if (!force && !_autoScroll) return;
    _controller.jumpTo(_controller.position.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) {
    if (_scrollAfterBuild) {
      _scrollAfterBuild = false;
      _scheduleScroll();
    }

    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
          child: Row(
            children: [
              Icon(Icons.circle, size: 8, color: cs.primary),
              const SizedBox(width: 6),
              Text(
                'NA ŻYWO',
                style: tt.labelSmall?.copyWith(
                  color: cs.primary,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Text(
                '${_logs.length} wpisów',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        Expanded(
          child: _logs.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Brak wpisów. Połącz się z urządzeniem OBD, aby zobaczyć '
                      'komunikację Bluetooth na żywo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _controller,
                  padding: const EdgeInsets.all(12),
                  itemCount: _logs.length,
                  itemBuilder: (context, index) => _LogRow(entry: _logs[index]),
                ),
        ),
        if (!_autoScroll && _logs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FilledButton.icon(
                onPressed: () {
                  setState(() => _autoScroll = true);
                  _jumpToBottom(force: true);
                },
                icon: const Icon(Icons.arrow_downward, size: 16),
                label: const Text('Przewiń na dół'),
              ),
            ),
          ),
      ],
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

  Future<void> _share(BuildContext context, BluetoothDebugLogger logger) async {
    try {
      await logger.shareLogs();
    } catch (e) {
      if (!context.mounted) return;
      _showMessage(context, 'Błąd udostępniania: $e');
    }
  }

  Future<void> _email(BuildContext context, BluetoothDebugLogger logger) async {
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

  Future<void> _clear(BuildContext context, BluetoothDebugLogger logger) async {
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
