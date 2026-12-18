import 'dart:async';

import 'package:flutter/material.dart';

import '../config/sensor_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/foot_reading.dart';
import '../models/foot_side.dart';
import '../models/shoe_device.dart';
import '../models/y_calibration.dart';
import '../services/shoe_service.dart';
import '../utils/csv_saver.dart';
import 'csv_files_screen.dart';
import '../widgets/pressure_foot_view.dart';
import '../widgets/reading_panel.dart';

/// Which reference point the user is being asked to tap.
enum _CalibrationStep { low, high }

/// Screen 2: live pressure dot on the foot image.
class FootScreen extends StatefulWidget {
  const FootScreen({super.key, required this.service, required this.device});

  final ShoeService service;
  final ShoeDevice device;

  @override
  State<FootScreen> createState() => _FootScreenState();
}

class _FootScreenState extends State<FootScreen>
    with SingleTickerProviderStateMixin {
  static const _footSideKey = 'selected_foot_side';

  late final TabController _tabController = TabController(
    length: FootSide.values.length,
    initialIndex: FootSide.right.index,
    vsync: this,
  )..addListener(_onTabChanged);

  FootSide get _side => FootSide.values[_tabController.index];

  List<FootReading> _history = const [];

  /// Active CSV recorder while recording; null when stopped. Each
  /// start creates a new CSV file and rows are written as they arrive.
  CsvSessionRecorder? _recorder;

  bool get _isRecording => _recorder != null;

  late final StreamSubscription<FootReading> _readingsSub;
  late final StreamSubscription<ShoeConnectionState> _connectionSub;

  YCalibration _calibration = YCalibration.defaults();
  _CalibrationStep? _calibrationStep;
  double? _pendingLowFraction;

  static final _lowLabel = 'Y = ${SensorConfig.calibrationYLow.round()}';
  static final _highLabel = 'Y = ${SensorConfig.calibrationYHigh.round()}';

  @override
  void initState() {
    super.initState();
    YCalibration.load().then((c) {
      if (mounted) setState(() => _calibration = c);
    });
    SharedPreferences.getInstance().then((prefs) {
      final saved = prefs.getString(_footSideKey);
      final side = FootSide.values.where((s) => s.name == saved).firstOrNull;
      if (mounted && side != null) _tabController.index = side.index;
    });
    _readingsSub = widget.service.readings.listen(_onReading);
    _connectionSub = widget.service.connectionState.listen((state) {
      if (state == ShoeConnectionState.disconnected && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${widget.device.name} disconnected')),
        );
        Navigator.of(context).maybePop();
      }
    });
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    setState(() {}); // Redraw with the newly selected foot.
    final side = _side;
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setString(_footSideKey, side.name),
    );
  }

  void _onReading(FootReading raw) {
    final reading = raw.oriented();
    _recorder?.add(reading, foot: _side.name);
    final next = [..._history, reading];
    final keep = SensorConfig.trailLength + 1;
    setState(() {
      _history = next.length > keep ? next.sublist(next.length - keep) : next;
    });
  }

  @override
  void dispose() {
    _readingsSub.cancel();
    _connectionSub.cancel();
    _recorder?.close(); // Writes any remaining rows; safe to not await.
    _tabController.dispose();
    super.dispose();
  }

  void _startRecording() {
    if (_isRecording) return;
    setState(() => _recorder = CsvSessionRecorder());
    _showMessage('Recording started');
  }

  Future<void> _stopRecording() async {
    final recorder = _recorder;
    if (recorder == null) return;
    setState(() => _recorder = null);
    await recorder.close();
    _showMessage('Recording saved (${recorder.rowCount} rows)');
  }

  void _startCalibration() {
    setState(() {
      _calibrationStep = _CalibrationStep.low;
      _pendingLowFraction = null;
    });
  }

  void _cancelCalibration() {
    setState(() {
      _calibrationStep = null;
      _pendingLowFraction = null;
    });
  }

  Future<void> _onTapFoot(double fraction) async {
    switch (_calibrationStep) {
      case _CalibrationStep.low:
        setState(() {
          _pendingLowFraction = fraction;
          _calibrationStep = _CalibrationStep.high;
        });
      case _CalibrationStep.high:
        if ((fraction - _pendingLowFraction!).abs() < 0.01) {
          _showMessage('Tap a different spot from $_lowLabel');
          return;
        }
        final calibration = YCalibration(
          lowFraction: _pendingLowFraction!,
          highFraction: fraction,
        );
        setState(() {
          _calibration = calibration;
          _calibrationStep = null;
          _pendingLowFraction = null;
        });
        await calibration.save();
        _showMessage('Y calibration saved');
      case null:
        break;
    }
  }

  Future<void> _resetCalibration() async {
    await YCalibration.reset();
    if (!mounted) return;
    setState(() => _calibration = YCalibration.defaults());
    _showMessage('Y calibration reset to default');
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  List<FootGuideLine> get _guideLines {
    if (_calibrationStep == null) return const [];
    return [
      FootGuideLine(
        fraction: _pendingLowFraction ?? _calibration.lowFraction,
        label: _lowLabel,
      ),
      if (_calibrationStep == _CalibrationStep.low ||
          _pendingLowFraction == null)
        FootGuideLine(fraction: _calibration.highFraction, label: _highLabel),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final current = _history.isEmpty ? null : _history.last;
    final calibrating = _calibrationStep != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Calibrate',
            icon: const Icon(Icons.straighten),
            onSelected: (value) => switch (value) {
              'calibrate' => _startCalibration(),
              'reset' => _resetCalibration(),
              _ => null,
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'calibrate', child: Text('Calibrate Y')),
              PopupMenuItem(value: 'reset', child: Text('Reset Y calibration')),
            ],
          ),
          IconButton(
            tooltip: 'Saved CSV files',
            icon: const Icon(Icons.folder_open),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    CsvFilesScreen(recordingPath: _recorder?.file?.path),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Disconnect',
            icon: const Icon(Icons.bluetooth_disabled),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [for (final side in FootSide.values) Tab(text: side.label)],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (calibrating) _calibrationBanner(context),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: PressureFootView(
                    side: _side,
                    readings: _history,
                    calibration: _calibration,
                    guideLines: _guideLines,
                    onTapFoot: calibrating ? _onTapFoot : null,
                  ),
                ),
              ),
            ),
            _recordingControls(),
            ReadingPanel(reading: current),
          ],
        ),
      ),
    );
  }

  Widget _recordingControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _isRecording ? null : _startRecording,
              icon: const Icon(Icons.fiber_manual_record),
              label: const Text('Start Recording'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _isRecording ? _stopRecording : null,
              icon: const Icon(Icons.stop),
              label: const Text('Stop Recording'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _calibrationBanner(BuildContext context) {
    final theme = Theme.of(context);
    final label = _calibrationStep == _CalibrationStep.low
        ? _lowLabel
        : _highLabel;
    final step = _calibrationStep == _CalibrationStep.low ? 1 : 2;

    return Container(
      width: double.infinity,
      color: theme.colorScheme.primaryContainer,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Step $step of 2: tap on the foot where $label is',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          TextButton(
            onPressed: _cancelCalibration,
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
