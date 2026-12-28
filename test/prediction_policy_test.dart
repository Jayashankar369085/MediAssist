import 'package:flutter_test/flutter_test.dart';
import 'package:mediassist/services/prediction_policy.dart';

void main() {
  const labels = ['actinic keratosis', 'allergy', 'angina', 'appendicitis'];

  test('calibration is a no-op at temperature 1', () {
    const policy = PredictionPolicy();
    final calibrated = policy.calibrate([0.1, 0.2, 0.3, 0.4]);
    expect(calibrated.reduce((a, b) => a + b), closeTo(1.0, 1e-9));
    expect(calibrated[3], closeTo(0.4, 1e-9));
  });

  test('temperature scaling preserves ranking and sums to one', () {
    const policy = PredictionPolicy(temperature: 2.0);
    final calibrated = policy.calibrate([0.05, 0.7, 0.2, 0.05]);
    expect(calibrated[1], greaterThan(calibrated[2]));
    expect(calibrated.reduce((a, b) => a + b), closeTo(1.0, 1e-9));
    expect(calibrated[1], lessThan(0.7));
  });

  test('decodes the correct disease labels in probability order', () {
    const policy = PredictionPolicy();
    final decoded = policy.decode([0.1, 0.7, 0.15, 0.05], labels);
    expect(decoded, hasLength(3));
    expect(decoded[0].label, 'allergy');
    expect(decoded[1].label, 'angina');
    expect(decoded[2].label, 'actinic keratosis');
    expect(decoded[0].probability, closeTo(0.7, 1e-9));
  });

  test('ties are deterministic', () {
    const policy = PredictionPolicy();
    final first = policy.decode([0.5, 0.5, 0.0], labels.take(3).toList());
    final second = policy.decode([0.5, 0.5, 0.0], labels.take(3).toList());
    expect(first.map((e) => e.index), second.map((e) => e.index));
  });

  test('rejects mismatched probability and label lengths', () {
    const policy = PredictionPolicy();
    expect(
      () => policy.decode([0.5, 0.5], labels),
      throwsArgumentError,
    );
  });

  test('low confidence detects weak and close top choices', () {
    const policy = PredictionPolicy();
    final weak = policy.decode([0.2, 0.15, 0.1, 0.05], labels);
    expect(policy.isLowConfidence(weak), isTrue);

    final close = policy.decode([0.40, 0.36, 0.2, 0.04], labels);
    expect(policy.isLowConfidence(close), isTrue);

    final confident = policy.decode([0.85, 0.05, 0.05, 0.05], labels);
    expect(policy.isLowConfidence(confident), isFalse);
  });

  test('urgent guidance is driven by selected symptoms', () {
    final breathing = PredictionPolicy.urgentGuidance({'difficulty breathing'});
    expect(breathing, isNotEmpty);
    expect(breathing.first.toLowerCase(), contains('emergency'));

    final chest = PredictionPolicy.urgentGuidance({'chest tightness'});
    expect(chest.single.toLowerCase(), contains('urgent'));

    final stroke = PredictionPolicy.urgentGuidance({'focal weakness'});
    expect(stroke.single.toLowerCase(), contains('stroke'));

    expect(PredictionPolicy.urgentGuidance({'cough'}), isEmpty);
  });

  test('disclaimers state that this is not a diagnosis', () {
    expect(
      PredictionPolicy.medicalDisclaimer.toLowerCase(),
      contains('not a diagnosis'),
    );
    expect(
      PredictionPolicy.medicationDisclaimer.toLowerCase(),
      contains('not a prescription'),
    );
  });
}
