import 'package:flutter_test/flutter_test.dart';
import 'package:infisole/models/y_calibration.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const calibration = YCalibration(lowFraction: 0.4, highFraction: 0.5);

  test('reference points land exactly where they were tapped', () {
    expect(calibration.yToFraction(50), closeTo(0.4, 1e-9));
    expect(calibration.yToFraction(60), closeTo(0.5, 1e-9));
  });

  test('other Y values are interpolated and extrapolated linearly', () {
    expect(calibration.yToFraction(55), closeTo(0.45, 1e-9));
    expect(calibration.yToFraction(70), closeTo(0.6, 1e-9));
    expect(calibration.yToFraction(30), closeTo(0.2, 1e-9));
  });

  test('positions are clamped to the foot', () {
    expect(calibration.yToFraction(0), 0);
    expect(calibration.yToFraction(200), 1);
  });

  test('works when Y increases toward the toes', () {
    const reversed = YCalibration(lowFraction: 0.6, highFraction: 0.5);
    expect(reversed.yToFraction(70), closeTo(0.4, 1e-9));
  });

  test('save and load round-trip, reset returns defaults', () async {
    SharedPreferences.setMockInitialValues({});
    await calibration.save();
    final loaded = await YCalibration.load();
    expect(loaded.lowFraction, 0.4);
    expect(loaded.highFraction, 0.5);

    await YCalibration.reset();
    final defaults = await YCalibration.load();
    expect(defaults.lowFraction, YCalibration.defaults().lowFraction);
  });
}
