/// One symptom entry from `assets/data/symptom_catalog.json`.
class SymptomEntry {
  const SymptomEntry({
    required this.id,
    required this.label,
    required this.category,
    required this.index,
    this.aliases = const [],
    this.searchTerms = const [],
    this.supported = true,
    this.reason,
  });

  /// Canonical training-CSV feature name. This is what the model consumes.
  final String id;
  final String label;
  final String category;
  final int index;
  final List<String> aliases;
  final List<String> searchTerms;
  final bool supported;
  final String? reason;

  String get searchableText => [
        label,
        id,
        category,
        ...aliases,
        ...searchTerms,
      ].join(' ').toLowerCase();

  factory SymptomEntry.fromJson(Map<String, dynamic> json) {
    return SymptomEntry(
      id: (json['id'] ?? json['feature'] ?? '').toString(),
      label: (json['label'] ?? json['id'] ?? '').toString(),
      category: (json['category'] ?? 'Other').toString(),
      index: (json['index'] as num?)?.toInt() ?? -1,
      aliases: (json['aliases'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      searchTerms:
          (json['searchTerms'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
      supported: json['supported'] as bool? ?? true,
      reason: json['reason'] as String?,
    );
  }
}

/// Normalise a symptom label the same way the Python encoder does.
String normalizeSymptomTerm(String term) {
  return term
      .trim()
      .toLowerCase()
      .replaceAll('_', ' ')
      .replaceAll('-', ' ')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class SymptomCatalog {
  SymptomCatalog({
    required this.schemaVersion,
    required this.featureCount,
    required this.categories,
    required this.symptoms,
    required this.unsupported,
    this.datasetSha256 = '',
  });

  final int schemaVersion;
  final int featureCount;
  final List<String> categories;
  final List<SymptomEntry> symptoms;
  final List<SymptomEntry> unsupported;
  final String datasetSha256;

  late final Map<String, SymptomEntry> _byId = {
    for (final entry in symptoms) entry.id: entry,
  };

  late final Map<String, SymptomEntry> _byAlias = {
    for (final entry in symptoms)
      for (final alias in entry.aliases)
        normalizeSymptomTerm(alias): entry,
  };

  SymptomEntry? resolve(String term) {
    final direct = _byId[term];
    if (direct != null) return direct;
    final normalised = normalizeSymptomTerm(term);
    final alias = _byAlias[normalised];
    if (alias != null) return alias;
    for (final entry in symptoms) {
      if (normalizeSymptomTerm(entry.label) == normalised) return entry;
    }
    return null;
  }

  List<SymptomEntry> search(
    String query, {
    String category = 'All',
    Set<String> excludeIds = const {},
  }) {
    final normalised = normalizeSymptomTerm(query);
    final tokens = normalised.split(' ').where((t) => t.isNotEmpty).toList();
    return symptoms.where((entry) {
      if (excludeIds.contains(entry.id)) return false;
      if (category != 'All' && entry.category != category) return false;
      if (tokens.isEmpty) return true;
      final haystack = entry.searchableText;
      return tokens.every(haystack.contains);
    }).toList();
  }

  List<SymptomEntry> searchUnsupported(String query) {
    final normalised = normalizeSymptomTerm(query);
    if (normalised.isEmpty) return const [];
    return unsupported.where((entry) {
      return entry.label.toLowerCase().contains(normalised) ||
          entry.id.contains(normalised.replaceAll(' ', '_'));
    }).toList();
  }

  List<SymptomEntry> byCategory(String category) {
    if (category == 'All') return List.unmodifiable(symptoms);
    return symptoms.where((entry) => entry.category == category).toList();
  }

  factory SymptomCatalog.fromJson(Map<String, dynamic> json) {
    final symptoms = (json['symptoms'] as List? ?? [])
        .map((e) => SymptomEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    symptoms.sort((a, b) => a.index.compareTo(b.index));
    return SymptomCatalog(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      featureCount: (json['featureCount'] as num?)?.toInt() ?? symptoms.length,
      categories: (json['categories'] as List? ?? [])
          .map((e) => e.toString())
          .toList(),
      symptoms: symptoms,
      unsupported: (json['unsupported'] as List? ?? [])
          .map((e) => SymptomEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      datasetSha256: (json['datasetSha256'] ?? '').toString(),
    );
  }
}
