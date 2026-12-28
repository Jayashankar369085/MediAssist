
import 'package:flutter/material.dart';

import '../models/symptom_catalog.dart';
import '../services/prediction_policy.dart';
import '../services/symptom_ai_service.dart';
import '../services/symptiq_service.dart';
import 'prediction_result_screen.dart';

class SymptomScreen extends StatefulWidget {
  const SymptomScreen({super.key});

  @override
  State<SymptomScreen> createState() => _SymptomScreenState();
}

class _SymptomScreenState extends State<SymptomScreen> {
  final SymptomAIService _ai = SymptomAIService();
  final TextEditingController _searchController = TextEditingController();

  SymptomCatalog? _catalog;
  final Set<String> _selectedIds = {};
  String _query = '';
  String _category = 'All';
  bool _loading = true;
  bool _analyzing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await _ai.initialize();
      if (!mounted) return;

      setState(() {
        _catalog = _ai.catalog;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _addSymptom(SymptomEntry entry) {
    if (!entry.supported) {
      _showUnsupported(entry);
      return;
    }

    if (_selectedIds.contains(entry.id)) return;

    setState(() {
      _selectedIds.add(entry.id);
      _query = '';
      _searchController.clear();
    });
  }

  void _removeSymptom(String id) {
    setState(() => _selectedIds.remove(id));
  }

  void _showUnsupported(SymptomEntry entry) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(entry.label),
        content: Text(
          '${entry.reason ?? 'This symptom is not part of the model.'}\n\n'
          'It is shown so you know it was not silently ignored.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _analyze() async {
    if (_selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one symptom.')),
      );
      return;
    }

    setState(() => _analyzing = true);

    try {
      // The local TFLite model remains the source of the leading prediction.
      final predictions = await _ai.predictDiseases(_selectedIds.toList());

      if (!mounted) return;

      final catalog = _catalog;
      if (catalog == null) {
        throw Exception('Symptom catalog is not available.');
      }

      // Send human-readable symptom labels to the remote API.
      final symptomLabels = _selectedIds.map((id) {
        return catalog.resolve(id)?.label ?? id;
      }).toList();

      // Pass the local model's top suggestions as context for the server.
      final topPredictions =
          predictions.map((prediction) => prediction.displayName).toList();

      SymptiqAnalysis? analysis;
      String? analysisError;

      try {
        analysis = await SymptiqService.instance.analyzeSymptoms(
          symptomLabels,
          predictions: topPredictions,
        );
      } catch (error) {
        // The local result remains available if the remote API fails.
        analysisError = error.toString();
      }

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PredictionResultScreen(
            predictions: predictions,
            symptiqAnalysis: analysis,
            symptiqError: analysisError,
          ),
        ),
      );
    } on UnsupportedSymptomException catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not analyse symptoms: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _analyzing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Symptom Analysis')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search symptoms (e.g. stomach pain, rash)…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (_selectedIds.isNotEmpty) _buildSelectedChips(),
            if (!_loading && _error == null) _buildCategoryBar(),
            Expanded(child: _buildBody()),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedChips() {
    final catalog = _catalog;
    if (catalog == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_selectedIds.length} selected',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _selectedIds.map((id) {
              final entry = catalog.resolve(id);

              return InputChip(
                label: Text(entry?.label ?? id),
                onDeleted: () => _removeSymptom(id),
                deleteIcon: const Icon(Icons.close, size: 18),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBar() {
    final catalog = _catalog!;
    final categories = ['All', ...catalog.categories];

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];

          return ChoiceChip(
            label: Text(category),
            selected: _category == category,
            onSelected: (_) => setState(() => _category = category),
          );
        },
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 42,
                color: Colors.orange,
              ),
              const SizedBox(height: 12),
              const Text(
                'The symptom model could not be loaded.',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: _initialize,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final catalog = _catalog!;

    final matches = catalog.search(
      _query,
      category: _category,
      excludeIds: _selectedIds,
    );

    final unsupported = _query.trim().isEmpty
        ? const <SymptomEntry>[]
        : catalog
            .searchUnsupported(_query)
            .where((entry) =>
                _category == 'All' || entry.category == _category)
            .toList();

    final rows = <Widget>[];

    if (matches.isEmpty && unsupported.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Icon(Icons.search_off, size: 40),
              const SizedBox(height: 8),
              Text(
                _selectedIds.isEmpty
                    ? 'No symptoms match "$_query".'
                    : 'No more symptoms match "$_query" in this category.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    } else if (_query.trim().isEmpty && _category == 'All') {
      for (final category in catalog.categories) {
        final entries =
            matches.where((entry) => entry.category == category).toList();

        if (entries.isEmpty) continue;

        rows.add(_sectionHeader(category, entries.length));
        rows.addAll(entries.map(_buildSymptomTile));
      }
    } else {
      if (_query.trim().isNotEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text(
              '${matches.length} matching symptom'
              '${matches.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
        );
      }

      rows.addAll(matches.map(_buildSymptomTile));
    }

    if (unsupported.isNotEmpty) {
      rows.add(
        _sectionHeader('Not supported by this model', unsupported.length),
      );
      rows.addAll(unsupported.map(_buildUnsupportedTile));
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: rows.length,
      itemBuilder: (context, index) => rows[index],
    );
  }

  Widget _sectionHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            '$count',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildSymptomTile(SymptomEntry entry) {
    return ListTile(
      dense: true,
      leading: const Icon(Icons.add_circle_outline, size: 20),
      title: Text(entry.label),
      subtitle: Text(
        entry.category,
        style: const TextStyle(fontSize: 11),
      ),
      onTap: () => _addSymptom(entry),
    );
  }

  Widget _buildUnsupportedTile(SymptomEntry entry) {
    return ListTile(
      dense: true,
      leading: const Icon(Icons.lock_outline, size: 20),
      title: Text(
        entry.label,
        style: TextStyle(color: Colors.grey),
      ),
      subtitle: Text(
        'Not used by the model — tap to learn why',
        style: TextStyle(
          fontSize: 11,
          color: Colors.grey,
        ),
      ),
      onTap: () => _showUnsupported(entry),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            PredictionPolicy.medicalDisclaimer,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.35,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _analyzing ? null : _analyze,
              icon: _analyzing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.psychology),
              label: Text(
                _analyzing ? 'Analysing…' : 'Analyse Symptoms',
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
