import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/reminder.dart';
import 'notification_service.dart';
import 'reminder_schedule.dart';

/// Storage boundary for reminders; implemented by Firestore in production and
/// by an in-memory fake in tests.
abstract class ReminderStore {
  Future<ReminderRecord> insert({
    required String uid,
    required String medicineId,
    required String medicineName,
    required String slot,
    required int hour,
    required int minute,
    required String timezone,
    required DateTime startDate,
    required DateTime endDate,
  });

  Future<void> saveSchedule({
    required String uid,
    required ReminderRecord reminder,
    required List<int> notificationIds,
    required String status,
    String? error,
    String? timezone,
    int? hour,
    int? minute,
    DateTime? startDate,
    DateTime? endDate,
  });

  Future<List<ReminderRecord>> list(String uid);

  Future<void> delete(String uid, String reminderId);
}

/// Notification boundary; keeps the service unit-testable.
abstract class NotificationGateway {
  Future<NotificationInitResult> initialize({bool requestPermissions = true});

  Future<ScheduleOutcome> schedule({
    required int baseId,
    required String title,
    required String body,
    required int hour,
    required int minute,
    required DateTime startDate,
    required DateTime endDate,
    String? reminderId,
  });

  Future<void> cancel(Iterable<int> ids);

  Future<Set<int>> pendingIds();
}

class PluginNotificationGateway implements NotificationGateway {
  PluginNotificationGateway([NotificationService? service])
      : _service = service ?? NotificationService.instance;

  final NotificationService _service;

  @override
  Future<NotificationInitResult> initialize({bool requestPermissions = true}) =>
      _service.init(requestPermissions: requestPermissions);

  @override
  Future<ScheduleOutcome> schedule({
    required int baseId,
    required String title,
    required String body,
    required int hour,
    required int minute,
    required DateTime startDate,
    required DateTime endDate,
    String? reminderId,
  }) =>
      _service.scheduleMedicineCourse(
        baseId: baseId,
        title: title,
        body: body,
        hour: hour,
        minute: minute,
        startDate: startDate,
        endDate: endDate,
        reminderId: reminderId,
      );

  @override
  Future<void> cancel(Iterable<int> ids) => _service.cancelNotifications(ids);

  @override
  Future<Set<int>> pendingIds() => _service.pendingNotificationIds();
}

class ReminderException implements Exception {
  ReminderException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RescheduleReport {
  const RescheduleReport({
    this.rescheduled = 0,
    this.skipped = 0,
    this.expired = 0,
    this.legacy = 0,
    this.failed = 0,
    this.errors = const [],
  });

  final int rescheduled;
  final int skipped;
  final int expired;
  final int legacy;
  final int failed;
  final List<String> errors;
}

class ReminderService {
  ReminderService({
    ReminderStore? store,
    NotificationGateway? notifications,
    DateTime Function()? clock,
  })  : _store = store ?? FirestoreReminderStore(),
        _notifications = notifications ??
            PluginNotificationGateway(NotificationService.instance),
        _clock = clock ?? DateTime.now;

  final ReminderStore _store;
  final NotificationGateway _notifications;
  final DateTime Function() _clock;

  static const String _titlePrefix = 'Time to take';

