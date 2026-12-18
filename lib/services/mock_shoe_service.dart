import 'dart:async';
import 'dart:math';

import '../config/sensor_config.dart';
import '../models/foot_reading.dart';
import '../models/shoe_device.dart';
import 'shoe_service.dart';

/// Fake shoe that simulates scanning and a walking gait cycle:
/// heel strike -> midfoot -> ball of foot -> big-toe push-off -> swing.
class MockShoeService implements ShoeService {
  MockShoeService({this.sampleRate = const Duration(milliseconds: 50)});

  final Duration sampleRate;

  final _scanResults = StreamController<List<ShoeDevice>>.broadcast();
  final _isScanning = StreamController<bool>.broadcast();
  final _connectionState = StreamController<ShoeConnectionState>.broadcast();
  final _readings = StreamController<FootReading>.broadcast();

  final _random = Random();
  final _found = <ShoeDevice>[];
  Timer? _scanTimer;
  Timer? _scanTimeout;
  Timer? _dataTimer;
  DateTime? _streamStart;

  static const _fakeDevices = [
    ShoeDevice(id: 'AA:BB:CC:00:00:01', name: 'SmartShoe L', rssi: -52),
    ShoeDevice(id: 'AA:BB:CC:00:00:02', name: 'SmartShoe R', rssi: -61),
    ShoeDevice(id: 'AA:BB:CC:00:00:03', name: 'Insole-Proto', rssi: -78),
  ];

  // Stance-phase keyframes: (phase 0..1, x, y, z) in raw sensor units.
  static const _keyframes = <List<double>>[
    [0.00, 38, 94, 150],
    [0.15, 37, 88, 900],
    [0.35, 58, 62, 450],
    [0.55, 50, 40, 600],
    [0.75, 45, 28, 980],
    [0.90, 24, 10, 720],
    [1.00, 22, 6, 40],
  ];
  static const _stanceMs = 1000;
  static const _swingMs = 600;

  @override
  Stream<List<ShoeDevice>> get scanResults => _scanResults.stream;

  @override
  Stream<bool> get isScanning => _isScanning.stream;

  @override
  Stream<ShoeConnectionState> get connectionState => _connectionState.stream;

  @override
  Stream<FootReading> get readings => _readings.stream;

  @override
  Future<void> startScan() async {
    await stopScan();
    _found.clear();
    _scanResults.add(const []);
    _isScanning.add(true);

    var index = 0;
    _scanTimer = Timer.periodic(const Duration(milliseconds: 700), (timer) {
      if (index >= _fakeDevices.length) {
        timer.cancel();
        return;
      }
      _found.add(_fakeDevices[index++]);
      _scanResults.add(List.unmodifiable(_found));
    });
    _scanTimeout = Timer(SensorConfig.scanTimeout, stopScan);
  }

  @override
  Future<void> stopScan() async {
    _scanTimer?.cancel();
    _scanTimeout?.cancel();
    if (!_isScanning.isClosed) _isScanning.add(false);
  }

  @override
  Future<void> connect(ShoeDevice device) async {
    await stopScan();
    _connectionState.add(ShoeConnectionState.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    _connectionState.add(ShoeConnectionState.connected);

    _streamStart = DateTime.now();
    _dataTimer?.cancel();
    _dataTimer = Timer.periodic(sampleRate, (_) => _emitSample());
  }

  @override
  Future<void> disconnect() async {
    _dataTimer?.cancel();
    _dataTimer = null;
    if (!_connectionState.isClosed) {
      _connectionState.add(ShoeConnectionState.disconnected);
    }
  }

  void _emitSample() {
    final now = DateTime.now();
    final elapsed = now.difference(_streamStart!).inMilliseconds;
    final t = elapsed % (_stanceMs + _swingMs);

    double x, y, z;
    if (t < _stanceMs) {
      final sample = _interpolate(t / _stanceMs);
      x = sample[0] + _noise(1.2);
      y = sample[1] + _noise(1.2);
      z = sample[2] + _noise(25);
    } else {
      // Foot in the air: no pressure.
      final last = _keyframes.last;
      x = last[1];
      y = last[2];
      z = 0;
    }

    _readings.add(FootReading(
      x: x.clamp(SensorConfig.xMin, SensorConfig.xMax),
      y: y.clamp(SensorConfig.yMin, SensorConfig.yMax),
      z: z.clamp(SensorConfig.zMin, SensorConfig.zMax),
      timestamp: now,
    ));
  }

  List<double> _interpolate(double phase) {
    for (var i = 0; i < _keyframes.length - 1; i++) {
      final a = _keyframes[i];
      final b = _keyframes[i + 1];
      if (phase <= b[0]) {
        final local = (phase - a[0]) / (b[0] - a[0]);
        final s = local * local * (3 - 2 * local); // smoothstep
        return [
          a[1] + (b[1] - a[1]) * s,
          a[2] + (b[2] - a[2]) * s,
          a[3] + (b[3] - a[3]) * s,
        ];
      }
    }
    final last = _keyframes.last;
    return [last[1], last[2], last[3]];
  }

  double _noise(double amplitude) => (_random.nextDouble() * 2 - 1) * amplitude;

  @override
  void dispose() {
    _scanTimer?.cancel();
    _scanTimeout?.cancel();
    _dataTimer?.cancel();
    _scanResults.close();
    _isScanning.close();
    _connectionState.close();
    _readings.close();
  }
}
