import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_schedule.dart';

/// Result of plugin bootstrapping. Initialisation never pretends that
/// notifications are usable when a permission is missing.
class NotificationInitResult {
  const NotificationInitResult({
    required this.initialized,
    required this.notificationsEnabled,
    required this.canScheduleExact,
    required this.timezone,
    this.warnings = const [],
  });

  final bool initialized;
  final bool notificationsEnabled;
  final bool canScheduleExact;
  final String timezone;
  final List<String> warnings;
}

/// Outcome of a scheduling request. The caller must only report success after
/// receiving this object.
class ScheduleOutcome {
  const ScheduleOutcome({
    required this.notificationIds,
    required this.usedExactAlarms,
    this.warning,
  });

  final List<int> notificationIds;
  final bool usedExactAlarms;
  final String? warning;

  int get scheduledCount => notificationIds.length;
}

class NotificationSchedulingException implements Exception {
  NotificationSchedulingException(
    this.message, {
    this.scheduledIds = const [],
  });

  final String message;
  final List<int> scheduledIds;

  @override
  String toString() => message;
}

class NotificationService {
  NotificationService._({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static final NotificationService instance = NotificationService._();

  /// Visible for tests; production always uses the singleton.
  @visibleForTesting
  factory NotificationService.withPlugin(
    FlutterLocalNotificationsPlugin plugin,
  ) =>
      NotificationService._(plugin: plugin);

  static const String channelId = 'medicine_reminders_v1';
  static const String channelName = 'Medicine reminders';
  static const String channelDescription =
      'Scheduled reminders to take your medicines';

  final FlutterLocalNotificationsPlugin _plugin;

  Future<NotificationInitResult>? _initializing;
  NotificationInitResult? _lastInit;
  bool _initialized = false;
  bool _requestAttempted = false;
  bool _fixedOffsetFallback = false;

  /// Older IANA names and platform-specific zones that the bundled tz
  /// database may not contain. Canonical names keep DST rules working.
  static const Map<String, String> _timeZoneAliases = {
    'Asia/Calcutta': 'Asia/Kolkata',
    'Asia/Katmandu': 'Asia/Kathmandu',
    'Asia/Rangoon': 'Asia/Yangon',
    'Asia/Saigon': 'Asia/Ho_Chi_Minh',
    'Europe/Kiev': 'Europe/Kyiv',
    'America/Buenos_Aires': 'America/Argentina/Buenos_Aires',
    'US/Pacific': 'America/Los_Angeles',
    'US/Eastern': 'America/New_York',
    'US/Central': 'America/Chicago',
    'US/Mountain': 'America/Denver',
    'India Standard Time': 'Asia/Kolkata',
    'Pacific Standard Time': 'America/Los_Angeles',
    'Eastern Standard Time': 'America/New_York',
    'Central Standard Time': 'America/Chicago',
    'Mountain Standard Time': 'America/Denver',
  };

  bool get isInitialized => _initialized;

  NotificationInitResult? get lastInitResult => _lastInit;

  AndroidFlutterLocalNotificationsPlugin? get _android {
    if (kIsWeb) return null;
    return _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
  }

  /// Initialise the plugin, timezone database, channel and permissions.
  ///
  /// Safe to call more than once; concurrent callers share one initialisation.
  /// Throws only for unrecoverable plugin failures. Permission denials are
  /// reported in [NotificationInitResult] rather than hidden.
  Future<NotificationInitResult> init({
    bool requestPermissions = true,
  }) {
    final cached = _lastInit;
    if (_initialized && cached != null) {
      final needsPermission = requestPermissions &&
          !_requestAttempted &&
          (!cached.notificationsEnabled || !cached.canScheduleExact);
      if (!needsPermission) return Future.value(cached);
    }
    if (_initializing != null) return _initializing!;
    return _initializing ??= _doInit(requestPermissions).whenComplete(() {
      _initializing = null;
    });
  }

  String _offsetLabel() {
    final offset = DateTime.now().timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.abs().inHours.toString().padLeft(2, "0");
    final minutes =
        (offset.abs().inMinutes % 60).toString().padLeft(2, "0");
    return 'UTC$sign$hours:$minutes';
  }

  Future<NotificationInitResult> _doInit(bool requestPermissions) async {
    _requestAttempted = requestPermissions;
    final warnings = <String>[];

    tzdata.initializeTimeZones();
    var timezoneName = tz.local.name;
    String? rawZone;
    _fixedOffsetFallback = false;
    try {
      rawZone = await FlutterTimezone.getLocalTimezone();
      final candidate = _timeZoneAliases[rawZone] ?? rawZone;
      tz.setLocalLocation(tz.getLocation(candidate));
      timezoneName = candidate;
    } catch (error) {
      // The plugin only accepts real IANA zone ids. When the database lacks
      // the reported name, schedule from the device's wall-clock time converted
      // to a UTC instant instead of shifting the reminder by the offset.
      _fixedOffsetFallback = true;
      tz.setLocalLocation(tz.UTC);
      timezoneName = 'device-offset (${_offsetLabel()})';
      warnings.add(
        'The device timezone name (${rawZone ?? 'unknown'}) is not in the '
        'bundled timezone database. Reminder wall-clock times are preserved, '
        'but daylight-saving changes will need a re-sync.',
      );
      debugPrint(
        'Timezone fallback: raw=$rawZone error=$error offset=${_offsetLabel()}',
      );
    }
    debugPrint('Timezone resolved: $timezoneName (raw=$rawZone)');

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_medicine'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      macOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    try {
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (response) {
          debugPrint(
            'Notification tapped: id=${response.id} '
            'payload=${response.payload}',
          );
        },
      );
    } catch (error) {
      _initialized = false;
      throw NotificationSchedulingException(
        'Notification plugin could not be initialised: $error',
      );
    }

    final android = _android;
    if (android != null) {
      const channel = AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );
      await android.createNotificationChannel(channel);
    }

