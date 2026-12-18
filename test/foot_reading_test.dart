import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:infisole/config/sensor_config.dart';
import 'package:infisole/models/foot_reading.dart';

List<int> packet(double x, double y, double z) {
  final data = ByteData(12)
    ..setFloat32(0, x, Endian.little)
    ..setFloat32(4, y, Endian.little)
    ..setFloat32(8, z, Endian.little);
  return data.buffer.asUint8List();
}

void main() {
  test('parses a 12-byte little-endian float packet from the ESP32', () {
    final r = FootReading.fromBytes(packet(37.5, 88.25, 900))!;
    expect(r.x, 37.5);
    expect(r.y, 88.25);
    expect(r.z, 900);
  });

  test('oriented() flips X and Y within their ranges, keeps Z', () {
    final r = FootReading.fromBytes(packet(20, 90, 500))!.oriented();
    expect(r.x, SensorConfig.invertX ? 80 : 20);
    expect(r.y, SensorConfig.invertY ? 10 : 90);
    expect(r.z, 500);
  });

  test('rejects short packets', () {
    expect(FootReading.fromBytes([1, 2, 3]), isNull);
  });

  test('rejects NaN values', () {
    expect(FootReading.fromBytes(packet(double.nan, 1, 1)), isNull);
  });
}
