import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/reminder.dart';
import '../services/notification_service.dart';
import '../services/reminder_schedule.dart';
import '../services/reminder_service.dart';
import 'main_navigation_screen.dart';

class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});

  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen> {
  final ReminderService _reminderService = ReminderService();

  NotificationInitResult? _notificationState;
  List<ReminderRecord> _reminders = [];
  bool _remindersLoading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prepareNotifications();
    _loadReminders();
  }

  Future<void> _prepareNotifications() async {
    try {
      final result = await NotificationService.instance.init();
      if (!mounted) return;
      setState(() => _notificationState = result);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _notificationState = null,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Notifications are unavailable: $error')),
      );
    }
  }

  Future<void> _loadReminders() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _remindersLoading = false);
      return;
    }
    try {
      final records = await _reminderService.listReminders(user.uid);
      if (!mounted) return;
      setState(() {
        _reminders = records;
        _remindersLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _remindersLoading = false);
      debugPrint('Could not load reminders: $error');
    }
  }

  Future<void> _openSettings() async {
    try {
      final result = await NotificationService.instance.requestPermissions();
      if (!mounted) return;
      setState(() => _notificationState = result);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not request permission: $error')),
      );
    }
  }

  Future<void> _setReminder({
    required String medicineId,
    required String medicineName,
    required String slot,
    required DateTime startDate,
    required DateTime endDate,
    ReminderRecord? existing,
  }) async {
    final initialTime = existing != null
        ? TimeOfDay(hour: existing.hour, minute: existing.minute)
        : TimeOfDay.now();

    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Choose a $slot reminder time',
    );
    if (picked == null) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('You need to be signed in to set a reminder.', isError: true);
      return;
    }

    // Validate before touching Firestore so impossible courses are rejected
    // with a clear message.
    
