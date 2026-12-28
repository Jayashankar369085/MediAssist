import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_config.dart';

/// Result of one prescription scan.
class OCRResult {
  OCRResult({
    required this.medicines,
    required this.rawLines,
  });

  /// Structured medicines returned by the parser.
  final List<Map<String, dynamic>> medicines;

  /// Raw OCR text lines. Shown in the UI so the user can verify a scan.
  final List<String> rawLines;
}

class OCRException implements Exception {
  OCRException(this.message);

  final String message;

  @override
  String toString() => message;
}

class OCRService {
  static const String baseUrl = ApiConfig.ocrBaseUrl;

  static const Duration _timeout = Duration(seconds: 120);

  /// Upload an image and return both structured medicines and raw OCR text.
  Future<OCRResult> analyzePrescription(File image) async {
    if (!image.existsSync()) {
      throw OCRException('The selected image is missing. Please pick it again.');
    }

    try {
      final request = http.MultipartRequest(
        "POST",
        Uri.parse("$baseUrl/prescription/extract"),
      );

      request.files.add(
        await http.MultipartFile.fromPath(
          "file",
          image.path,
        ),
      );

      final streamed = await request.send().timeout(_timeout);
      final body = await streamed.stream.bytesToString().timeout(_timeout);

      if (streamed.statusCode != 200) {
        throw OCRException(_errorMessage(streamed.statusCode, body));
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw OCRException('The prescription service returned an invalid answer.');
      }

      final medicines = <Map<String, dynamic>>[];
      final nested = decoded["medicines"];
      final rawMedicines = nested is Map ? nested["medicines"] : null;

      if (rawMedicines is List) {
        for (final item in rawMedicines) {
          if (item is Map) {
            medicines.add(Map<String, dynamic>.from(item));
          }
        }
      }

      final rawLines = <String>[];
      final lines = decoded["lines"];
      if (lines is List) {
        for (final line in lines) {
          if (line is String) rawLines.add(line);
        }
      }

      return OCRResult(medicines: medicines, rawLines: rawLines);
    } on OCRException {
      rethrow;
    } on TimeoutException {
      throw OCRException(
        'The server took too long to answer. Please try again with a smaller photo.',
      );
    } on SocketException {
      throw OCRException(
        'Could not reach the prescription service. Check your internet connection.',
      );
    } on http.ClientException {
      throw OCRException(
        'Could not reach the prescription service. Check your internet connection.',
      );
    } on FormatException {
      throw OCRException('The prescription service returned invalid data.');
    } catch (error) {
      if (error is OCRException) rethrow;
      throw OCRException('Prescription analysis failed. Please try again.');
    }
  }

  /// Kept for older callers: returns only the list of medicines.
  Future<List<dynamic>> extractPrescription(File image) async {
    final result = await analyzePrescription(image);
    return result.medicines;
  }

  String _errorMessage(int statusCode, String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded["detail"] is String) {
        return decoded["detail"] as String;
      }
    } catch (_) {
      // Use the generic message below.
    }

    if (statusCode == 413) {
      return 'The image is too large. Please use a smaller photo.';
    }
    if (statusCode == 400) {
      return 'The file is not a valid image. Please pick a JPG or PNG photo.';
    }
    return 'Prescription analysis failed ($statusCode). Please try again.';
  }
}
