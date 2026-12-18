import 'dart:typed_data';

import '../config/sensor_config.dart';

/// One sample from the shoe: position (x, y) and pressure (z), in raw units.
class FootReading {
  const FootReading({
    required this.x,
    required this.y,
    required this.z,
    required this.timestamp,
  });

  /// Parses one BLE packet: 12 bytes little-endian, float32 x, y, z.
  /// Returns null for malformed packets.
  static FootReading? fromBytes(List<int> bytes) {
    if (bytes.length < 12) return null;
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final x = data.getFloat32(0, Endian.little);
    final y = data.getFloat32(4, Endian.little);
    final z = data.getFloat32(8, Endian.little);
    if (!x.isFinite || !y.isFinite || !z.isFinite) return null;
    return FootReading(x: x, y: y, z: z, timestamp: DateTime.now());
  }

  final double x;
  final double y;
  final double z;
  final DateTime timestamp;

  /// This reading with X and/or Y flipped per [SensorConfig.invertX] and
  /// [SensorConfig.invertY] (e.g. X 20 -> 80 on a 0..100 range).
  FootReading oriented() => FootReading(
        x: SensorConfig.invertX ? SensorConfig.xMin + SensorConfig.xMax - x : x,
        y: SensorConfig.invertY ? SensorConfig.yMin + SensorConfig.yMax - y : y,
        z: z,
        timestamp: timestamp,
      );

  double get normalizedX => _normalize(x, SensorConfig.xMin, SensorConfig.xMax);

  // Y is placed on the foot via YCalibration, not a fixed range.

  double get normalizedZ => _normalize(z, SensorConfig.zMin, SensorConfig.zMax);

  static double _normalize(double value, double min, double max) {
    if (max == min) return 0;
    return ((value - min) / (max - min)).clamp(0.0, 1.0);
  }

  @override
  String toString() => 'FootReading(x: $x, y: $y, z: $z)';
}
