import 'dart:math' as math;

/// A single decoded model output.
class PredictionCandidate {
  const PredictionCandidate({
    required this.index,
    required this.label,
    required this.probability,
  });

  final int index;
  final String label;

  /// Calibrated model probability (not the probability the patient has the
  /// disease).
  final double probability;
}

/// Pure post-processing for the TFLite symptom model.
///
/// Kept free of plugin/platform code so it can be unit tested.
class PredictionPolicy {
  const PredictionPolicy({
    this.temperature = 1.0,
    this.lowConfidenceThreshold = 0.40,
    this.minimumMargin = 0.10,
  });

  final double temperature;
  final double lowConfidenceThreshold;
  final double minimumMargin;

  /// Convert the model's softmax output to temperature-scaled probabilities.
  ///
  /// Temperature is fitted on a held-out validation split during training.
  List<double> calibrate(List<double> probabilities) {
    if (probabilities.isEmpty) return const [];
    if ((temperature - 1.0).abs() < 1e-6) {
      return List<double>.from(probabilities);
    }
    final logits = probabilities
        .map((p) => math.log(p.clamp(1e-12, 1.0)) / temperature)
        .toList();
    final maxLogit = logits.reduce(math.max);
    final expValues = logits.map((v) => math.exp(v - maxLogit)).toList();
    final sum = expValues.fold<double>(0, (a, b) => a + b);
    return expValues.map((v) => v / sum).toList();
  }

  /// Decode the top-k classes from model output. Ties are broken by index so
  /// repeated predictions are deterministic.
  List<PredictionCandidate> decode(
    List<double> probabilities,
    List<String> labels, {
    int topK = 3,
  }) {
    if (probabilities.length != labels.length) {
      throw ArgumentError(
        'Model returned ${probabilities.length} probabilities for '
        '${labels.length} labels.',
      );
    }
    final calibrated = calibrate(probabilities);
    final indices = List<int>.generate(calibrated.length, (i) => i);
    indices.sort((a, b) {
      final byProbability = calibrated[b].compareTo(calibrated[a]);
      return byProbability != 0 ? byProbability : a.compareTo(b);
    });
    return indices
        .take(math.min(topK, indices.length))
        .map(
          (i) => PredictionCandidate(
            index: i,
            label: labels[i],
            probability: calibrated[i],
          ),
        )
        .toList();
  }

  /// Whether the evidence is too weak to present a leading condition.
  bool isLowConfidence(List<PredictionCandidate> candidates) {
    if (candidates.isEmpty) return true;
    final top1 = candidates.first.probability;
    final top2 = candidates.length > 1 ? candidates[1].probability : 0.0;
    return top1 < lowConfidenceThreshold || (top1 - top2) < minimumMargin;
  }

  /// Red-flag guidance driven by the *selected symptoms*, not the prediction.
  ///
  /// These messages are educational first-aid/urgent-care prompts and do not
  /// change the model output.
  static List<String> urgentGuidance(Set<String> selectedIds) {
    final messages = <String>[];
    final breathing = {
      'shortness of breath',
      'difficulty breathing',
      'breathing fast',
      'hurts to breath',
    };
    if (selectedIds.any(breathing.contains)) {
      messages.add(
        'Severe or worsening breathlessness, bluish lips, or inability to '
        'speak a full sentence is an emergency. Call your local emergency '
        'number.',
      );
    }
    final chest = {
      'sharp chest pain',
      'chest tightness',
      'burning chest pain',
    };
    if (selectedIds.any(chest.contains)) {
      messages.add(
        'Chest pain or pressure, especially with sweating, nausea, or pain '
        'spreading to the arm or jaw, needs urgent medical assessment.',
      );
    }
    final stroke = {
      'focal weakness',
      'difficulty speaking',
      'loss of sensation',
    };
    if (selectedIds.any(stroke.contains)) {
      messages.add(
        'Sudden weakness or numbness on one side, facial droop, or trouble '
        'speaking may be a stroke. Seek emergency care immediately.',
      );
    }
    final bleeding = {
      'vomiting blood',
      'hemoptysis',
      'melena',
      'blood in stool',
    };
    if (selectedIds.any(bleeding.contains)) {
      messages.add(
        'Vomiting blood, coughing up blood, or black/tarry stools needs '
        'urgent medical assessment.',
      );
    }
    if (selectedIds.contains('seizures') || selectedIds.contains('fainting')) {
      messages.add(
        'A first seizure, fainting with injury, or loss of consciousness '
        'should be assessed urgently.',
      );
    }
    return messages;
  }

  static const String medicalDisclaimer =
      'This is an AI-assisted informational prediction, not a diagnosis. '
      'It is based on a public symptom-disease dataset and does not know your '
      'medical history, medicines, examination findings, or test results. '
      'Always consult a qualified healthcare professional.';

  static const String medicationDisclaimer =
      'Medicines listed below are general educational examples from the '
      'dataset, not a prescription. Never start, stop, or change a prescription '
      'medicine based on this result.';
}
