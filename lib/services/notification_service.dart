import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const _channelId = 'release_date_reminders';
  static const _channelName = 'Release date reminders';
  static const _channelDescription =
      'Notifications for upcoming movie and series releases.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  bool _isInitialized = false;

  bool get isPlatformSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> initialize() {
    if (!isPlatformSupported) {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('UTC'));
      return Future<void>.value();
    }
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      tz_data.initializeTimeZones();
      try {
        final TimezoneInfo tzInfo = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('UTC'));
      }

      final initialized = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      if (initialized != true) {
        throw StateError('Local notifications could not be initialized.');
      }
      _isInitialized = true;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<bool> scheduleReleaseReminder({
    required String entryId,
    required String title,
    required DateTime releaseDate,
  }) async {
    if (!isPlatformSupported) return false;
    await _ensureInitialized();
    if (!await _requestPermission()) return false;

    final scheduledDate = tz.TZDateTime.from(releaseDate, tz.local);
    if (!scheduledDate.isAfter(tz.TZDateTime.now(tz.local))) {
      throw ArgumentError.value(
        releaseDate,
        'releaseDate',
        'A release reminder must be scheduled in the future.',
      );
    }

    await _plugin.zonedSchedule(
      id: _notificationId(entryId),
      title: 'Release day: $title',
      body: 'It’s time to watch $title.',
      scheduledDate: scheduledDate,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: entryId,
    );
    return true;
  }

  Future<void> cancelReleaseReminder(String entryId) async {
    if (!isPlatformSupported) return;
    await _ensureInitialized();
    await _plugin.cancel(id: _notificationId(entryId));
  }

  Future<bool> scheduleTestReminder(String title) async {
    if (!isPlatformSupported) return false;
    await _ensureInitialized();
    if (!await _requestPermission()) return false;

    await _plugin.zonedSchedule(
      id: _notificationId('test-reminder-$title'),
      title: 'ReelList test alert',
      body: 'Notifications are working for $title.',
      scheduledDate: tz.TZDateTime.now(tz.local)
          .add(const Duration(seconds: 5)),
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: 'test-reminder',
    );
    return true;
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) await initialize();
  }

  Future<bool> _requestPermission() async {
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        ) ??
        false;
  }

  NotificationDetails get _notificationDetails => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  int _notificationId(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
