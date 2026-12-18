import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../models/shoe_device.dart';
import '../services/mock_shoe_service.dart';
import 'csv_files_screen.dart';
import 'foot_screen.dart';

/// Developer page for testing CSV recording without a real shoe.
///
/// Opens the real [FootScreen] fed by [MockShoeService], so recording,
/// the saved-files list and the viewer all run exactly as with hardware.
///
/// Launch with: `flutter run --dart-define=TEST=true`
class DevTestScreen extends StatefulWidget {
  const DevTestScreen({super.key});

  @override
  State<DevTestScreen> createState() => _DevTestScreenState();
}

class _DevTestScreenState extends State<DevTestScreen> {
  static const _device = ShoeDevice(
    id: 'MOCK:00:00:00:00:01',
    name: 'Mock Shoe',
    rssi: -50,
  );

  /// Sample interval of the fake shoe, in milliseconds.
  int _sampleMs = 50;

  /// If set, the fake shoe "disconnects" after this many seconds, which
  /// tests that the foot screen closes and the CSV is finalized.
  int? _autoDisconnectSec;

  bool _running = false;

  Future<void> _startSession() async {
    final service = MockShoeService(
      sampleRate: Duration(milliseconds: _sampleMs),
    );
    setState(() => _running = true);

    await service.connect(_device);
    final timer = _autoDisconnectSec == null
        ? null
        : Timer(Duration(seconds: _autoDisconnectSec!), service.disconnect);

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FootScreen(service: service, device: _device),
      ),
    );

    // Back on this page: stop the fake shoe. Give the foot screen's
    // recorder a moment to write its final rows before closing streams.
    timer?.cancel();
    await service.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    service.dispose();
    if (mounted) setState(() => _running = false);
  }

  void _openFiles() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CsvFilesScreen()),
    );
  }

  Future<void> _deleteAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all CSV files?'),
        content: const Text('This removes every .csv in the app folder.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final directory = await getApplicationDocumentsDirectory();
    var count = 0;
    for (final file in directory.listSync().whereType<File>()) {
      if (file.path.toLowerCase().endsWith('.csv')) {
        await file.delete();
        count++;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Deleted $count CSV file(s)')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('CSV test page')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Runs the real foot screen with a fake shoe. Every session '
            'should create one new CSV file that grows while it runs.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Text('Sample rate', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 100, label: Text('10 Hz')),
              ButtonSegment(value: 50, label: Text('20 Hz')),
              ButtonSegment(value: 10, label: Text('100 Hz')),
            ],
            selected: {_sampleMs},
            onSelectionChanged: (s) => setState(() => _sampleMs = s.first),
          ),
          const SizedBox(height: 24),
          Text('Simulate shoe disconnect', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<int?>(
            segments: const [
              ButtonSegment(value: null, label: Text('Never')),
              ButtonSegment(value: 10, label: Text('After 10 s')),
              ButtonSegment(value: 30, label: Text('After 30 s')),
            ],
            selected: {_autoDisconnectSec},
            onSelectionChanged: (s) =>
                setState(() => _autoDisconnectSec = s.first),
          ),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: _running ? null : _startSession,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start mock session'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _openFiles,
            icon: const Icon(Icons.folder_open),
            label: const Text('Open saved CSV files'),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _deleteAll,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete all CSV files'),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }
}
