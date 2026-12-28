import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/disease_prediction.dart';
import '../models/symptom_catalog.dart';
import 'prediction_policy.dart';

class SymptomModelException implements Exception {
  SymptomModelException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UnsupportedSymptomException extends SymptomModelException {
  UnsupportedSymptomException(this.symptoms)
      : super(
          'These symptoms are not supported by the current model: '
          '${symptoms.join(', ')}',
        );

  final List<String> symptoms;
}

class SymptomAIService {
  SymptomAIService._();

  static final SymptomAIService _instance = SymptomAIService._();

  factory SymptomAIService() => _instance;

  Interpreter? _interpreter;
  List<String> _symptoms = [];
  List<String> _labels = [];
  Map<String, dynamic> _diseaseInfo = {};
  SymptomCatalog? _catalog;
  PredictionPolicy _policy = const PredictionPolicy();
  bool _initialized = false;
  String? _modelVersion;

  bool get isInitialized => _initialized;

  List<String> get symptoms => List.unmodifiable(_symptoms);

  SymptomCatalog? get catalog => _catalog;

  String? get modelVersion => _modelVersion;

  Future<void> initialize() async {
    if (_initialized) return;

    final catalogJson = await rootBundle.loadString(
      'assets/data/symptom_catalog.json',
    );
    _catalog = SymptomCatalog.fromJson(
      jsonDecode(catalogJson) as Map<String, dynamic>,
    );

    final symptomJson = await rootBundle.loadString('assets/data/symptoms.json');
    _symptoms = List<String>.from(jsonDecode(symptomJson));

    // Fail fast rather than silently activating the wrong feature.
    if (_catalog!.symptoms.length != _symptoms.length) {
      throw SymptomModelException(
        'Symptom catalog (${_catalog!.symptoms.length}) does not match the '
        'model feature schema (${_symptoms.length}).',
      );
    }
    for (var i = 0; i < _symptoms.length; i++) {
      if (_catalog!.symptoms[i].id != _symptoms[i]) {
        throw SymptomModelException(
          'Symptom order mismatch at index $i: catalog has '
          "'${_catalog!.symptoms[i].id}', model expects '${_symptoms[i]}'.",
        );
      }
    }

    final labelJson = await rootBundle.loadString('assets/data/labels.json');
    _labels = List<String>.from(jsonDecode(labelJson));

    final diseaseJson = await rootBundle.loadString(
      'assets/data/disease_info.json',
    );
    _diseaseInfo = jsonDecode(diseaseJson) as Map<String, dynamic>;

    try {
      final metadataJson = await rootBundle.loadString(
        'assets/data/model_metadata.json',
      );
      final metadata = jsonDecode(metadataJson) as Map<String, dynamic>;
      _modelVersion = metadata['modelVersion']?.toString();
      _policy = PredictionPolicy(
        temperature: (metadata['temperature'] as num?)?.toDouble() ?? 1.0,
        lowConfidenceThreshold:
            (metadata['lowConfidenceThreshold'] as num?)?.toDouble() ?? 0.40,
        minimumMargin:
            (metadata['minimumMargin'] as num?)?.toDouble() ?? 0.10,
      );
    } catch (_) {
      // Older installs may not have metadata; defaults are safe.
      _policy = const PredictionPolicy();
    }

    _interpreter = await Interpreter.fromAsset('assets/models/model.tflite');
    final inputShape = _interpreter!.getInputTensor(0).shape;
    final outputShape = _interpreter!.getOutputTensor(0).shape;
    if (inputShape.length != 2 ||
        inputShape[0] != 1 ||
        inputShape[1] != _symptoms.length) {
      throw SymptomModelException(
        'Unexpected model input shape $inputShape; expected [1, '
        '${_symptoms.length}].',
      );
    }
    if (outputShape.length != 2 || outputShape[1] != _labels.length) {
      throw SymptomModelException(
        'Unexpected model output shape $outputShape; expected [1, '
        '${_labels.length}].',
      );
    }

    _initialized = true;
  }

  ({List<double> vector, Set<String> canonicalIds}) _encode(
    List<String> selectedSymptoms,
  ) {
    final catalog = _catalog;
    if (catalog == null) {
      throw SymptomModelException('SymptomAIService is not initialized.');
    }
    final vector = List<double>.filled(_symptoms.length, 0);
    final unresolved = <String>[];
    final canonical = <String>{};

    for (final term in selectedSymptoms) {
      final entry = catalog.resolve(term);
      if (entry == null || !entry.supported) {
        unresolved.add(term);
        continue;
      }
      if (entry.index < 0 || entry.index >= vector.length) {
        throw SymptomModelException(
          "Symptom '${entry.id}' has an invalid feature index ${entry.index}.",
        );
      }
      vector[entry.index] = 1;
      canonical.add(entry.id);
    }

    if (unresolved.isNotEmpty) {
      throw UnsupportedSymptomException(unresolved);
    }
    return (vector: vector, canonicalIds: canonical);
  }

  Future<List<DiseasePrediction>> predictDiseases(
    List<String> selectedSymptoms,
  ) async {
    if (!_initialized || _interpreter == null) {
      throw SymptomModelException('SymptomAIService is not initialized.');
    }
    if (selectedSymptoms.isEmpty) {
      throw SymptomModelException('Select at least one symptom.');
    }

    final encoded = _encode(selectedSymptoms);
    if (encoded.canonicalIds.isEmpty) {
      throw SymptomModelException('Select at least one supported symptom.');
    }

    final input = [Float32List.fromList(encoded.vector)];
    final output = [List<double>.filled(_labels.length, 0)];
    _interpreter!.run(input, output);

    if (output.first.length != _labels.length) {
      throw SymptomModelException(
        'Model returned ${output.first.length} scores for '
        '${_labels.length} labels.',
      );
    }

    final candidates = _policy.decode(output.first, _labels, topK: 3);
    final lowConfidence = _policy.isLowConfidence(candidates);
    final urgent = PredictionPolicy.urgentGuidance(encoded.canonicalIds);
    final evidenceCount = encoded.canonicalIds.length;

    return candidates.map((candidate) {
      final disease = candidate.label.toLowerCase().trim();
      final info = _diseaseInfo[disease] ?? <String, dynamic>{};
      return DiseasePrediction(
        disease: disease,
        confidence: candidate.probability * 100,
        description: (info['description'] ?? '').toString(),
        diet: List<String>.from(info['diet'] ?? []),
        medications: List<String>.from(info['medications'] ?? []),
        precautions: List<String>.from(info['precautions'] ?? []),
        workout: List<String>.from(info['workout'] ?? []),
        lowConfidence: lowConfidence,
        urgentGuidance: urgent,
        evidenceCount: evidenceCount,
      );
    }).toList();
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _initialized = false;
  }
}