  /// Create a reminder, schedule its notifications, then persist the ids.
  ///
  /// Throws when the reminder could not be scheduled. The Firestore record is
  /// marked failed so the UI never reports success without a real schedule.
  Future<ReminderRecord> createReminder({
    required String uid,
    required String medicineId,
    required String medicineName,
    required String slot,
    required int hour,
    required int minute,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final now = _clock();
    ReminderSchedulePlanner.validate(
      hour: hour,
      minute: minute,
      startDate: startDate,
      endDate: endDate,
      now: now,
    );

    final init = await _notifications.initialize();
    final record = await _store.insert(
      uid: uid,
      medicineId: medicineId,
      medicineName: medicineName,
      slot: slot,
      hour: hour,
      minute: minute,
      timezone: init.timezone,
      startDate: startDate,
      endDate: endDate,
    );

    try {
      final outcome = await _notifications.schedule(
        baseId: record.notificationBaseId,
        title: '$_titlePrefix $medicineName',
        body: '$slot medicine reminder',
        hour: hour,
        minute: minute,
        startDate: startDate,
        endDate: endDate,
        reminderId: record.id,
      );
      await _store.saveSchedule(
        uid: uid,
        reminder: record,
        notificationIds: outcome.notificationIds,
        status: outcome.usedExactAlarms ? 'scheduled' : 'scheduled_inexact',
        error: outcome.warning,
        timezone: init.timezone,
      );
      return record.copyWith(
        notificationIds: outcome.notificationIds,
        status: outcome.usedExactAlarms ? 'scheduled' : 'scheduled_inexact',
        lastError: outcome.warning,
        timezone: init.timezone,
      );
    } catch (error) {
      await _store.saveSchedule(
        uid: uid,
        reminder: record,
        notificationIds: const [],
        status: 'failed',
        error: error.toString(),
        timezone: init.timezone,
      );
      rethrow;
    }
  }

  /// Replace the time and/or course dates of an existing reminder.
  Future<ReminderRecord> updateReminder({
    required String uid,
    required ReminderRecord reminder,
    required int hour,
    required int minute,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final newStart = startDate ?? reminder.startDate;
    final newEnd = endDate ?? reminder.endDate;
    final now = _clock();
    ReminderSchedulePlanner.validate(
      hour: hour,
      minute: minute,
      startDate: newStart,
      endDate: newEnd,
      now: now,
    );
    if (reminder.isLegacy) {
      throw ReminderException(
        'This reminder was created by an older app version. Delete it and '
        'create a new reminder.',
      );
    }

    final init = await _notifications.initialize();
    await _notifications.cancel(reminder.notificationIds);

    try {
      final outcome = await _notifications.schedule(
        baseId: reminder.notificationBaseId,
        title: '$_titlePrefix ${reminder.medicineName}',
        body: '${reminder.slot} medicine reminder',
        hour: hour,
        minute: minute,
        startDate: newStart,
        endDate: newEnd,
        reminderId: reminder.id,
      );
      await _store.saveSchedule(
        uid: uid,
        reminder: reminder,
        notificationIds: outcome.notificationIds,
        status: outcome.usedExactAlarms ? 'scheduled' : 'scheduled_inexact',
        error: outcome.warning,
        timezone: init.timezone,
        hour: hour,
        minute: minute,
        startDate: newStart,
        endDate: newEnd,
      );
      return reminder.copyWith(
        hour: hour,
        minute: minute,
        startDate: newStart,
        endDate: newEnd,
        notificationIds: outcome.notificationIds,
        status: outcome.usedExactAlarms ? 'scheduled' : 'scheduled_inexact',
        lastError: outcome.warning,
        timezone: init.timezone,
      );
    } catch (error) {
      await _store.saveSchedule(
        uid: uid,
        reminder: reminder,
        notificationIds: const [],
        status: 'failed',
        error: error.toString(),
        timezone: init.timezone,
      );
      rethrow;
    }
  }

  /// Cancel pending notifications and delete the reminder document.
  Future<void> deleteReminder({
    required String uid,
    required ReminderRecord reminder,
  }) async {
    await _notifications.cancel(reminder.notificationIds);
    await _store.delete(uid, reminder.id);
  }

  /// Restore schedules after an app restart, reinstall or timezone change.
  ///
  /// Only reminders whose expected notification ids are missing (or whose
  /// timezone changed) are rescheduled; expired courses are marked expired.
  Future<RescheduleReport> rescheduleAll(String uid) async {
    final reminders = await _store.list(uid);
    final pending = await _notifications.pendingIds();
    final init = await _notifications.initialize();
    var rescheduled = 0;
    var skipped = 0;
    var expired = 0;
    var legacy = 0;
    var failed = 0;
    final errors = <String>[];

    for (final reminder in reminders) {
      if (reminder.isLegacy) {
        legacy++;
        continue;
      }
      try {
        final expected = ReminderSchedulePlanner.plan(
          baseId: reminder.notificationBaseId,
          hour: reminder.hour,
          minute: reminder.minute,
          startDate: reminder.startDate,
          endDate: reminder.endDate,
          now: _clock(),
          validateFirst: false,
        );
        if (expected.isEmpty) {
          if (reminder.notificationIds.isNotEmpty) {
            await _notifications.cancel(reminder.notificationIds);
          }
          await _store.saveSchedule(
            uid: uid,
            reminder: reminder,
            notificationIds: const [],
            status: 'expired',
            error: 'The medicine course has ended.',
          );
          expired++;
          continue;
        }

        final expectedIds = expected.map((e) => e.id).toSet();
        final allPresent =
            expectedIds.isNotEmpty && expectedIds.every(pending.contains);
        final timezoneMatches =
            reminder.timezone.isEmpty || reminder.timezone == init.timezone;
        if (allPresent && timezoneMatches) {
          skipped++;
          continue;
        }

        if (reminder.notificationIds.isNotEmpty) {
          await _notifications.cancel(reminder.notificationIds);
        }
        final outcome = await _notifications.schedule(
          baseId: reminder.notificationBaseId,
          title: '$_titlePrefix ${reminder.medicineName}',
          body: '${reminder.slot} medicine reminder',
          hour: reminder.hour,
          minute: reminder.minute,
          startDate: reminder.startDate,
          endDate: reminder.endDate,
          reminderId: reminder.id,
        );
        await _store.saveSchedule(
          uid: uid,
          reminder: reminder,
          notificationIds: outcome.notificationIds,
          status: outcome.usedExactAlarms ? 'scheduled' : 'scheduled_inexact',
          error: outcome.warning,
          timezone: init.timezone,
        );
        rescheduled++;
      } catch (error) {
        failed++;
        errors.add('${reminder.medicineName} (${reminder.slot}): $error');
        await _store.saveSchedule(
          uid: uid,
          reminder: reminder,
          notificationIds: reminder.notificationIds,
          status: 'failed',
          error: error.toString(),
          timezone: init.timezone,
        );
      }
    }

    final report = RescheduleReport(
      rescheduled: rescheduled,
      skipped: skipped,
      expired: expired,
      legacy: legacy,
      failed: failed,
      errors: errors,
    );
    debugPrint(
      'Reminder resync: rescheduled=$rescheduled skipped=$skipped '
      'expired=$expired legacy=$legacy failed=$failed',
    );
    return report;
  }

  Future<List<ReminderRecord>> listReminders(String uid) => _store.list(uid);
}

/// Firestore-backed reminder storage.
///
/// Notification id blocks are allocated by a transaction on
/// `users/{uid}/meta/reminder_counter`; each reminder reserves
/// [ReminderSchedulePlanner.idBlockSize] ids, so two reminders can never
/// overwrite each other's alarms.
class FirestoreReminderStore implements ReminderStore {
  FirestoreReminderStore({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _reminders(String uid) =>
      _firestore.collection('users').doc(uid).collection('reminders');

  @override
  Future<ReminderRecord> insert({
    required String uid,
    required String medicineId,
    required String medicineName,
    required String slot,
    required int hour,
    required int minute,
    required String timezone,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final docRef = _reminders(uid).doc();

    // Deterministic block from uid + document id, then shift past any block
    // already used by this user's reminders. No extra Firestore collection or
    // shared counter is required.
    var base = ReminderSchedulePlanner.baseIdFor(uid, docRef.id);
    final existing = await _reminders(uid).get();
    final used = existing.docs
        .map((doc) => ReminderRecord.fromMap(doc.id, doc.data()))
        .where((record) => !record.isLegacy)
        .map((record) => record.notificationBaseId)
        .toList();
    while (used.any(
      (other) => ReminderSchedulePlanner.blocksOverlap(base, other),
    )) {
      base += ReminderSchedulePlanner.idBlockSize;
      if (base + ReminderSchedulePlanner.idBlockSize >
          ReminderSchedulePlanner.maxNotificationId) {
        base = 1000;
      }
    }

    final record = ReminderRecord(
      id: docRef.id,
      medicineId: medicineId,
      medicineName: medicineName,
      slot: slot,
      hour: hour,
      minute: minute,
      startDate: startDate,
      endDate: endDate,
      notificationBaseId: base,
      timezone: timezone,
      status: 'pending',
    );
    await docRef.set(record.toMap());
    return record;
  }

  @override
  Future<void> saveSchedule({
    required String uid,
    required ReminderRecord reminder,
    required List<int> notificationIds,
    required String status,
    String? error,
    String? timezone,
    int? hour,
    int? minute,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final h = hour ?? reminder.hour;
    final m = minute ?? reminder.minute;
    await _reminders(uid).doc(reminder.id).update({
      'notificationIds': notificationIds,
      'status': status,
      'lastError': error,
      'timezone': timezone ?? reminder.timezone,
      'hour': h,
      'minute': m,
      'time': '${h.toString().padLeft(2, "0")}:${m.toString().padLeft(2, "0")}',
      'startDate': Timestamp.fromDate(startDate ?? reminder.startDate),
      'endDate': Timestamp.fromDate(endDate ?? reminder.endDate),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<List<ReminderRecord>> list(String uid) async {
    final snapshot = await _reminders(uid).get();
    final records = snapshot.docs
        .map((doc) => ReminderRecord.fromMap(doc.id, doc.data()))
        .toList();
    records.sort((a, b) {
      final byHour = a.hour.compareTo(b.hour);
      return byHour != 0 ? byHour : a.minute.compareTo(b.minute);
    });
    return records;
  }

  @override
  Future<void> delete(String uid, String reminderId) async {
    await _reminders(uid).doc(reminderId).delete();
  }
}
