/// A shoe found during scanning.
class ShoeDevice {
  const ShoeDevice({required this.id, required this.name, required this.rssi});

  /// Platform identifier (MAC address on Android, UUID on iOS).
  final String id;
  final String name;

  /// Signal strength in dBm.
  final int rssi;

  @override
  bool operator ==(Object other) => other is ShoeDevice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

enum ShoeConnectionState { disconnected, connecting, connected }
