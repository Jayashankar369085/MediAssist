
/// Pure scheduling logic shared by the notification service and unit tests.
///
/// No plugin or Firestore code lives here, so the rules below can be tested
/// deterministically with an injected clock.
class ReminderScheduleException implements Exception {
  ReminderScheduleException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ReminderScheduleEntry {
  const ReminderScheduleEntry({
    required this.id,
    required this.dateTime,
    required this.dayIndex,
  });

  /// Unique Android notification id, stable for a given reminder and day.
  final int id;

  /// Local wall-clock date and time the notification should fire.
  final DateTime dateTime;

  /// Day offset from the course start date (0-based).
  final int dayIndex;
}

class ReminderSchedulePlanner {
  const ReminderSchedulePlanner._();

  /// Upper bound on a single course, matching the id block size.
  static const int maxCourseDays = 400;

  /// Number of notification ids reserved per reminder.
  static const int idBlockSize = maxCourseDays;

  /// Android notification ids must fit in a signed 32-bit int.
  static const int maxNotificationId = 0x7FFFFFFF;

  /// Validate a reminder before it is persisted or scheduled.
  ///
  /// A daily reminder is valid if at least one occurrence falls strictly
  /// after [now] and on or before the course end date.
  ///
  /// A selected time that has passed today is allowed when a future
  /// occurrence remains within the course dates.
  static void validate({
    required int hour,
    required int minute,
    required DateTime startDate,
    required DateTime endDate,
    required DateTime now,
  }) {
    if (hour < 0 || hour > 23) {
      throw ReminderScheduleException(
        'Hour must be between 0 and 23.',
      );
    }

    if (minute < 0 || minute > 59) {
      throw ReminderScheduleException(
        'Minute must be between 0 and 59.',
      );
    }

    final start = _dateOnly(startDate);
    final end = _dateOnly(endDate);

    if (end.isBefore(start)) {
      throw ReminderScheduleException(
        'The course end date cannot be before its start date.',
      );
    }

    if (dayCount(start, end) > maxCourseDays) {
      throw ReminderScheduleException(
        'A reminder course cannot be longer than $maxCourseDays days.',
      );
    }

    // A time that has already passed today is still allowed. plan() moves
    // it to the next day, and starts a fresh course window when needed.
  }

  /// Build the one-shot notification plan for a course.
  ///
  /// Each day gets its own id, so notifications stop at [endDate].
  /// Days whose selected time has already passed are skipped.
  static List<ReminderScheduleEntry> plan({
    required int baseId,
    required int hour,
    required int minute,
    required DateTime startDate,
    required DateTime endDate,
    required DateTime now,
    bool validateFirst = true,
  }) {
    if (baseId < 1) {
      throw ReminderScheduleException(
        'Invalid notification base id: $baseId.',
      );
    }

    if (baseId + maxCourseDays > maxNotificationId) {
      throw ReminderScheduleException(
        'Notification id space exhausted; contact support.',
      );
    }

    if (validateFirst) {
      validate(
        hour: hour,
        minute: minute,
        startDate: startDate,
        endDate: endDate,
        now: now,
      );
    }

    final start = _dateOnly(startDate);
    final end = _dateOnly(endDate);
    final today = _dateOnly(now);
    final courseDays = dayCount(start, end);

    // First day that can hold a future occurrence.
    final firstDay = start.isAfter(today) ? start : today;
    var firstTime = DateTime(
      firstDay.year,
      firstDay.month,
      firstDay.day,
      hour,
      minute,
    );
    if (!firstTime.isAfter(now)) {
      firstTime = DateTime(
        firstTime.year,
        firstTime.month,
        firstTime.day + 1,
        hour,
        minute,
      );
    }

    // If the course has ended, or its last time has passed, start a fresh
    // window of the same length from the next occurrence. This lets the
    // user set a reminder without changing the medicine course.
    final firstDate = _dateOnly(firstTime);
    final shifted = firstDate.isAfter(end);
    final effectiveEnd = shifted
        ? DateTime(
            firstDate.year,
            firstDate.month,
            firstDate.day + (courseDays - 1),
          )
        : end;
    final idAnchor = shifted ? firstDate : start;

    final entries = <ReminderScheduleEntry>[];
    var cursor = firstDate;

    while (!cursor.isAfter(effectiveEnd)) {
      final scheduled = DateTime(
        cursor.year,
        cursor.month,
        cursor.day,
        hour,
        minute,
      );

      if (scheduled.isAfter(now)) {
        final dayIndex = dayCount(idAnchor, cursor) - 1;

        entries.add(
          ReminderScheduleEntry(
            id: baseId + dayIndex,
            dateTime: scheduled,
            dayIndex: dayIndex,
          ),
        );
      }

      cursor = DateTime(
        cursor.year,
        cursor.month,
        cursor.day + 1,
      );
    }

    return entries;
  }

  /// Deterministic, device-wide notification id block for a reminder.
  ///
  /// Deriving the block from uid + Firestore document id avoids a shared
  /// counter and works across signed-in users on the same device.
  /// The store should check existing reminders and shift the block if
  /// it overlaps another reminder's block.
  static int baseIdFor(String uid, String reminderId) {
    var hash = 0x811C9DC5; // FNV-1a 32-bit

    for (final unit in '$uid:$reminderId'.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }

    const minBase = 1000;
    final range = maxNotificationId - idBlockSize - minBase;
    final base = minBase + (hash % range);

    return base - (base % idBlockSize);
  }

  static bool blocksOverlap(int firstBase, int secondBase) =>
      firstBase < secondBase + idBlockSize &&
      secondBase < firstBase + idBlockSize;

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// Whole days between two local dates, independent of DST shifts.
  static int dayCount(DateTime start, DateTime end) {
    final a = DateTime.utc(start.year, start.month, start.day);
    final b = DateTime.utc(end.year, end.month, end.day);

    return b.difference(a).inDays + 1;
  }
}