try {
  debugPrint(
    'VALIDATING: $medicineName | '
    'start=$startDate | end=$endDate | '
    'picked=${picked.hour}:${picked.minute} | '
    'now=${DateTime.now()}',
  );

  ReminderSchedulePlanner.validate(
    hour: picked.hour,
    minute: picked.minute,
    startDate: startDate,
    endDate: endDate,
    now: DateTime.now(),
  );
} on ReminderScheduleException catch (error) {
  _showMessage(error.message, isError: true);
  return;
}


    setState(() => _busy = true);
    try {
      final ReminderRecord saved;
      if (existing == null) {
        saved = await _reminderService.createReminder(
          uid: user.uid,
          medicineId: medicineId,
          medicineName: medicineName,
          slot: slot,
          hour: picked.hour,
          minute: picked.minute,
          startDate: startDate,
          endDate: endDate,
        );
      } else {
        saved = await _reminderService.updateReminder(
          uid: user.uid,
          reminder: existing,
          hour: picked.hour,
          minute: picked.minute,
          startDate: startDate,
          endDate: endDate,
        );
      }
      if (!mounted) return;
      await _loadReminders();
      if (!mounted) return;
      final timeLabel = MaterialLocalizations.of(context).formatTimeOfDay(picked);
      final warning = saved.lastError;
      _showMessage(
        warning == null
            ? '$slot reminder set for $timeLabel.'
            : '$slot reminder set for $timeLabel. $warning',
        isError: false,
      );
    } on NotificationSchedulingException catch (error) {
      if (!mounted) return;
      _showMessage('Could not schedule: ${error.message}', isError: true);
    } on ReminderException catch (error) {
      if (!mounted) return;
      _showMessage(error.message, isError: true);
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not save the reminder: $error', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editReminder(ReminderRecord reminder) async {
    if (reminder.isLegacy) {
      _showMessage(
        'This reminder predates scheduled alarms. Delete it and set it again.',
        isError: true,
      );
      return;
    }
    await _setReminder(
      medicineId: reminder.medicineId,
      medicineName: reminder.medicineName,
      slot: reminder.slot,
      startDate: reminder.startDate,
      endDate: reminder.endDate,
      existing: reminder,
    );
  }

  Future<void> _deleteReminder(ReminderRecord reminder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete reminder?'),
        content: Text(
          '${reminder.slot} reminder for ${reminder.medicineName} will be '
          'cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      await _reminderService.deleteReminder(uid: user.uid, reminder: reminder);
      if (!mounted) return;
      await _loadReminders();
      if (!mounted) return;
      _showMessage('Reminder deleted.', isError: false);
    } on NotificationSchedulingException catch (error) {
      if (!mounted) return;
      _showMessage(
        'The reminder was not deleted because its alarm could not be '
        'cancelled: ${error.message}',
        isError: true,
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not delete the reminder: $error', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String text, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
  }

  /// Start/end dates of a prescribed course, with a safe fallback for
  /// documents created by older app versions.
  (DateTime, DateTime) _courseFor(DocumentSnapshot medicine) {
    final data = medicine.data() as Map<String, dynamic>? ?? {};
    final start = (data['startDate'] as Timestamp?)?.toDate() ?? DateTime.now();
    
    final end = (data['endDate'] as Timestamp?)?.toDate() ??
        start.add(const Duration(days: 7));

    debugPrint(
      'MEDICINE COURSE: ${data['medicine']} | '
      'startDate=${data['startDate']} | '
      'endDate=${data['endDate']} | '
      'now=${DateTime.now()}',
    );

    return (DateTime(start.year, start.month, start.day), end);

  }

  List<int> _frequencySlots(String frequency) {
    final parts = frequency.split('-');
    if (parts.length != 3) return const [1, 1, 1];
    return parts
        .map((value) => int.tryParse(value.trim()) ?? 0)
        .toList(growable: false);
  }

  List<ReminderRecord> _remindersFor(String medicineId, String slot) {
    return _reminders
        .where((r) => r.medicineId == medicineId && r.slot == slot)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to manage reminders.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Medication Reminders'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadReminders,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_notificationState != null)
              _buildPermissionCard(_notificationState!),
            const SizedBox(height: 8),
            Text(
              'Reminders are scheduled on this device. Keep notifications '
              'allowed and do not force-stop MediAssist if you rely on them.',
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.7),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .collection('medicines')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Text(
                    'Could not load medicines: ${snapshot.error}',
                    style: const TextStyle(color: Colors.redAccent),
                  );
                }
                final medicines = snapshot.data?.docs ?? [];
                if (medicines.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No medicines available. Add a medicine from a '
                        'prescription or the My Medicines screen first.',
                      ),
                    ),
                  );
                }
                return Column(
                  children: medicines
                      .map((medicine) => _buildMedicineCard(medicine))
                      .toList(),
                );
              },
            ),
            if (_remindersLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 55,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.home),
              label: const Text('Finish Setup & Go Home'),
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MainNavigationScreen(),
                        ),
                        (route) => false,
                      );
                    },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionCard(NotificationInitResult result) {
    final needsAttention =
        !result.notificationsEnabled || !result.canScheduleExact;
    if (!needsAttention) {
      return Card(
        color: Colors.green.withValues(alpha: 0.12),
        child: ListTile(
          leading: const Icon(Icons.notifications_active, color: Colors.green),
          title: const Text('Reminders are ready'),
          subtitle: Text(
            'Exact alarms allowed · timezone ${result.timezone}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      );
    }
    return Card(
      color: Colors.orange.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Reminders need permission',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [
                if (!result.notificationsEnabled)
                  'Notifications are turned off for MediAssist.',
                if (!result.canScheduleExact)
                  'Exact alarms are not allowed, so reminders may arrive a few '
                      'minutes late.',
                ...result.warnings,
              ].toSet().join(' '),
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: _openSettings,
                child: const Text('Review permissions'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMedicineCard(DocumentSnapshot medicine) {
    final data = medicine.data() as Map<String, dynamic>? ?? {};
    final medicineId = medicine.id;
    final medicineName = (data['medicine'] ?? 'Medicine').toString();
    final frequency = (data['frequency'] ?? '1-1-1').toString();
    final slots = _frequencySlots(frequency);
    final course = _courseFor(medicine);
    final slotNames = ['Morning', 'Afternoon', 'Night'];
    final slotIcons = [Icons.wb_sunny, Icons.sunny, Icons.nightlight];

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              medicineName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text('Frequency: $frequency'),
            const SizedBox(height: 12),
            for (var i = 0; i < 3; i++)
              if (slots[i] != 0)
                _buildSlotRow(
                  medicineId: medicineId,
                  medicineName: medicineName,
                  slot: slotNames[i],
                  icon: slotIcons[i],
                  startDate: course.$1,
                  endDate: course.$2,
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotRow({
    required String medicineId,
    required String medicineName,
    required String slot,
    required IconData icon,
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final existing = _remindersFor(medicineId, slot);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(slot)),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _setReminder(
                          medicineId: medicineId,
                          medicineName: medicineName,
                          slot: slot,
                          startDate: startDate,
                          endDate: endDate,
                        ),
                child: Text(existing.isEmpty ? 'Set time' : 'Add another'),
              ),
            ],
          ),
          if (existing.isNotEmpty)
            ...existing.map(
              (reminder) => Container(
                margin: const EdgeInsets.only(left: 28, bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${reminder.timeLabel} · ${_statusLabel(reminder.status)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (reminder.status == 'failed' &&
                              reminder.lastError != null)
                            Text(
                              reminder.lastError!,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.redAccent,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Change time',
                      icon: const Icon(Icons.edit, size: 20),
                      onPressed:
                          _busy ? null : () => _editReminder(reminder),
                    ),
                    IconButton(
                      tooltip: 'Delete reminder',
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed:
                          _busy ? null : () => _deleteReminder(reminder),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'scheduled':
        return 'scheduled';
      case 'scheduled_inexact':
        return 'scheduled (may be delayed)';
      case 'failed':
        return 'not scheduled';
      case 'expired':
        return 'course ended';
      default:
        return status;
    }
  }
}
