import 'package:cloud_firestore/cloud_firestore.dart';

const Object _unset = Object();

/// A persisted medication reminder.
///
/// The original app stored only [slot] and a localised [timeLabel].  Structured
/// fields ([hour], [minute], [startDate], [endDate], [notificationIds]) were
/// added so reminders can be cancelled, edited and restored after a restart.
class ReminderRecord {
  const ReminderRecord({
    required this.id,
    required this.medicineId,
    required this.medicineName,
    required this.slot,
    required this.hour,
    required this.minute,
    required this.startDate,
    required this.endDate,
    required this.notificationBaseId,
    this.notificationIds = const [],
    this.status = 'pending',
    this.lastError,
    this.timezone = '',
    this.updatedAt,
  });

  final String id;
  final String medicineId;
  final String medicineName;
  final String slot;

  /// Local wall-clock hour (0-23) and minute (0-59).
  final int hour;
  final int minute;

  final DateTime startDate;
  final DateTime endDate;

  /// First notification id reserved for this reminder.  A course occupies
  /// [ReminderSchedulePlanner.idBlockSize] ids so two reminders can never
  /// collide.
  final int notificationBaseId;

  final List<int> notificationIds;

  /// pending | scheduled | scheduled_inexact | failed | expired
  final String status;
  final String? lastError;
  final String timezone;
  final DateTime? updatedAt;

  String get timeLabel =>
      '${hour.toString().padLeft(2, "0")}:${minute.toString().padLeft(2, "0")}';

  /// Reminders created by the previous app version have no structured time.
  bool get isLegacy => notificationBaseId <= 0;

  ReminderRecord copyWith({
    int? hour,
    int? minute,
    DateTime? startDate,
    DateTime? endDate,
    List<int>? notificationIds,
    String? status,
    Object? lastError = _unset,
    String? timezone,
    DateTime? updatedAt,
  }) {
    return ReminderRecord(
      id: id,
      medicineId: medicineId,
      medicineName: medicineName,
      slot: slot,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      notificationBaseId: notificationBaseId,
      notificationIds: notificationIds ?? this.notificationIds,
      status: status ?? this.status,
      lastError: identical(lastError, _unset)
          ? this.lastError
          : lastError as String?,
      timezone: timezone ?? this.timezone,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'medicineId': medicineId,
      'medicineName': medicineName,
      'slot': slot,
      'hour': hour,
      'minute': minute,
      'time': timeLabel,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'notificationBaseId': notificationBaseId,
      'notificationIds': notificationIds,
      'status': status,
      'lastError': lastError,
      'timezone': timezone,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory ReminderRecord.fromMap(String id, Map<String, dynamic> map) {
    DateTime? parseDate(Object? value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      if (value is int) {
        return DateTime.fromMillisecondsSinceEpoch(value);
      }
      return null;
    }

    final ids = (map['notificationIds'] as List?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        const <int>[];

    final start = parseDate(map['startDate']) ?? DateTime.now();
    final end = parseDate(map['endDate']) ?? start;

    final legacyTime = (map['time'] as String?) ?? '';
    final legacyHour = _parseHour(legacyTime);
    final legacyMinute = _parseMinute(legacyTime);

    return ReminderRecord(
      id: id,
      medicineId: (map['medicineId'] ?? '').toString(),
      medicineName: (map['medicineName'] ?? '').toString(),
      slot: (map['slot'] ?? '').toString(),
      hour: (map['hour'] as num?)?.toInt() ?? legacyHour ?? 9,
      minute: (map['minute'] as num?)?.toInt() ?? legacyMinute ?? 0,
      startDate: start,
      endDate: end,
      notificationBaseId: (map['notificationBaseId'] as num?)?.toInt() ?? 0,
      notificationIds: ids,
      status: (map['status'] ?? 'pending').toString(),
      lastError: map['lastError'] as String?,
      timezone: (map['timezone'] ?? '').toString(),
      updatedAt: parseDate(map['updatedAt']),
    );
  }

  static int? _parseHour(String value) {
    final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(value);
    if (match == null) return null;
    var hour = int.tryParse(match.group(1)!);
    if (hour == null) return null;
    if (value.toUpperCase().contains('PM') && hour < 12) hour += 12;
    if (value.toUpperCase().contains('AM') && hour == 12) hour = 0;
    return hour;
  }

  static int? _parseMinute(String value) {
    final match = RegExp(r'\d{1,2}:(\d{2})').firstMatch(value);
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}
