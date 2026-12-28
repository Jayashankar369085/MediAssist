import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> features;
  late List<String> labels;
  late Map<String, dynamic> catalog;
  late Map<String, dynamic> metadata;
  late Map<String, dynamic> diseaseInfo;

  setUpAll(() {
    features = List<String>.from(
      jsonDecode(File('assets/data/symptoms.json').readAsStringSync()),
    );
    labels = List<String>.from(
      jsonDecode(File('assets/data/labels.json').readAsStringSync()),
    );
    catalog = jsonDecode(
      File('assets/data/symptom_catalog.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    metadata = jsonDecode(
      File('assets/data/model_metadata.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    diseaseInfo = jsonDecode(
      File('assets/data/disease_info.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('model and catalog feature counts agree with the asset lists', () {
    expect(features, hasLength(230));
    expect(labels, hasLength(100));
    expect(catalog['featureCount'], 230);
    expect(metadata['featureCount'], 230);
    expect(metadata['classCount'], labels.length);
    expect((catalog['symptoms'] as List), hasLength(features.length));
  });

  test('catalog order is exactly the model feature order', () {
    final entries = catalog['symptoms'] as List;
    for (var i = 0; i < features.length; i++) {
      final entry = entries[i] as Map<String, dynamic>;
      expect(entry['id'], features[i]);
      expect(entry['index'], i);
    }
  });

  test('every model label has a knowledge-base entry', () {
    for (final label in labels) {
      expect(
        diseaseInfo.containsKey(label),
        isTrue,
        reason: 'missing disease_info for "$label"',
      );
      final info = diseaseInfo[label] as Map<String, dynamic>;
      expect(info['description'], isA<String>());
      for (final key in ['diet', 'medications', 'precautions', 'workout']) {
        expect(info[key], isA<List>());
      }
    }
  });

  test('shipped TFLite artifact exists and is non-trivial', () {
    final model = File('assets/models/model.tflite');
    expect(model.existsSync(), isTrue);
    expect(model.lengthSync(), greaterThan(10000));
  });

  test('calibration parameters are sane', () {
    final temperature = (metadata['temperature'] as num).toDouble();
    expect(temperature, greaterThan(0.1));
    expect(temperature, lessThan(10));
    expect(
      (metadata['lowConfidenceThreshold'] as num).toDouble(),
      inInclusiveRange(0.1, 0.9),
    );
    expect(
      (metadata['minimumMargin'] as num).toDouble(),
      inInclusiveRange(0.0, 0.9),
    );
  });
}
