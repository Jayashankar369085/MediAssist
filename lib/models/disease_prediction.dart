class DiseasePrediction {
  DiseasePrediction({
    required this.disease,
    required this.confidence,
    required this.description,
    required this.diet,
    required this.medications,
    required this.precautions,
    required this.workout,
    this.lowConfidence = false,
    this.urgentGuidance = const [],
    this.evidenceCount = 0,
  });

  final String disease;

  /// Calibrated model confidence in percent. This is the model's probability
  /// for the class, not the probability that the user has the disease.
  final double confidence;

  final String description;
  final List<String> diet;
  final List<String> medications;
  final List<String> precautions;
  final List<String> workout;

  /// True when the model output is weak or the top two classes are close.
  final bool lowConfidence;

  /// Educational red-flag messages derived from the selected symptoms.
  final List<String> urgentGuidance;

  final int evidenceCount;

  String get displayName {
    if (disease.isEmpty) return disease;
    return disease
        .split(' ')
        .map((word) => word.isEmpty ? word : word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }
}
