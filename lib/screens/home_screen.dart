import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'doctor_list_screen.dart';
import 'my_medicines_screen.dart';
import 'prescription_screen.dart';
import 'reminder_screen.dart';
import 'symptom_screen.dart';
import 'emergency_medical_id_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool loading = true;

  String userName = "";

  String nextMedicine = "You're all caught up!";

  String nextTime = "No medicines scheduled.";

  String reminderSummary = "No reminders scheduled";

  @override
  void initState() {
    super.initState();
    loadDashboard();
  }

  String getGreeting() {
    final hour = DateTime.now().hour;

    if (hour < 12) {
      return "Good Morning";
    }

    if (hour < 17) {
      return "Good Afternoon";
    }

    if (hour < 21) {
      return "Good Evening";
    }

    return "Good Night";
  }

  /// Read hour and minute from structured fields first, then from the
  /// legacy time text ("HH:mm" or "h:mm AM/PM").
  (int, int)? _parseTime(Map<String, dynamic> data) {
    final hourValue = data["hour"];
    final minuteValue = data["minute"];

    if (hourValue is num && minuteValue is num) {
      final hour = hourValue.toInt();
      final minute = minuteValue.toInt();
      if (hour >= 0 && hour < 24 && minute >= 0 && minute < 60) {
        return (hour, minute);
      }
    }

    final timeString = (data["time"] ?? "").toString().trim();
    final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(timeString);
    if (match == null) return null;

    var hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return null;

    final upper = timeString.toUpperCase();
    if (upper.contains("PM") && hour < 12) hour += 12;
    if (upper.contains("AM") && hour == 12) hour = 0;

    if (hour < 0 || hour >= 24 || minute < 0 || minute >= 60) return null;
    return (hour, minute);
  }

  String _dayLabel(DateTime when, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(when.year, when.month, when.day);
    final difference = day.difference(today).inDays;

    if (difference == 0) return "Today";
    if (difference == 1) return "Tomorrow";
    return "${when.day}/${when.month}";
  }

  Future<void> loadDashboard() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      //-----------------------------------------
      // USER NAME
      //-----------------------------------------

      final userDoc = await _firestore
          .collection("users")
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data();
        if (data != null) {
          userName =
              "${data["firstName"] ?? ""} ${data["lastName"] ?? ""}".trim();
          if (userName.isEmpty) {
            userName = "User";
          }
        }
      }

      //-----------------------------------------
      // REMINDERS
      //-----------------------------------------

      final reminderSnapshot = await _firestore
          .collection("users")
          .doc(user.uid)
          .collection("reminders")
          .get();

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      Map<String, dynamic>? nextReminder;
      DateTime? nextReminderTime;
      String nextSlot = "";
      int todayCount = 0;

      for (final doc in reminderSnapshot.docs) {
        final data = doc.data();

        if ((data["status"] ?? "").toString() == "expired") continue;

        final parsed = _parseTime(data);
        if (parsed == null) continue;

        final hour = parsed.$1;
        final minute = parsed.$2;

        final startValue = data["startDate"];
        final endValue = data["endDate"];
        final start = startValue is Timestamp ? startValue.toDate() : null;
        final end = endValue is Timestamp ? endValue.toDate() : null;

        // First occurrence that respects the course start date.
        var occurrence = DateTime(now.year, now.month, now.day, hour, minute);
        if (start != null) {
          final startDay = DateTime(start.year, start.month, start.day);
          if (occurrence.isBefore(startDay)) {
            occurrence = DateTime(
              startDay.year,
              startDay.month,
              startDay.day,
              hour,
              minute,
            );
          }
        }

        // If the time has passed today, use the next day.
        if (!occurrence.isAfter(now)) {
          occurrence = DateTime(
            occurrence.year,
            occurrence.month,
            occurrence.day + 1,
            hour,
            minute,
          );
        }

        // Skip reminders whose course has ended.
        if (end != null) {
          final endDay = DateTime(end.year, end.month, end.day);
          final occurrenceDay =
              DateTime(occurrence.year, occurrence.month, occurrence.day);
          if (occurrenceDay.isAfter(endDay)) continue;
        }

        if (occurrence.year == today.year &&
            occurrence.month == today.month &&
            occurrence.day == today.day) {
          todayCount++;
        }

        if (nextReminderTime == null ||
            occurrence.isBefore(nextReminderTime)) {
          nextReminderTime = occurrence;
          nextReminder = data;
          nextSlot = (data["slot"] ?? "").toString();
        }
      }

      if (nextReminder != null && nextReminderTime != null) {
        final time = TimeOfDay(
          hour: nextReminderTime.hour,
          minute: nextReminderTime.minute,
        );
        final formatted = mounted ? time.format(context) : nextReminderTime.toString();

        nextMedicine = (nextReminder["medicineName"] ?? "Medicine").toString();
        nextTime =
            "${_dayLabel(nextReminderTime, now)} • $nextSlot • $formatted";

        if (todayCount > 0) {
          reminderSummary = todayCount == 1
              ? "1 reminder scheduled today"
              : "$todayCount reminders scheduled today";
        } else {
          reminderSummary = "Next reminder: $nextTime";
        }
      } else {
        nextMedicine = "You're all caught up!";
        nextTime = "No medicines scheduled.";
        reminderSummary = "No reminders scheduled 🎉";
      }
    } catch (e) {
      debugPrint(e.toString());
    }

    if (mounted) {
      setState(() {
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          "MediAssist",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Text(
              getGreeting(),
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.7),
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 5),
            loading
                ? const SizedBox(height: 44)
                : Text(
                    "$userName 👋",
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
            const SizedBox(height: 10),
            Text(
              "Ready to take care of your health today?",
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 25),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3B82F6), Color(0xFF06B6D4)],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.favorite, color: Colors.white),
                      SizedBox(width: 10),
                      Text(
                        "Health Overview",
                        style: TextStyle(color: Colors.white70, fontSize: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    loading ? "Loading..." : nextMedicine,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    loading ? "" : nextTime,
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            loading ? "Loading..." : reminderSummary,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Text(
              "Quick Access",
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
            const SizedBox(height: 18),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
              childAspectRatio: 1,
              children: [
                _dashboardCard(
                  context,
                  "Prescription\nAnalysis",
                  Icons.description,
                  Colors.blue,
                  const PrescriptionScreen(),
                ),
                _dashboardCard(
                  context,
                  "Medication\nReminder",
                  Icons.medication,
                  Colors.green,
                  const ReminderScreen(),
                ),
                _dashboardCard(
                  context,
                  "Symptom\nAnalysis",
                  Icons.health_and_safety,
                  Colors.orange,
                  const SymptomScreen(),
                ),
                _dashboardCard(
                  context,
                  "Doctor\nAppointment",
                  Icons.local_hospital,
                  Colors.red,
                  DoctorListScreen(),
                ),
                _dashboardCard(
                  context,
                  "My\nMedicines",
                  Icons.medication_liquid,
                  Colors.purple,
                  const MyMedicinesScreen(),
                ),
                _dashboardCard(
                  context,
                  "Emergency SOS\n& Medical ID",
                  Icons.emergency,
                  Colors.redAccent,
                  const EmergencyMedicalIdScreen(),
                ),
              ],
            ),
            const SizedBox(height: 25),
          ],
        ),
      ),
    );
  }

  Widget _dashboardCard(
    BuildContext context,
    String title,
    IconData icon,
    Color color,
    Widget screen,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      splashColor: Colors.white24,
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => screen),
        );
        if (mounted) {
          loadDashboard();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 34,
              backgroundColor: Colors.white24,
              child: Icon(icon, color: Colors.white, size: 38),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
