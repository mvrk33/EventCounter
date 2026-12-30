import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Android side of notifications, permissions and widgets.
class FakePhone {
  FakePhone(TestDefaultBinaryMessenger messenger) {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    <String, Future<Object?> Function(MethodCall)>{
      'dexterous.com/flutter/local_notifications': _notifications,
      'flutter.baseflow.com/permissions/methods': _permissions,
      'home_widget': _homeWidget,
      'event_counter/app': _app,
    }.forEach((String name, Future<Object?> Function(MethodCall) handler) =>
        messenger.setMockMethodCallHandler(MethodChannel(name), handler));
  }

  bool areNotificationsAllowed = true;

  /// How often the user was asked to allow notifications.
  int questions = 0;
  int openedSettings = 0;

  /// By id, with the arguments they were created with.
  final Map<int, Map<dynamic, dynamic>> scheduled =
      <int, Map<dynamic, dynamic>>{};
  final Map<int, Map<dynamic, dynamic>> showing =
      <int, Map<dynamic, dynamic>>{};

  /// How often the app had the alarms set again.
  int rearms = 0;

  /// What was tapped to start the app.
  String? launchPayload;

  /// What the phone calls its time zone. Null as on iOS or before 1.6.1.
  String? timeZone = 'Asia/Kolkata';

  /// A title that cannot be scheduled.
  String? brokenTitle;

  final Map<String, Object?> widgetData = <String, Object?>{};

  /// False for iOS, which does not have the app's own channel.
  bool canSaveTogether = true;
  int widgetSaves = 0;

  List<Object?> titles(Map<int, Map<dynamic, dynamic>> notifications) =>
      <Object?>[
        for (final Map<dynamic, dynamic> n in notifications.values) n['title'],
      ];

  Future<Object?> _notifications(MethodCall call) async {
    final dynamic arguments = call.arguments;
    switch (call.method) {
      case 'zonedSchedule':
        if (arguments['title'] == brokenTitle) {
          throw PlatformException(code: 'broken');
        }
        scheduled[arguments['id'] as int] = arguments as Map<dynamic, dynamic>;
      case 'show':
        showing[arguments['id'] as int] = arguments as Map<dynamic, dynamic>;
      case 'cancel':
        scheduled.remove(arguments['id']);
        showing.remove(arguments['id']);
      case 'pendingNotificationRequests':
        return scheduled.values.toList();
      case 'getActiveNotifications':
        return <Map<String, Object?>>[
          for (final Map<dynamic, dynamic> n in showing.values)
            <String, Object?>{
              'id': n['id'],
              'title': n['title'],
              'channelId': n['platformSpecifics']['channelId'],
            },
        ];
      case 'requestNotificationsPermission':
        questions++;
        return areNotificationsAllowed;
      case 'getNotificationAppLaunchDetails':
        return <String, Object?>{
          'notificationLaunchedApp': launchPayload != null,
          if (launchPayload != null)
            'notificationResponse': <String, Object?>{
              'notificationId': 1,
              'notificationResponseType': 0,
              'payload': launchPayload,
            },
        };
      case 'initialize' || 'canScheduleExactNotifications':
        return true;
    }
    return null;
  }

  Future<Object?> _permissions(MethodCall call) async {
    final int status = areNotificationsAllowed ? 1 : 0;
    switch (call.method) {
      case 'checkPermissionStatus':
        return status;
      case 'shouldShowRequestPermissionRationale':
        return false;
      case 'requestPermissions':
        questions++;
        return <int, int>{
          for (final dynamic id in call.arguments as List<dynamic>)
            id as int: status,
        };
      case 'openAppSettings':
        openedSettings++;
        return true;
    }
    return null;
  }

  Future<Object?> _homeWidget(MethodCall call) async {
    switch (call.method) {
      case 'getWidgetData':
        return widgetData[call.arguments['id']];
      case 'saveWidgetData':
        _save(<dynamic, dynamic>{
          call.arguments['id']: call.arguments['data'],
        });
    }
    return true;
  }

  Future<Object?> _app(MethodCall call) async {
    if (call.method == 'timeZone') return timeZone;
    if (call.method == 'rearmNotifications') rearms++;
    if (call.method == 'skipDaily') {
      // As ScheduledList.without.
      final Map<dynamic, dynamic>? daily = scheduled[call.arguments['id']];
      final String at = daily?['scheduledDateTime'] as String? ?? '';
      if (at.startsWith(call.arguments['day'] as String)) {
        final DateTime time = DateTime.parse('${at}Z');
        scheduled[daily!['id'] as int] = <dynamic, dynamic>{
          ...daily,
          'scheduledDateTime': time
              .add(const Duration(days: 1))
              .toIso8601String()
              .substring(0, 19),
        };
      }
      return null;
    }
    if (call.method != 'saveWidgetData') return null;
    if (!canSaveTogether) throw MissingPluginException();
    _save(call.arguments as Map<dynamic, dynamic>);
    return null;
  }

  void _save(Map<dynamic, dynamic> values) {
    widgetSaves++;
    values.forEach((dynamic key, dynamic value) => value == null
        ? widgetData.remove(key)
        : widgetData[key as String] = value);
  }
}
