
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/appointment.dart';
import '../models/doctor.dart';
import '../models/notification_model.dart';
import 'firestore_notification_service.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();

  // Book Appointment
  Future<void> bookAppointment(Appointment appointment) async {
    final existing = await _firestore
        .collection('appointments')
        .where('doctorId', isEqualTo: appointment.doctorId)
        .where('appointmentDate', isEqualTo: appointment.appointmentDate)
        .where('appointmentTime', isEqualTo: appointment.appointmentTime)
        .where('status', whereIn: ['Pending', 'Approved'])
        .get();

    if (existing.docs.isNotEmpty) {
      throw Exception(
        'This time slot is already booked. Please choose another time.',
      );
    }

    final data = appointment.toMap();
    data['createdAt'] = FieldValue.serverTimestamp();

    await _firestore.collection('appointments').add(data);

    await _notificationService.addNotification(
      AppNotification(
        userId: appointment.patientId,
        title: 'Appointment Booked',
        message:
            'Your appointment with Dr. ${appointment.doctorName} has been booked successfully.',
      ),
    );
  }

  // Approve Appointment
  Future<void> approveAppointment(
    String appointmentId,
    String patientId,
    String doctorName,
  ) async {
    await _firestore.collection('appointments').doc(appointmentId).update({
      'status': 'Approved',
      'doctorRemarks': '',
    });

    await _notificationService.addNotification(
      AppNotification(
        userId: patientId,
        title: 'Appointment Approved',
        message: 'Dr. $doctorName has approved your appointment.',
      ),
    );
  }

  // Reject Appointment
  Future<void> rejectAppointment(
    String appointmentId,
    String patientId,
    String doctorName,
    String remarks,
  ) async {
    await _firestore.collection('appointments').doc(appointmentId).update({
      'status': 'Rejected',
      'doctorRemarks': remarks,
    });

    await _notificationService.addNotification(
      AppNotification(
        userId: patientId,
        title: 'Appointment Rejected',
        message: 'Dr. $doctorName rejected your appointment.\nReason: $remarks',
      ),
    );
  }

  // Mark Appointment as Completed
  Future<void> completeAppointment(
    String appointmentId,
    String patientId,
    String doctorName,
  ) async {
    final appointmentRef =
        _firestore.collection('appointments').doc(appointmentId);

    // Only an approved appointment should be completed.
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(appointmentRef);

      if (!snapshot.exists) {
        throw Exception('Appointment not found.');
      }

      final data = snapshot.data() as Map<String, dynamic>;

      if (data['status'] != 'Approved') {
        throw Exception('Only approved appointments can be completed.');
      }

      transaction.update(appointmentRef, {
        'status': 'Completed',
        'completedAt': FieldValue.serverTimestamp(),
        'doctorRemarks': 'Consultation completed.',
      });
    });

    await _notificationService.addNotification(
      AppNotification(
        userId: patientId,
        title: 'Appointment Completed',
        message: 'Your consultation with Dr. $doctorName has been completed.',
      ),
    );
  }

  // Cancel Appointment
  Future<void> cancelAppointment(
    String appointmentId,
    String patientId,
  ) async {
    await _firestore.collection('appointments').doc(appointmentId).update({
      'status': 'Cancelled',
      'doctorRemarks': 'Cancelled by patient',
    });

    await _notificationService.addNotification(
      AppNotification(
        userId: patientId,
        title: 'Appointment Cancelled',
        message: 'Your appointment has been cancelled successfully.',
      ),
    );
  }

  // Submit Doctor Rating
  Future<void> submitRating({
    required String doctorId,
    required String patientId,
    required String appointmentId,
    required int rating,
    String review = '',
  }) async {
    if (rating < 1 || rating > 5) {
      throw Exception('Rating must be between 1 and 5.');
    }

    final appointmentRef =
        _firestore.collection('appointments').doc(appointmentId);
    final ratingRef =
        _firestore.collection('doctor_ratings').doc(appointmentId);

    final existingRating = await ratingRef.get();

    if (existingRating.exists) {
      throw Exception('You have already rated this appointment.');
    }

    final appointmentSnapshot = await appointmentRef.get();

    if (!appointmentSnapshot.exists) {
      throw Exception('Appointment not found.');
    }

    final appointmentData = appointmentSnapshot.data()!;

    if (appointmentData['doctorId'] != doctorId ||
        appointmentData['patientId'] != patientId) {
      throw Exception('Appointment details do not match.');
    }

    if (appointmentData['status'] != 'Completed') {
      throw Exception('Only completed appointments can be rated.');
    }

    await ratingRef.set({
      'doctorId': doctorId,
      'patientId': patientId,
      'appointmentId': appointmentId,
      'rating': rating,
      'review': review,
      'createdAt': FieldValue.serverTimestamp(),
    });

    final ratingsSnapshot = await _firestore
        .collection('doctor_ratings')
        .where('doctorId', isEqualTo: doctorId)
        .get();

    double total = 0;

    for (final doc in ratingsSnapshot.docs) {
      total += (doc['rating'] as num).toDouble();
    }

    final totalRatings = ratingsSnapshot.docs.length;
    final average = totalRatings == 0 ? 0.0 : total / totalRatings;

    await _firestore.collection('users').doc(doctorId).update({
      'rating': average,
      'totalRatings': totalRatings,
    });

    await appointmentRef.update({'isRated': true});
  }

  // Get Doctors
  Stream<List<Doctor>> getDoctors() {
    return _firestore
        .collection('users')
        .where('role', isEqualTo: 'doctor')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Doctor.fromMap(doc.data(), doc.id))
              .toList(),
        );
  }
}
