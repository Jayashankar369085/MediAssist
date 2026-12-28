import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';

class SymptiqAnalysis {
  const SymptiqAnalysis({
    required this.summary,
    required this.description,
    required this.dietaryInformation,
    required this.precautions,
    required this.activitySuggestions,
    required this.otherPossibleDiseases,
    required this.whenToSeekHelp,
    required this.questionsToClarify,
    required this.disclaimer,
  });

  final String summary;
  final String description;
  final List<String> dietaryInformation;
  final List<String> precautions;
  final List<String> activitySuggestions;
  final List<String> otherPossibleDiseases;
  final List<String> whenToSeekHelp;
  final List<String> questionsToClarify;
  final String disclaimer;

  factory SymptiqAnalysis.fromJson(Map<String, dynamic> json) {
    List<String> readList(String key) {
      final value = json[key];
      if (value is! List || !value.every((item) => item is String)) {
        throw FormatException('Invalid Symptiq response field: $key');
      }
      return value.cast<String>();
    }

    String readString(String key) {
      final value = json[key];
      if (value is! String) {
        throw FormatException('Invalid Symptiq response field: $key');
      }
      return value;
    }

    return SymptiqAnalysis(
      summary: readString('summary'),
      description: readString('description'),
      dietaryInformation: readList('dietary_information'),
      precautions: readList('precautions'),
      activitySuggestions: readList('activity_suggestions'),
      otherPossibleDiseases: readList('other_possible_diseases'),
      whenToSeekHelp: readList('when_to_seek_help'),
      questionsToClarify: readList('questions_to_clarify'),
      disclaimer: '',
    );
  }
}

class SymptiqService {
  SymptiqService._();

  static final SymptiqService instance = SymptiqService._();

  static const String _baseUrl = ApiConfig.symptiqBaseUrl;

  final http.Client _client = http.Client();

  /// Ask the server for extra symptom information. Retries once on a
  /// temporary failure so a single bad response does not lose the result.
  ///
  /// [predictions] are the local model's top suggestions; they are passed
  /// as context only.
  Future<SymptiqAnalysis> analyzeSymptoms(
    List<String> symptoms, {
    List<String> predictions = const [],
  }) async {
    SymptiqException? lastError;

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _request(symptoms, predictions);
      } on SymptiqException catch (error) {
        lastError = error;
        if (!error.retryable || attempt == 1) rethrow;
        await Future.delayed(const Duration(milliseconds: 700));
      }
    }

    throw lastError ??
        const SymptiqException(
          'Symptiq could not complete the analysis. Please try again.',
        );
  }

  Future<SymptiqAnalysis> _request(
    List<String> symptoms,
    List<String> predictions,
  ) async {
    final uri = Uri.parse('$_baseUrl/symptoms/analyze');

    try {
      final response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'symptoms': symptoms,
              'predictions': predictions,
            }),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode != 200) {
        String message =
            'Symptiq request failed (${response.statusCode}).';

        try {
          final body = jsonDecode(response.body);
          if (body is Map && body['detail'] is String) {
            message = body['detail'] as String;
          }
        } catch (_) {
          // Keep the default error message.
        }

        throw SymptiqException(
          message,
          retryable: response.statusCode >= 500,
        );
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic> ||
          decoded['success'] != true ||
          decoded['analysis'] is! Map<String, dynamic>) {
        throw const SymptiqException(
          'The Symptiq server returned an unexpected response.',
          retryable: true,
        );
      }

      final analysis = SymptiqAnalysis.fromJson(
        decoded['analysis'] as Map<String, dynamic>,
      );

      return SymptiqAnalysis(
        summary: analysis.summary,
        description: analysis.description,
        dietaryInformation: analysis.dietaryInformation,
        precautions: analysis.precautions,
        activitySuggestions: analysis.activitySuggestions,
        otherPossibleDiseases: analysis.otherPossibleDiseases,
        whenToSeekHelp: analysis.whenToSeekHelp,
        questionsToClarify: analysis.questionsToClarify,
        disclaimer: decoded['disclaimer'] is String
            ? decoded['disclaimer'] as String
            : 'AI-generated information is not a diagnosis.',
      );
    } on SymptiqException {
      rethrow;
    } on FormatException {
      throw const SymptiqException(
        'Symptiq returned invalid data. Please try again.',
        retryable: true,
      );
    } on TimeoutException {
      throw const SymptiqException(
        'Symptiq took too long to answer. Please try again.',
        retryable: true,
      );
    } on http.ClientException {
      throw const SymptiqException(
        'Could not connect to Symptiq. Check your internet connection.',
        retryable: true,
      );
    } catch (error) {
      if (error is SymptiqException) rethrow;

      throw const SymptiqException(
        'Symptiq could not complete the analysis. Please try again.',
        retryable: true,
      );
    }
  }

  void dispose() {
    _client.close();
  }
}

class SymptiqException implements Exception {
  const SymptiqException(this.message, {this.retryable = false});

  final String message;
  final bool retryable;

  @override
  String toString() => message;
}
