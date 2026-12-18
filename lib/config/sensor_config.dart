/// Central place for everything that depends on the real shoe hardware.
///
/// Update these values once the BLE details / sensor ranges are known.
class SensorConfig {
  SensorConfig._();

  // ---------------------------------------------------------------------------
  // Raw value ranges sent by the shoe. Incoming values are normalised to 0..1
  // using these ranges before being drawn on the foot image.
  // ---------------------------------------------------------------------------

  /// X axis: 0 = inner/left edge of the foot, max = outer/right edge.
  static const double xMin = 0;
  static const double xMax = 100;

  /// Y axis: 0 = toes, max = heel. Only used until Y is calibrated in the app.
  static const double yMin = 0;
  static const double yMax = 100;

  /// The two Y values the user marks on the foot in calibration mode.
  /// All other Y values are placed relative to these.
  static const double calibrationYLow = 50;
  static const double calibrationYHigh = 60;

  /// Z axis = pressure.
  static const double zMin = 0;
  static const double zMax = 1023;

  /// Flip the shoe's values as soon as they arrive: X becomes xMin + xMax - X
  /// (and the same for Y). The flipped values are what's drawn, shown in the
  /// panel and used for Y calibration.
  static const bool invertX = true;
  static const bool invertY = true;

  // ---------------------------------------------------------------------------
  // Dot appearance.
  // ---------------------------------------------------------------------------

  /// Dot radius as a fraction of the drawn foot width, at min / max pressure.
  static const double minDotRadiusFraction = 0.03;
  static const double maxDotRadiusFraction = 0.28;

  /// Number of previous readings drawn as a fading trail (0 = off).
  static const int trailLength = 12;

  // ---------------------------------------------------------------------------
  // BLE — matches arduino/smart_shoe_mock/smart_shoe_mock.ino.
  // Packet: 12 bytes little-endian, float32 x, float32 y, float32 z.
  // ---------------------------------------------------------------------------

  /// Only show devices whose advertised name starts with this ('' = show all).
  static const String deviceNamePrefix = 'SmartShoe';
  static const String serviceUuid = '4ba67ac2-d9f9-4526-9d3d-2c161c4b70fa';
  static const String dataCharacteristicUuid =
      '3ee44b7e-9447-4d89-8ffb-ab1b0862ffe6';

  static const Duration scanTimeout = Duration(seconds: 10);
}
