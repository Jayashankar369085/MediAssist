import 'package:flutter_test/flutter_test.dart';
import 'package:mediassist/models/reminder.dart';
import 'package:mediassist/services/notification_service.dart';
import 'package:mediassist/services/reminder_schedule.dart';
import 'package:mediassist/services/reminder_service.dart';

class FakeStore implements ReminderStore {
  final Map<String, ReminderRecord> records = {};
  int _nextId = 0;
  int _nextBase = 1000;
  int insertCalls = 0;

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
    insertCalls++;
    final record = ReminderRecord(
      id: 'reminder-${++_nextId}',
      medicineId: medicineId,
      medicineName: medicineName,
      slot: slot,
      hour: hour,
      minute: minute,
      startDate: startDate,
      endDate: endDate,
      notificationBaseId: _nextBase,
      timezone: timezone,
    );
    _nextBase += ReminderSchedulePlanner.idBlockSize;
    records[record.id] = record;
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
    records[reminder.id] = reminder.copyWith(
      notificationIds: notificationIds,
      status: status,
      lastError: error,
      timezone: timezone,
      hour: hour,
      minute: minute,
      startDate: startDate,
      endDate: endDate,
    );
  }

  @override
  Future<List<ReminderRecord>> list(String uid) async =>
      records.values.toList();

  @override
  Future<void> delete(String uid, String reminderId) async {
    records.remove(reminderId);
  }
}

class FakeGateway implements NotificationGateway {
  FakeGateway({required this.now});

  final DateTime now;
  final Set<int> pending = {};
  final List<List<int>> scheduledBatches = [];
  final List<int> cancelled = [];
  bool failScheduling = false;
  String timezone = 'Asia/Kolkata';
  int initCalls = 0;

  @override
  Future<NotificationInitResult> initialize({
    bool requestPermissions = true,
  }) async {
    initCalls++;
    return NotificationInitResult(
      initialized: true,
      notificationsEnabled: true,
      canScheduleExact: true,
      timezone: timezone,
    );
  }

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
  }) async {
    if (failScheduling) {
      throw NotificationSchedulingException('synthetic scheduling failure');
    }
    final entries = ReminderSchedulePlanner.plan(
      baseId: baseId,
      hour: hour,
      minute: minute,
      startDate: startDate,
      endDate: endDate,
      now: now,
      validateFirst: false,
    );
    final ids = entries.map((e) => e.id).toList();
    pending.addAll(ids);
    scheduledBatches.add(ids);
    return ScheduleOutcome(
      notificationIds: ids,
      usedExactAlarms: true,
    );
  }

  @override
  Future<void> cancel(Iterable<int> ids) async {
    for (final id in ids) {
      pending.remove(id);
      cancelled.add(id);
    }
  }

  @override
  Future<Set<int>> pendingIds() async => Set.of(pending);
}

