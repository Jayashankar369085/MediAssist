import 'package:flutter_test/flutter_test.dart';
import 'package:mediassist/services/reminder_schedule.dart';

void main() {
  final now = DateTime(2026, 10, 20, 8, 0);

  test('plans one notification per remaining day with stable ids', () {
    final entries = ReminderSchedulePlanner.plan(
      baseId: 1000,
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 24),
      now: now,
    );

    expect(entries, hasLength(5));
    expect(entries.first.id, 1000);
    expect(entries.last.id, 1004);
    expect(entries.first.dateTime, DateTime(2026, 10, 20, 9, 0));
    expect(entries.last.dateTime, DateTime(2026, 10, 24, 9, 0));
    expect(entries.map((e) => e.dayIndex), [0, 1, 2, 3, 4]);
    // No repeating calendar component is used by the scheduler, so ids and
    // dates are one-to-one.
    expect(entries.map((e) => e.id).toSet(), hasLength(5));
  });

  test('skips today when the chosen time has already passed', () {
    final entries = ReminderSchedulePlanner.plan(
      baseId: 2000,
      hour: 7,
      minute: 30,
      startDate: DateTime(2026, 10, 18),
      endDate: DateTime(2026, 10, 21),
      now: now,
    );

    expect(entries.map((e) => e.dateTime), [
      DateTime(2026, 10, 21, 7, 30),
    ]);
    // Day index is relative to the original course start, not the first
    // remaining day, so ids stay stable when re-scheduling.
    expect(entries.single.id, 2003);
  });

  test('a course starting tomorrow does not schedule today', () {
    final entries = ReminderSchedulePlanner.plan(
      baseId: 3000,
      hour: 8,
      minute: 5,
      startDate: DateTime(2026, 10, 21),
      endDate: DateTime(2026, 10, 22),
      now: now,
    );
    expect(entries.map((e) => e.dateTime), [
      DateTime(2026, 10, 21, 8, 5),
      DateTime(2026, 10, 22, 8, 5),
    ]);
  });

  test('same-day course at a future time schedules once', () {
    final entries = ReminderSchedulePlanner.plan(
      baseId: 4000,
      hour: 8,
      minute: 1,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 20),
      now: now,
    );
    expect(entries, hasLength(1));
    expect(entries.single.dateTime, DateTime(2026, 10, 20, 8, 1));
  });

  test('rejects invalid hours, minutes and inverted courses', () {
    expect(
      () => ReminderSchedulePlanner.validate(
        hour: 24,
        minute: 0,
        startDate: DateTime(2026, 10, 20),
        endDate: DateTime(2026, 10, 21),
        now: now,
      ),
      throwsA(isA<ReminderScheduleException>()),
    );
    expect(
      () => ReminderSchedulePlanner.validate(
        hour: 10,
        minute: 60,
        startDate: DateTime(2026, 10, 20),
        endDate: DateTime(2026, 10, 21),
        now: now,
      ),
      throwsA(isA<ReminderScheduleException>()),
    );
    expect(
      () => ReminderSchedulePlanner.validate(
        hour: 10,
        minute: 0,
        startDate: DateTime(2026, 10, 22),
        endDate: DateTime(2026, 10, 21),
        now: now,
      ),
      throwsA(
        isA<ReminderScheduleException>().having(
          (e) => e.message,
          'message',
          contains('end date'),
        ),
      ),
    );
  });

  test('rejects a course whose last time has passed', () {
    expect(
      () => ReminderSchedulePlanner.validate(
        hour: 7,
        minute: 0,
        startDate: DateTime(2026, 10, 18),
        endDate: DateTime(2026, 10, 19),
        now: now,
      ),
      throwsA(isA<ReminderScheduleException>()),
    );
  });

  test('rejects courses longer than the id block', () {
    expect(
      () => ReminderSchedulePlanner.validate(
        hour: 10,
        minute: 0,
        startDate: DateTime(2026, 10, 20),
        endDate: DateTime(2026, 10, 20).add(
          const Duration(days: ReminderSchedulePlanner.maxCourseDays),
        ),
        now: now,
      ),
      throwsA(isA<ReminderScheduleException>()),
    );
  });

  test('two reminders use disjoint id blocks', () {
    final first = ReminderSchedulePlanner.plan(
      baseId: 1000,
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 22),
      now: now,
    );
    final secondBase = 1000 + ReminderSchedulePlanner.idBlockSize;
    final second = ReminderSchedulePlanner.plan(
      baseId: secondBase,
      hour: 9,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 22),
      now: now,
    );
    final ids = {...first.map((e) => e.id), ...second.map((e) => e.id)};
    expect(ids, hasLength(first.length + second.length));
  });

  test('full 400-day course fits inside one id block', () {
    final entries = ReminderSchedulePlanner.plan(
      baseId: 5000,
      hour: 12,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2027, 11, 23),
      now: now,
    );
    expect(entries.length, lessThanOrEqualTo(ReminderSchedulePlanner.maxCourseDays));
    expect(entries.last.id, lessThan(5000 + ReminderSchedulePlanner.idBlockSize));
  });

  test('notification base ids are deterministic, aligned and disjoint', () {
    final bases = <int>[];
    for (var i = 0; i < 200; i++) {
      final base = ReminderSchedulePlanner.baseIdFor('user-1', 'doc-$i');
      expect(base, greaterThanOrEqualTo(1000));
      expect(
        base + ReminderSchedulePlanner.idBlockSize,
        lessThanOrEqualTo(ReminderSchedulePlanner.maxNotificationId),
      );
      expect(base % ReminderSchedulePlanner.idBlockSize, 0);
      for (final other in bases) {
        expect(
          ReminderSchedulePlanner.blocksOverlap(base, other),
          isFalse,
          reason: 'base $base overlaps $other',
        );
      }
      bases.add(base);
    }

    expect(
      ReminderSchedulePlanner.baseIdFor('user-1', 'doc-1'),
      ReminderSchedulePlanner.baseIdFor('user-1', 'doc-1'),
    );
    expect(
      ReminderSchedulePlanner.baseIdFor('user-1', 'doc-1'),
      isNot(ReminderSchedulePlanner.baseIdFor('user-2', 'doc-1')),
    );
  });

  test('day counting is DST-safe', () {
    expect(
      ReminderSchedulePlanner.dayCount(
        DateTime(2026, 3, 7),
        DateTime(2026, 3, 10),
      ),
      4,
    );
  });
}
