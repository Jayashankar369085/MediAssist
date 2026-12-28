import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/medicine_service.dart';
import '../services/reminder_service.dart';

class MyMedicinesScreen extends StatelessWidget {
  const MyMedicinesScreen({super.key});

  Future<void> _deleteMedicine(
    BuildContext context,
    String uid,
    DocumentSnapshot medicine,
  ) async {
    final data = medicine.data() as Map<String, dynamic>? ?? {};
    final name = (data['medicine'] ?? 'this medicine').toString();
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete medicine?'),
        content: Text(
          '"$name" will be removed from your medicines. Any reminders for '
          'it will also be cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // Cancel device alarms and delete reminder records first, so a deleted
      // medicine never leaves a reminder behind.
      final reminderService = ReminderService();
      final reminders = await reminderService.listReminders(uid);
      for (final reminder
          in reminders.where((r) => r.medicineId == medicine.id)) {
        await reminderService.deleteReminder(uid: uid, reminder: reminder);
      }

      await MedicineService().deleteMedicine(
        uid: uid,
        medicineId: medicine.id,
      );

      messenger.showSnackBar(
        SnackBar(content: Text('"$name" deleted.')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not delete "$name": $error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text("My Medicines"),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('medicines')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Could not load medicines. Please try again.'),
              ),
            );
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                "No medicines added yet",
                style: TextStyle(fontSize: 18),
              ),
            );
          }

          final medicines = snapshot.data!.docs;

          return ListView.builder(
            itemCount: medicines.length,
            itemBuilder: (context, index) {
              final medicine = medicines[index];
              final data = medicine.data() as Map<String, dynamic>? ?? {};
              final instructions = (data['instructions'] ?? '').toString();

              return Card(
                margin: const EdgeInsets.all(10),
                child: ListTile(
                  leading: const Icon(
                    Icons.medication,
                    color: Colors.blue,
                  ),
                  title: Text(
                    (data['medicine'] ?? 'Medicine').toString(),
                  ),
                  subtitle: Text(
                    "${data['dosage']} | ${data['frequency']} | ${data['duration']}"
                    "${instructions.isEmpty ? '' : '\n$instructions'}",
                  ),
                  isThreeLine: instructions.isNotEmpty,
                  trailing: IconButton(
                    tooltip: 'Delete medicine',
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _deleteMedicine(context, uid, medicine),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
