import '../models/foot_reading.dart';
import '../models/shoe_device.dart';

/// Everything the UI needs from the shoe. The mock and the real BLE
/// implementation both implement this, so screens don't change when swapping.
abstract class ShoeService {
  /// Devices found in the current scan (full list, emitted on every change).
  Stream<List<ShoeDevice>> get scanResults;

  Stream<bool> get isScanning;

  Stream<ShoeConnectionState> get connectionState;

  /// Continuous sensor samples from the connected shoe.
  Stream<FootReading> get readings;

  Future<void> startScan();

  Future<void> stopScan();

  Future<void> connect(ShoeDevice device);

  Future<void> disconnect();

  void dispose();
}

/// An error with a message that can be shown to the user as-is.
class ShoeServiceException implements Exception {
  const ShoeServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
