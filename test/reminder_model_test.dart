import 'package:flutter_test/flutter_test.dart';
import 'package:mediassist/models/reminder.dart';

void main() {
  test('parses structured reminder fields', () {
    final record = ReminderRecord.fromMap('r1', {
      'medicineId': 'm1',
      'medicineName': 'Amoxicillin',
      'slot': 'Morning',
      'hour': 8,
      'minute': 30,
      'startDate': DateTime(2026, 10, 20),
      'endDate': DateTime(2026, 10, 25),
      'notificationBaseId': 1000,
      'notificationIds': [1000, 1001],
      'status': 'scheduled',
      'timezone': 'Asia/Kolkata',
    });

    expect(record.hour, 8);
    expect(record.minute, 30);
    expect(record.notificationBaseId, 1000);
    expect(record.notificationIds, [1000, 1001]);
    expect(record.isLegacy, isFalse);
    expect(record.timeLabel, '08:30');
  });

  test('parses a legacy localised time string without crashing', () {
    final record = ReminderRecord.fromMap('r2', {
      'medicineId': 'm1',
      'medicineName': 'Amoxicillin',
      'slot': 'Night',
      'time': '8:30 PM',
      'startDate': DateTime(2026, 10, 20),
      'endDate': DateTime(2026, 10, 25),
    });

    expect(record.hour, 20);
    expect(record.minute, 30);
    expect(record.notificationBaseId, 0);
    expect(record.isLegacy, isTrue);
  });

  test('copyWith can clear a previous scheduling error', () {
    final record = ReminderRecord(
      id: 'r',
      medicineId: 'm',
      medicineName: 'A',
      slot: 'Morning',
      hour: 8,
      minute: 0,
      startDate: DateTime(2026, 10, 20),
      endDate: DateTime(2026, 10, 21),
      notificationBaseId: 1000,
      status: 'failed',
      lastError: 'boom',
    );

    final cleared = record.copyWith(status: 'scheduled', lastError: null);
    expect(cleared.lastError, isNull);
    expect(cleared.status, 'scheduled');
  });
}