    var notificationsEnabled = true;
    if (requestPermissions) {
      final granted = await android?.requestNotificationsPermission();
      final enabled = await android?.areNotificationsEnabled();
      notificationsEnabled = enabled ?? granted ?? true;
      if (!notificationsEnabled) {
        warnings.add(
          'Notification permission is off. Medicine reminders will be '
          'scheduled but will not be shown until notifications are allowed.',
        );
      }
    } else {
      notificationsEnabled = await android?.areNotificationsEnabled() ?? true;
    }

    var canScheduleExact =
        await android?.canScheduleExactNotifications() ?? !kIsWeb;
    if (requestPermissions && !canScheduleExact && android != null) {
      final requested = await android.requestExactAlarmsPermission();
      canScheduleExact = requested ??
          await android.canScheduleExactNotifications() ??
          false;
    }
    if (!canScheduleExact) {
      warnings.add(
        'Exact alarms are not allowed for MediAssist. Reminders will still be '
        'scheduled but Android may deliver them a few minutes late.',
      );
    }

    _initialized = true;
    _lastInit = NotificationInitResult(
      initialized: true,
      notificationsEnabled: notificationsEnabled,
      canScheduleExact: canScheduleExact,
      timezone: timezoneName,
      warnings: warnings,
    );
    debugPrint(
      'Notifications ready: timezone=$timezoneName '
      'enabled=$notificationsEnabled exact=$canScheduleExact',
    );
    return _lastInit!;
  }

  /// Ask again for notification and exact-alarm access (e.g. from a UI banner).
  Future<NotificationInitResult> requestPermissions() async {
    _requestAttempted = false;
    return init(requestPermissions: true);
  }

  /// Schedule one notification per remaining day of a medicine course.
  ///
  /// All times are local wall-clock times in [tz.local]. The course stops at
  /// [endDate]; no repeating calendar component is used.
  Future<ScheduleOutcome> scheduleMedicineCourse({
    required int baseId,
    required String title,
    required String body,
    required int hour,
    required int minute,
    required DateTime startDate,
    required DateTime endDate,
    String? reminderId,
    DateTime? now,
  }) async {
    final initResult = _lastInit ?? await init();
    final entries = ReminderSchedulePlanner.plan(
      baseId: baseId,
      hour: hour,
      minute: minute,
      startDate: startDate,
      endDate: endDate,
      now: now ?? DateTime.now(),
    );
    if (entries.isEmpty) {
      throw NotificationSchedulingException(
        'There are no future times left in this course.',
      );
    }

    var mode = initResult.canScheduleExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final warnings = <String>[];
    if (!initResult.canScheduleExact) {
      warnings.add(
        'Scheduled without exact-alarm access; Android may delay delivery.',
      );
    } else if (!initResult.notificationsEnabled) {
      warnings.add('Notifications are disabled in system settings.');
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        icon: 'ic_stat_medicine',
        category: AndroidNotificationCategory.reminder,
        enableVibration: true,
        playSound: true,
      ),
    );

    final scheduledIds = <int>[];
    for (final entry in entries) {
      // In the normal path, interpret the wall-clock time in the resolved
      // IANA zone. In the fixed-offset fallback, convert the device-local
      // wall-clock time to its UTC instant so the plugin (which only accepts
      // real zone ids) fires at the intended local time.
      final tzDate = _fixedOffsetFallback
          ? tz.TZDateTime.from(entry.dateTime.toUtc(), tz.UTC)
          : tz.TZDateTime(
              tz.local,
              entry.dateTime.year,
              entry.dateTime.month,
              entry.dateTime.day,
              entry.dateTime.hour,
              entry.dateTime.minute,
            );
      try {
        await _scheduleOne(
          id: entry.id,
          title: title,
          body: body,
          scheduled: tzDate,
          details: details,
          mode: mode,
          payload: 'medicine|${reminderId ?? baseId}|${entry.dayIndex}',
        );
        scheduledIds.add(entry.id);
      } on PlatformException catch (error) {
        if (error.code == 'exact_alarms_not_permitted' &&
            mode == AndroidScheduleMode.exactAllowWhileIdle) {
          mode = AndroidScheduleMode.inexactAllowWhileIdle;
          warnings.add(
            'Exact alarms were unavailable; reminders were scheduled in '
            'inexact mode and may be delayed.',
          );
          await _scheduleOne(
            id: entry.id,
            title: title,
            body: body,
            scheduled: tzDate,
            details: details,
            mode: mode,
            payload: 'medicine|${reminderId ?? baseId}|${entry.dayIndex}',
          );
          scheduledIds.add(entry.id);
        } else {
          throw NotificationSchedulingException(
            'Could not schedule reminder ${entry.id}: '
            '${error.code}: ${error.message}',
            scheduledIds: scheduledIds,
          );
        }
      } catch (error) {
        throw NotificationSchedulingException(
          'Could not schedule reminder ${entry.id}: $error',
          scheduledIds: scheduledIds,
        );
      }
    }

    debugPrint(
      'Scheduled ${scheduledIds.length} notifications for course $baseId '
      '(exact=${mode == AndroidScheduleMode.exactAllowWhileIdle})',
    );

    return ScheduleOutcome(
      notificationIds: scheduledIds,
      usedExactAlarms: mode == AndroidScheduleMode.exactAllowWhileIdle,
      warning: warnings.isEmpty ? null : warnings.join(' '),
    );
  }

  Future<void> _scheduleOne({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduled,
    required NotificationDetails details,
    required AndroidScheduleMode mode,
    required String payload,
  }) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduled,
      details,
      androidScheduleMode: mode,
      payload: payload,
    );
  }

  /// Cancel the given notification ids. Throws if any cancellation fails so
  /// the caller does not delete a reminder whose alarm may still fire.
  Future<void> cancelNotifications(Iterable<int> ids) async {
    final failures = <int>[];
    for (final id in ids.toSet()) {
      try {
        await _plugin.cancel(id);
      } catch (error) {
        debugPrint('Failed to cancel notification $id: $error');
        failures.add(id);
      }
    }
    if (failures.isNotEmpty) {
      throw NotificationSchedulingException(
        'Could not cancel notification(s): ${failures.join(', ')}',
      );
    }
  }

  Future<Set<int>> pendingNotificationIds() async {
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((request) => request.id).toSet();
  }
}