void main() {
  final now = DateTime(2026, 10, 20, 8, 0);

  ReminderService buildService(FakeStore store, FakeGateway gateway) =>
      ReminderService(
        store: store,
        notifications: gateway,
        clock: () => now,
      );

  test('creating a reminder schedules every remaining day and persists ids',
      () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    final record = await service.createReminder(
      uid: 'u1',
      medicineId: 'm1',
      medicineName: 'Amoxicillin',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 24),
    );

    expect(record.status, 'scheduled');
    expect(record.notificationIds, hasLength(5));
    expect(gateway.scheduledBatches.single, hasLength(5));
    expect(store.records[record.id]!.notificationIds, record.notificationIds);
    expect(store.records[record.id]!.status, 'scheduled');
    expect(gateway.initCalls, 1);
  });

  test('scheduling failures are surfaced and marked failed', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now)..failScheduling = true;
    final service = buildService(store, gateway);

    await expectLater(
      service.createReminder(
        uid: 'u1',
        medicineId: 'm1',
        medicineName: 'Amoxicillin',
        slot: 'Morning',
        hour: 9,
        minute: 0,
        startDate: DateTime(2026, 10, 20),
        endDate: DateTime(2026, 10, 21),
      ),
      throwsA(isA<NotificationSchedulingException>()),
    );

    final record = store.records.values.single;
    expect(record.status, 'failed');
    expect(record.lastError, contains('synthetic scheduling failure'));
    expect(record.notificationIds, isEmpty);
  });

  test('invalid and past times are rejected before persistence', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    await expectLater(
      service.createReminder(
        uid: 'u1',
        medicineId: 'm1',
        medicineName: 'Amoxicillin',
        slot: 'Morning',
        hour: 7,
        minute: 0,
        startDate: DateTime(2026, 10, 18),
        endDate: DateTime(2026, 10, 19),
      ),
      throwsA(isA<ReminderScheduleException>()),
    );
    expect(store.insertCalls, 0);
    expect(gateway.scheduledBatches, isEmpty);
  });

  test('editing cancels old ids and replaces the schedule', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    final created = await service.createReminder(
      uid: 'u1',
      medicineId: 'm1',
      medicineName: 'Amoxicillin',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 21),
    );
    final oldIds = List<int>.from(created.notificationIds);

    final updated = await service.updateReminder(
      uid: 'u1',
      reminder: created,
      hour: 18,
      minute: 30,
    );

    expect(gateway.cancelled, containsAll(oldIds));
    expect(updated.hour, 18);
    expect(updated.minute, 30);
    // The same stable ids are re-used for the new time; the old alarms were
    // cancelled first, so editing replaces rather than duplicates the schedule.
    expect(updated.notificationIds, oldIds);
    expect(gateway.scheduledBatches.last, oldIds);
    expect(store.records[created.id]!.hour, 18);
    expect(store.records[created.id]!.minute, 30);
  });

  test('deleting cancels notifications before removing the document', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    final created = await service.createReminder(
      uid: 'u1',
      medicineId: 'm1',
      medicineName: 'Amoxicillin',
      slot: 'Night',
      hour: 21,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 21),
    );

    await service.deleteReminder(uid: 'u1', reminder: created);

    expect(gateway.pending, isEmpty);
    expect(store.records, isEmpty);
  });

  test('two reminders receive disjoint notification id blocks', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    final first = await service.createReminder(
      uid: 'u1',
      medicineId: 'm1',
      medicineName: 'A',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 22),
    );
    final second = await service.createReminder(
      uid: 'u1',
      medicineId: 'm2',
      medicineName: 'B',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 22),
    );

    expect(
      first.notificationBaseId + ReminderSchedulePlanner.idBlockSize,
      lessThanOrEqualTo(second.notificationBaseId),
    );
    expect(
      first.notificationIds.toSet().intersection(second.notificationIds.toSet()),
      isEmpty,
    );
  });

  test('resync skips complete schedules and restores missing alarms', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    final a = await service.createReminder(
      uid: 'u1',
      medicineId: 'm1',
      medicineName: 'A',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 22),
    );
    final b = await service.createReminder(
      uid: 'u1',
      medicineId: 'm2',
      medicineName: 'B',
      slot: 'Night',
      hour: 21,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 22),
    );

    gateway.pending.remove(b.notificationIds.first);
    final report = await service.rescheduleAll('u1');

    expect(report.skipped, 1);
    expect(report.rescheduled, 1);
    expect(report.failed, 0);
    expect(gateway.pending.contains(b.notificationIds.first), isTrue);
    expect(
      store.records[a.id]!.status,
      'scheduled',
    );
  });

  test('expired courses are cancelled and marked expired', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    final service = buildService(store, gateway);

    final created = await service.createReminder(
      uid: 'u1',
      medicineId: 'm1',
      medicineName: 'A',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 21),
    );

    final later = ReminderService(
      store: store,
      notifications: gateway,
      clock: () => DateTime(2026, 11, 1, 8, 0),
    );
    final report = await later.rescheduleAll('u1');

    expect(report.expired, 1);
    expect(store.records[created.id]!.status, 'expired');
    expect(gateway.pending, isEmpty);
  });

  test('legacy reminders are reported without being scheduled', () async {
    final store = FakeStore();
    final gateway = FakeGateway(now: now);
    store.records['legacy'] = ReminderRecord(
      id: 'legacy',
      medicineId: 'm1',
      medicineName: 'Old',
      slot: 'Morning',
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 21),
      notificationBaseId: 0,
      status: 'pending',
    );
    final service = buildService(store, gateway);

    final report = await service.rescheduleAll('u1');
    expect(report.legacy, 1);
    expect(gateway.scheduledBatches, isEmpty);
  });
}
