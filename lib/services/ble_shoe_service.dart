import 'dart:async';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../config/sensor_config.dart';
import '../models/foot_reading.dart';
import '../models/shoe_device.dart';
import 'shoe_service.dart';

/// Real shoe over Bluetooth Low Energy (see arduino/smart_shoe_mock).
class BleShoeService implements ShoeService {
  BleShoeService() {
    _scanningSub = FlutterBluePlus.isScanning.listen(_isScanning.add);
    _scanResultsSub = FlutterBluePlus.scanResults.listen(_onScanResults);
  }

  final _serviceGuid = Guid(SensorConfig.serviceUuid);
  final _dataCharGuid = Guid(SensorConfig.dataCharacteristicUuid);

  final _scanResults = StreamController<List<ShoeDevice>>.broadcast();
  final _isScanning = StreamController<bool>.broadcast();
  final _connectionState = StreamController<ShoeConnectionState>.broadcast();
  final _readings = StreamController<FootReading>.broadcast();

  late final StreamSubscription<bool> _scanningSub;
  late final StreamSubscription<List<ScanResult>> _scanResultsSub;
  StreamSubscription<List<int>>? _valueSub;
  StreamSubscription<BluetoothConnectionState>? _deviceStateSub;
  BluetoothDevice? _device;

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
    await _ensureBluetoothOn();
    _scanResults.add(const []);
    // No service filter here: depending on advertising packet size, the ESP32
    // may only put the name or only the UUID in the packet, so both are
    // checked in _onScanResults instead.
    await FlutterBluePlus.startScan(timeout: SensorConfig.scanTimeout);
  }

  @override
  Future<void> stopScan() => FlutterBluePlus.stopScan();

  void _onScanResults(List<ScanResult> results) {
    final devices = results
        .where(_isShoe)
        .map((r) => ShoeDevice(
              id: r.device.remoteId.str,
              name: _nameOf(r),
              rssi: r.rssi,
            ))
        .toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    if (!_scanResults.isClosed) _scanResults.add(devices);
  }

  bool _isShoe(ScanResult r) {
    if (r.advertisementData.serviceUuids.contains(_serviceGuid)) return true;
    final prefix = SensorConfig.deviceNamePrefix;
    final name = _nameOf(r);
    return prefix.isEmpty ? name.isNotEmpty : name.startsWith(prefix);
  }

  String _nameOf(ScanResult r) {
    final adv = r.advertisementData.advName;
    return adv.isNotEmpty ? adv : r.device.platformName;
  }

  @override
  Future<void> connect(ShoeDevice shoe) async {
    await stopScan();
    await _cleanupConnection();
    _connectionState.add(ShoeConnectionState.connecting);

    final device = BluetoothDevice.fromId(shoe.id);
    _device = device;
    try {
      await device.connect(timeout: const Duration(seconds: 15));

      final services = await device.discoverServices();
      final service = services.where((s) => s.uuid == _serviceGuid).firstOrNull;
      if (service == null) {
        throw StateError('Shoe service ${SensorConfig.serviceUuid} not found');
      }
      final dataChar = service.characteristics
          .where((c) => c.uuid == _dataCharGuid)
          .firstOrNull;
      if (dataChar == null) {
        throw StateError(
            'Data characteristic ${SensorConfig.dataCharacteristicUuid} not found');
      }

      _valueSub = dataChar.onValueReceived.listen(_onPacket);
      device.cancelWhenDisconnected(_valueSub!);
      await dataChar.setNotifyValue(true);

      // Subscribed after connecting, so the first event is "connected";
      // only a later drop triggers the disconnected state.
      _deviceStateSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _cleanupConnection();
          _connectionState.add(ShoeConnectionState.disconnected);
        }
      });

      _connectionState.add(ShoeConnectionState.connected);
    } catch (_) {
      await _cleanupConnection();
      await device.disconnect();
      _connectionState.add(ShoeConnectionState.disconnected);
      rethrow;
    }
  }

  void _onPacket(List<int> bytes) {
    final reading = FootReading.fromBytes(bytes);
    if (reading != null && !_readings.isClosed) _readings.add(reading);
  }

  @override
  Future<void> disconnect() async {
    final device = _device;
    await _cleanupConnection();
    await device?.disconnect();
    if (!_connectionState.isClosed) {
      _connectionState.add(ShoeConnectionState.disconnected);
    }
  }

  Future<void> _cleanupConnection() async {
    await _deviceStateSub?.cancel();
    await _valueSub?.cancel();
    _deviceStateSub = null;
    _valueSub = null;
    _device = null;
  }

  Future<void> _ensureBluetoothOn() async {
    if (!await FlutterBluePlus.isSupported) {
      throw const ShoeServiceException('Bluetooth LE is not supported on this device');
    }
    if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on) return;

    if (Platform.isAndroid) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (_) {
        // User declined; fall through to the check below.
      }
    }
    try {
      // iOS reports "unknown" briefly at startup before settling.
      await FlutterBluePlus.adapterState
          .firstWhere((s) => s == BluetoothAdapterState.on)
          .timeout(const Duration(seconds: 3));
    } on TimeoutException {
      throw const ShoeServiceException('Please turn on Bluetooth');
    }
  }

  @override
  void dispose() {
    _scanningSub.cancel();
    _scanResultsSub.cancel();
    disconnect();
    _scanResults.close();
    _isScanning.close();
    _connectionState.close();
    _readings.close();
  }
}
