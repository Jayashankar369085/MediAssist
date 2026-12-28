import 'package:cloud_firestore/cloud_firestore.dart';

class MedicineService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> saveMedicine({
    required String uid,
    required String medicine,
    required String dosage,
    required String frequency,
    required String duration,
    String instructions = '',
  }) async {
    final now = DateTime.now();

    final parts = duration.trim().split(RegExp(r"\s+"));
    final number = int.tryParse(parts.isEmpty ? '' : parts.first) ?? 0;
    final unit = parts.length > 1
        ? parts.sublist(1).join(" ").toLowerCase()
        : "days";

    DateTime endDate = now;

    if (number > 0) {
      if (unit.contains("day")) {
        endDate = now.add(Duration(days: number));
      } else if (unit.contains("week")) {
        endDate = now.add(Duration(days: number * 7));
      } else if (unit.contains("month")) {
        endDate = DateTime(now.year, now.month + number, now.day);
      }
    }

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('medicines')
        .add({
      'medicine': medicine,
      'dosage': dosage,
      'frequency': frequency,
      'duration': duration,
      'instructions': instructions,
      'startDate': Timestamp.fromDate(now),
      'endDate': Timestamp.fromDate(endDate),
      'createdAt': Timestamp.now(),
    });
  }

  /// Delete one medicine document from the user's list.
  Future<void> deleteMedicine({
    required String uid,
    required String medicineId,
  }) async {
    await _firestore
        .collection('users')
        .doc(uid)
        .collection('medicines')
        .doc(medicineId)
        .delete();
  }
}
