import 'package:shared_preferences/shared_preferences.dart';

import '../config/sensor_config.dart';

/// Maps raw Y values onto the foot using two reference points the user taps:
/// where [SensorConfig.calibrationYLow] and [SensorConfig.calibrationYHigh]
/// sit on the foot. Every other Y is placed on the straight line through them.
///
/// Positions are fractions of the foot height: 0 = top of toes, 1 = heel.
class YCalibration {
  const YCalibration({required this.lowFraction, required this.highFraction});

  /// Before the user calibrates, place Y using the configured yMin..yMax range.
  factory YCalibration.defaults() => YCalibration(
        lowFraction: _rangeFraction(SensorConfig.calibrationYLow),
        highFraction: _rangeFraction(SensorConfig.calibrationYHigh),
      );

  /// Where Y = calibrationYLow (50) sits on the foot.
  final double lowFraction;

  /// Where Y = calibrationYHigh (60) sits on the foot.
  final double highFraction;

  /// Foot-height fraction (0..1) for a raw Y value.
  double yToFraction(double y) {
    const low = SensorConfig.calibrationYLow;
    const high = SensorConfig.calibrationYHigh;
    final fraction =
        lowFraction + (y - low) * (highFraction - lowFraction) / (high - low);
    return fraction.clamp(0.0, 1.0);
  }

  static double _rangeFraction(double y) =>
      (y - SensorConfig.yMin) / (SensorConfig.yMax - SensorConfig.yMin);

  // ---------------------------------------------------------------------------
  // Persistence.
  // ---------------------------------------------------------------------------

  static const _lowKey = 'y_calibration_low_fraction';
  static const _highKey = 'y_calibration_high_fraction';

  static Future<YCalibration> load() async {
    final prefs = await SharedPreferences.getInstance();
    final low = prefs.getDouble(_lowKey);
    final high = prefs.getDouble(_highKey);
    if (low == null || high == null) return YCalibration.defaults();
    return YCalibration(lowFraction: low, highFraction: high);
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_lowKey, lowFraction);
    await prefs.setDouble(_highKey, highFraction);
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lowKey);
    await prefs.remove(_highKey);
  }
}
