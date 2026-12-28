/// Single place for backend addresses.
class ApiConfig {
  ApiConfig._();

  /// Prescription OCR service (mediassist_backend on Railway).
  static const String ocrBaseUrl =
      "https://mediassistbackend-production-5118109d.up.railway.app";

  /// Symptom information service (symptiq on Railway).
  static const String symptiqBaseUrl =
      "https://web-production-ae38416b.up.railway.app";
}
