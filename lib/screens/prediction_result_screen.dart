
import 'package:flutter/material.dart';

import '../models/disease_prediction.dart';
import '../services/prediction_policy.dart';
import '../services/symptiq_service.dart';

class PredictionResultScreen extends StatelessWidget {
  const PredictionResultScreen({
    super.key,
    required this.predictions,
    this.symptiqAnalysis,
    this.symptiqError,
  });

  final List<DiseasePrediction> predictions;
  final SymptiqAnalysis? symptiqAnalysis;
  final String? symptiqError;

  @override
  Widget build(BuildContext context) {
    if (predictions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Prediction Result')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'The model did not return a result. Please try different '
              'symptoms or consult a healthcare professional.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final best = predictions.first;
    final modelAlternatives = predictions.skip(1).take(2).toList();
    final ai = symptiqAnalysis;

    return Scaffold(
      appBar: AppBar(title: const Text('Prediction Result')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (best.urgentGuidance.isNotEmpty) _urgentCard(best),
            if (best.lowConfidence) _uncertaintyCard(best),

            _leadingPredictionCard(best),
            const SizedBox(height: 20),

            if (ai != null && ai.summary.trim().isNotEmpty)
              _section('Summary', [ai.summary]),

            if ((ai?.description ?? best.description).trim().isNotEmpty)
              _section(
                'Description',
                [(ai?.description ?? best.description)],
              ),

            if (ai != null && ai.dietaryInformation.isNotEmpty)
              _section(
                'General dietary information',
                ai.dietaryInformation,
                footnote:
                    'General educational information, not personalised '
                    'dietary advice.',
              )
            else if (ai == null && best.diet.isNotEmpty)
              _section(
                'General dietary information',
                best.diet,
                footnote:
                    'General educational information, not personalised '
                    'dietary advice.',
              ),

            if ((ai?.precautions ?? best.precautions).isNotEmpty)
              _section(
                'General precautions',
                ai?.precautions ?? best.precautions,
              ),

            if (ai != null && ai.activitySuggestions.isNotEmpty)
              _section(
                'General activity suggestions',
                ai.activitySuggestions,
                footnote:
                    'Only do activity that is safe for you. Stop and seek '
                    'help if symptoms worsen.',
              )
            else if (ai == null && best.workout.isNotEmpty)
              _section(
                'General activity suggestions',
                best.workout,
                footnote:
                    'Only do activity that is safe for you. Stop and seek '
                    'help if symptoms worsen.',
              ),

            if (ai != null && ai.whenToSeekHelp.isNotEmpty)
              _section(
                'When to seek medical help',
                ai.whenToSeekHelp,
                warning: true,
              ),

            if (ai != null && ai.questionsToClarify.isNotEmpty)
              _section(
                'Questions to consider',
                ai.questionsToClarify,
              ),

            // Show API alternatives when available.
            // Otherwise fall back to the local model's ranked alternatives.
            if (ai != null && ai.otherPossibleDiseases.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Other possible diseases',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'These are possible explanations for reported symptoms, '
                'not confirmed diagnoses.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 8),
              ...ai.otherPossibleDiseases.map(
                (name) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.health_and_safety),
                    title: Text(name),
                  ),
                ),
              ),
            ] else if (modelAlternatives.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Other possible diseases',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'These are other possible explanations for your symptoms. '
                'They are not confirmed diagnoses.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 8),
              ...modelAlternatives.map(
                (prediction) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.health_and_safety),
                    title: Text(prediction.displayName),
                    subtitle: Text(
                      '${prediction.confidence.toStringAsFixed(1)}% confidence',
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),
            _disclaimerCard(ai?.disclaimer),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _urgentCard(DiseasePrediction best) {
    return Card(
      color: Colors.red.withValues(alpha: 0.18),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.red.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.emergency, color: Colors.redAccent, size: 26),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Urgent safety information',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...best.urgentGuidance.map(
              (message) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  message,
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
              ),
            ),
            const Text(
              'If you think you are in immediate danger, call your local '
              'emergency number now.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _uncertaintyCard(DiseasePrediction best) {
    return Card(
      color: Colors.orange.withValues(alpha: 0.14),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.orange.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.help_outline, color: Colors.orange, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Low-confidence result. The top possibilities are close '
                'together${best.evidenceCount < 3 ? ' and only '
                    '${best.evidenceCount} symptom'
                    '${best.evidenceCount == 1 ? ' was' : 's were'} provided' : ''}. '
                'This ranking should not be treated as a diagnosis; consider '
                'adding other symptoms or seeing a clinician.',
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _leadingPredictionCard(DiseasePrediction best) {
    return Card(
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.medical_services,
              size: 60,
              color: Colors.blue,
            ),
            const SizedBox(height: 12),
            Text(
              best.lowConfidence
                  ? 'Possible condition (uncertain)'
                  : 'Most likely condition',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              best.displayName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: (best.confidence / 100).clamp(0.0, 1.0),
              minHeight: 10,
              borderRadius: BorderRadius.circular(20),
            ),
            const SizedBox(height: 8),
            Text(
              '${best.confidence.toStringAsFixed(1)}% confidence',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'This is an estimate from your symptoms, not a diagnosis.',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(
    String title,
    List<String> items, {
    String? footnote,
    bool warning = false,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        elevation: 3,
        color: warning
            ? Colors.orange.withValues(alpha: 0.08)
            : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (warning) ...[
                    const Icon(Icons.warning_amber, color: Colors.orange),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(),
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '• ',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Expanded(
                        child: Text(
                          item,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (footnote != null) ...[
                const SizedBox(height: 8),
                Text(
                  footnote,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: Colors.grey,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _disclaimerCard(String? apiDisclaimer) {
    final disclaimer = apiDisclaimer?.trim().isNotEmpty == true
        ? apiDisclaimer!
        : PredictionPolicy.medicalDisclaimer;

    return Card(
      color: const Color.fromARGB(255, 122, 24, 16),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Colors.orange),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.orange,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '$disclaimer\n\n'
                'This tool cannot diagnose medical conditions. '
                'Seek advice from a qualified healthcare professional '
                'for medical concerns.',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
