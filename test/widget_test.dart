import 'package:flutter_test/flutter_test.dart';
import 'package:vibenova/services/audio/dsp_controller.dart';

void main() {
  test('8D turnSecondsToHz clamps to safe [2s..20s] bounds', () {
    expect(DspFilterBuilder.turnSecondsToHz(10.0), closeTo(0.1, 0.0001));
    expect(DspFilterBuilder.turnSecondsToHz(0.5), closeTo(0.5, 0.0001));
    expect(DspFilterBuilder.turnSecondsToHz(50.0), closeTo(0.05, 0.0001));
  });
}
