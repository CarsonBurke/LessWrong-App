import 'dart:io' show Platform;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs in the background, in an engine of its own, which goes away once this
/// says that it is finished.
@pragma('vm:entry-point')
Future<void> pollNotifications() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  var isDone = false;
  try {
    isDone = await NotificationPoller.poll();
  } finally {
    await NotificationPoller._system.invokeMethod<void>('finish', isDone);
  }
}

/// Tells the user about site notifications while the app is closed.
///
/// The site has no push service for apps, so the system wakes this up every
/// so often to ask what is new. Android only: iOS offers no dependable
/// equivalent.
abstract final class NotificationPoller {
  /// `NotificationCheck` on the Android side, which does the scheduling.
  static const _system = MethodChannel(
    'io.github.carsonburke.lesswrong/notification_check',
  );

  /// When the newest notification already dealt with was made.
  static const _seenKey = 'notificationsSeenUntil';

  static final _plugin = FlutterLocalNotificationsPlugin();

  static bool get isSupported => Platform.isAndroid;

  /// Prepares to show notifications. [onOpened] receives the link of one that
  /// is tapped, including the one that started the app.
  static Future<void> initialize({
    required void Function(String link) onOpened,
  }) async {
    if (!isSupported) return;
    await _initializePlugin(
      onResponse: (response) {
        if (response.payload case final link?) onOpened(link);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch != null && launch.didNotificationLaunchApp) {
      if (launch.notificationResponse?.payload case final link?) {
        onOpened(link);
      }
    }
  }

  static Future<void> _initializePlugin({
    void Function(NotificationResponse response)? onResponse,
  }) => _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    ),
    onDidReceiveNotificationResponse: onResponse,
  );

  static Future<bool> requestPermission() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      false;

  /// Opens the system's page where a refusal can be taken back.
  static Future<void> openSettings() =>
      _system.invokeMethod<void>('openSettings');

  /// Starts or stops checking. Takes an activity, so the app has to be open.
  static Future<void> schedule({required bool isEnabled}) async {
    if (!isSupported) return;
    if (!isEnabled) {
      await _system.invokeMethod<void>('cancel');
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_seenKey);
      // What was shown already may be private.
      await _plugin.cancelAll();
      return;
    }
    await _system.invokeMethod<void>('schedule');
  }

  /// Shows what is new. Returns whether the check went through.
  static Future<bool> poll() async {
    final preferences = await SharedPreferences.getInstance();
    // The app may have changed them since this process last looked.
    await preferences.reload();
    final session = await AuthRepository.readSession(
      AuthRepository.secureStorage,
      preferences,
    );
    if (session == null) return true;
    final List<AppNotification> notifications;
    try {
      notifications = await InboxRepository.fetchLatest(
        LessWrongApi()..token = session.token,
        session.user.id,
      );
    } on ApiException {
      return false;
    }
    final seen = DateTime.fromMillisecondsSinceEpoch(
      preferences.getInt(_seenKey) ?? 0,
    );
    final isFirstCheck = !preferences.containsKey(_seenKey);
    final fresh = freshNotifications(notifications, since: seen);
    await preferences.setInt(
      _seenKey,
      [
        seen,
        for (final notification in notifications) ?notification.createdAt,
      ].reduce((a, b) => a.isAfter(b) ? a : b).millisecondsSinceEpoch,
    );
    // Turning this on should not replay everything from before.
    if (isFirstCheck || fresh.isEmpty) return true;
    await _initializePlugin();
    final l10n = lookupAppLocalizations(
      basicLocaleListResolution(
        PlatformDispatcher.instance.locales,
        AppLocalizations.supportedLocales,
      ),
    );
    for (final notification in fresh) {
      await _show(l10n, notification);
    }
    return true;
  }

  /// The unread ones made after [since], oldest first.
  @visibleForTesting
  static List<AppNotification> freshNotifications(
    List<AppNotification> notifications, {
    required DateTime since,
  }) => [
    for (final notification in notifications.reversed)
      if (!notification.isRead &&
          (notification.createdAt?.isAfter(since) ?? false))
        notification,
  ];

  static Future<void> _show(
    AppLocalizations l10n,
    AppNotification notification,
  ) {
    final isMessage = notification.type == 'newMessage';
    return _plugin.show(
      id: notification.id.hashCode & 0x7fffffff,
      body: notification.message,
      payload: notification.link ?? '/notifications',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          isMessage ? 'messages' : 'activity',
          isMessage ? l10n.inboxMessages : l10n.inboxNotifications,
          styleInformation: BigTextStyleInformation(notification.message),
          category: isMessage
              ? AndroidNotificationCategory.message
              : AndroidNotificationCategory.social,
        ),
      ),
    );
  }
}
