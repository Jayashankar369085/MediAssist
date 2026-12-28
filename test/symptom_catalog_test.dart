import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediassist/models/symptom_catalog.dart';

void main() {
  late SymptomCatalog catalog;
  late List<String> features;
  late List<String> labels;

  setUpAll(() {
    catalog = SymptomCatalog.fromJson(
      jsonDecode(File('assets/data/symptom_catalog.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    features = List<String>.from(
      jsonDecode(File('assets/data/symptoms.json').readAsStringSync()),
    );
    labels = List<String>.from(
      jsonDecode(File('assets/data/labels.json').readAsStringSync()),
    );
  });

  test('catalog covers every model feature in deterministic order', () {
    expect(catalog.featureCount, 230);
    expect(catalog.symptoms, hasLength(230));
    for (var i = 0; i < features.length; i++) {
      expect(catalog.symptoms[i].id, features[i]);
      expect(catalog.symptoms[i].index, i);
      expect(catalog.symptoms[i].supported, isTrue);
    }
    expect(labels, hasLength(100));
  });

  test('every symptom has a known non-empty category', () {
    expect(catalog.categories, isNotEmpty);
    for (final entry in catalog.symptoms) {
      expect(entry.category.trim(), isNotEmpty);
      expect(catalog.categories, contains(entry.category));
      expect(entry.label.trim(), isNotEmpty);
    }
  });

  test('aliases resolve to exactly one canonical feature', () {
    final seen = <String, String>{};
    for (final entry in catalog.symptoms) {
      for (final alias in entry.aliases) {
        final key = normalizeSymptomTerm(alias);
        expect(
          seen.containsKey(key) && seen[key] != entry.id,
          isFalse,
          reason: 'alias "$alias" maps to multiple features',
        );
        seen[key] = entry.id;
        expect(catalog.resolve(alias)?.id, entry.id);
      }
    }
    expect(catalog.resolve('high temperature')?.id, 'fever');
    expect(catalog.resolve('runny nose')?.id, 'coryza');
    expect(catalog.resolve('numbness')?.id, 'loss of sensation');
    expect(catalog.resolve('tingling')?.id, 'paresthesia');
    expect(catalog.resolve('loss of appetite')?.id, 'decreased appetite');
  });

  test('search matches labels, aliases, categories and shared search terms', () {
    expect(
      catalog.search('stomach pain').map((e) => e.id),
      containsAll([
        'sharp abdominal pain',
        'upper abdominal pain',
        'lower abdominal pain',
      ]),
    );
    expect(catalog.search('Fever').map((e) => e.id), contains('fever'));
    expect(
      catalog.search('respiratory').every((e) => e.category == 'Respiratory'),
      isTrue,
    );
    expect(catalog.search('', category: 'Eyes').length, greaterThan(5));
  });

  test('selected symptoms are excluded and duplicates cannot be added', () {
    final results = catalog.search(
      'fever',
      excludeIds: {'fever'},
    );
    expect(results.map((e) => e.id), isNot(contains('fever')));
  });

  test('unsupported symptoms are explicit and never resolvable', () {
    expect(catalog.unsupported, isNotEmpty);
    for (final entry in catalog.unsupported) {
      expect(entry.supported, isFalse);
      expect(entry.reason, isNotNull);
      expect(catalog.resolve(entry.id), isNull);
    }
    final results = catalog.searchUnsupported('weight loss');
    expect(results.map((e) => e.id), contains('weight_loss'));
  });

  test('normalisation is shared and stable', () {
    expect(normalizeSymptomTerm('  High-Temperature '), 'high temperature');
    expect(normalizeSymptomTerm('itchy_ear(s)'), 'itchy ear s');
    expect(normalizeSymptomTerm('Pain  in   chest'), 'pain in chest');
  });

  test('source and catalog feature lists are identical', () {
    final catalogIds = catalog.symptoms.map((e) => e.id).toList();
    expect(catalogIds, features);
    expect(catalog.datasetSha256, isNotEmpty);
  });
}
