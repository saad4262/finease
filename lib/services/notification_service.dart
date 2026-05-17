import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../utils/currency_utils.dart';

// ─── Channel constants ────────────────────────────────────────────────────────

/// Android notification channel id — must match the value set in
/// AndroidManifest.xml and the Cloud Function payload.
const _kChannelId = 'overspend_alerts';
const _kChannelName = 'Overspending Alerts';
const _kChannelDesc =
    'Notifies you when your expenses exceed your monthly income.';

/// Firestore field key where the FCM device token is stored per user.
const _kFcmTokenField = 'fcmToken';

// ─── NotificationService ──────────────────────────────────────────────────────

/// Singleton service that owns every notification concern:
///   • FCM permission request & token persistence
///   • High-visibility Android & iOS local notification display
///   • Foreground banner for FCM messages (both platforms)
///   • Notification-tap stream for in-app navigation
///
/// ── Quick usage ───────────────────────────────────────────────────────────────
///
///   // 1. Startup (after Firebase.initializeApp)
///   await NotificationService.instance.initialize();
///
///   // 2. After sign-in
///   await NotificationService.instance.saveTokenForUser(uid);
///
///   // 3. Show a budget alert from anywhere in the app
///   await NotificationService.showBudgetAlert(
///     title: '⚠️ Over Budget',
///     body:  'Your spending exceeded income by PKR 5,000.',
///   );
class NotificationService {
  NotificationService._();

  static final NotificationService _instance = NotificationService._();

  /// Singleton accessor.
  static NotificationService get instance => _instance;

  // ── Dependencies ────────────────────────────────────────────────────────────

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  // ── Navigation stream ────────────────────────────────────────────────────────

  /// Emits a [RemoteMessage] whenever the user taps a notification and the
  /// app opens/resumes. Subscribe to navigate to a specific screen.
  final StreamController<RemoteMessage> _tapController =
      StreamController<RemoteMessage>.broadcast();

  Stream<RemoteMessage> get onNotificationTap => _tapController.stream;

  // ─── Notification detail presets ─────────────────────────────────────────────

  /// Android: max-importance = heads-up banner in both foreground & background.
  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    _kChannelId,
    _kChannelName,
    channelDescription: _kChannelDesc,
    // Importance.max + Priority.high = heads-up / peek notification
    importance: Importance.max,
    priority: Priority.high,
    ticker: 'FinEase Alert',
    enableVibration: true,
    playSound: true,
    // Use the launcher icon; swap for a custom white-on-transparent icon
    // stored in android/app/src/main/res/drawable/ for best results.
    icon: '@mipmap/ic_launcher',
    // Coloured accent strip in the notification shade
    color: Color(0xFF0B6B68), // AppTheme.primary (Deep Teal)
    // Auto-dismiss after the user taps it
    autoCancel: true,
  );

  /// iOS / macOS: every present* flag is true so the banner drops down
  /// **even when the app is in the foreground** (requires iOS 14+).
  ///
  /// presentAlert  → shows the alert dialog
  /// presentBanner → shows the slide-down banner (the one you want!)
  /// presentList   → adds to the Notification Centre list
  /// presentSound  → plays the default notification sound
  /// presentBadge  → increments the app icon badge
  static const DarwinNotificationDetails _darwinDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true, // ← KEY: drops banner while app is open
    presentList: true,
    presentSound: true,
    presentBadge: true,
    // threadIdentifier groups related notifications together in the
    // Notification Centre (long-press on the notification to see the group).
    threadIdentifier: 'finease_alerts',
  );

  /// Combined platform details used by every [_show] call.
  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: _androidDetails,
    iOS: _darwinDetails,
    macOS: _darwinDetails,
  );

  // ─── Public static shortcut ───────────────────────────────────────────────────

  /// Show a budget / overspending alert from anywhere in the app without
  /// needing to access the singleton directly.
  ///
  /// ```dart
  /// await NotificationService.showBudgetAlert(
  ///   title: '⚠️ Budget Exceeded',
  ///   body:  'Your Groceries expense pushed spending PKR 3,200 over income.',
  /// );
  /// ```
  static Future<void> showBudgetAlert({
    required String title,
    required String body,
  }) =>
      _instance._show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        payload: 'budget_alert',
      );

  // ─── Initialization ────────────────────────────────────────────────────────────

  /// Must be called **once** from `main()` after `Firebase.initializeApp()`.
  Future<void> initialize() async {
    await _requestFcmPermissions();
    await _setForegroundPresentationOptions();
    await _createAndroidChannel();
    await _initLocalPlugin();
    _listenForForegroundFcmMessages();
    _listenForNotificationTaps();
  }

  // ─── Step 1: FCM permissions ──────────────────────────────────────────────────

  Future<void> _requestFcmPermissions() async {
    final settings = await _fcm.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    debugPrint('[FCM] Auth status: ${settings.authorizationStatus}');
  }

  // ─── Step 2: iOS foreground presentation ──────────────────────────────────────

  /// Without this call, FCM messages on iOS are silently delivered to the app
  /// with NO system UI while the app is open. This opts back in to banners.
  Future<void> _setForegroundPresentationOptions() async {
    await _fcm.setForegroundNotificationPresentationOptions(
      alert: true,  // show alert / banner
      badge: true,  // update badge count
      sound: true,  // play sound
    );
  }

  // ─── Step 3: Android notification channel ─────────────────────────────────────

  /// Creates the high-importance channel that Android 8+ requires for
  /// heads-up notifications. Safe to call on every app start — creating an
  /// existing channel is a no-op.
  Future<void> _createAndroidChannel() async {
    const channel = AndroidNotificationChannel(
      _kChannelId,
      _kChannelName,
      description: _kChannelDesc,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      // Heads-up (peek) will only work if the channel importance is HIGH/MAX
      // AND the user has not disabled the channel in device Settings.
      showBadge: true,
    );

    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  // ─── Step 4: flutter_local_notifications plugin init ─────────────────────────

  Future<void> _initLocalPlugin() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

    // request* flags are false because we already requested via FCM above.
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      // Called when the app is in the FOREGROUND and a notification arrives
      // via flutter_local_notifications (not FCM). iOS 10+.
      notificationCategories: [],
    );

    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    await _local.initialize(
      initSettings,
      // Fired when the user taps a local notification while the app is open.
      onDidReceiveNotificationResponse: _onLocalTap,
      // Fired when the user taps a local notification from the background.
      onDidReceiveBackgroundNotificationResponse: _onBackgroundLocalTap,
    );
  }

  // ─── Step 5: FCM foreground listener ──────────────────────────────────────────

  /// FCM suppresses the system banner on both platforms when the app is in
  /// the foreground. We intercept the message and re-display it as a local
  /// notification so the user always sees the banner.
  void _listenForForegroundFcmMessages() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final n = message.notification;
      if (n == null) return;
      _show(
        id: message.hashCode,
        title: n.title ?? 'FinEase Alert',
        body: n.body ?? '',
        payload: message.data['type'],
      );
    });
  }

  // ─── Step 6: Tap handlers ──────────────────────────────────────────────────────

  void _listenForNotificationTaps() {
    // App was in background and brought to foreground by a notification tap.
    FirebaseMessaging.onMessageOpenedApp.listen(_tapController.add);

    // App was terminated and launched by a notification tap.
    _fcm.getInitialMessage().then((msg) {
      if (msg != null) _tapController.add(msg);
    });
  }

  // ─── Core display helper ───────────────────────────────────────────────────────

  Future<void> _show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _local.show(id, title, body, _notificationDetails, payload: payload);
    debugPrint('[Notification] Shown — "$title"');
  }

  // ─── Tap callbacks ─────────────────────────────────────────────────────────────

  void _onLocalTap(NotificationResponse response) {
    debugPrint('[Notification] Foreground tap: ${response.payload}');
    // Add navigation logic here if needed, e.g.:
    //   navigatorKey.currentState?.pushNamed('/analytics');
  }

  // Must be top-level or static for background isolate support.
  @pragma('vm:entry-point')
  static void _onBackgroundLocalTap(NotificationResponse response) {
    debugPrint('[Notification] Background tap: ${response.payload}');
  }

  // ─── FCM token management ──────────────────────────────────────────────────────

  /// Saves the device's FCM token to Firestore so the Cloud Function can
  /// target this device when sending server-side push alerts.
  ///
  /// On iOS the APNS token must be ready before FCM produces a device token.
  /// This method retries up to 5× with exponential back-off (1→2→4→8→16 s).
  Future<void> saveTokenForUser(String uid) async {
    try {
      // iOS / macOS: wait for the APNS token first.
      if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        String? apnsToken;
        for (var i = 0; i < 5; i++) {
          apnsToken = await _fcm.getAPNSToken();
          if (apnsToken != null) break;
          final wait = Duration(seconds: pow(2, i).toInt());
          debugPrint('[FCM] APNS not ready, retry ${i + 1} in ${wait.inSeconds}s…');
          await Future<void>.delayed(wait);
        }

        if (apnsToken == null) {
          // iOS Simulator — FCM push is not supported on simulators.
          // Local notifications from flutter_local_notifications still work.
          debugPrint(
            '[FCM] APNS unavailable (iOS Simulator?). '
            'Server-side push disabled; local alerts still active.',
          );
          return;
        }
      }

      final token = await _fcm.getToken();
      if (token == null) {
        debugPrint('[FCM] getToken() returned null — server push disabled.');
        return;
      }

      await _writeToken(uid, token);

      // Keep the token fresh (reinstall / token rotation).
      _fcm.onTokenRefresh.listen((fresh) => _writeToken(uid, fresh));

      debugPrint('[FCM] Token saved for uid=$uid');
    } catch (e) {
      debugPrint('[FCM] saveTokenForUser error: $e');
    }
  }

  Future<void> _writeToken(String uid, String token) async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set({_kFcmTokenField: token}, SetOptions(merge: true));
  }

  // ─── High-level alert helpers ──────────────────────────────────────────────────

  /// Shows an overspending alert with the formatted overage amount.
  /// Equivalent to calling [showBudgetAlert] with a pre-built message.
  Future<void> showLocalOverspendAlert({
    required double totalExpenses,
    required double totalIncome,
    required String category,
  }) async {
    final overage = totalExpenses - totalIncome;
    await showBudgetAlert(
      title: '⚠️ Overspending Detected',
      body: 'Your $category expense pushed spending '
          '${CurrencyUtils.format(overage)} over your income. '
          'Review your budget to stay on track.',
    );
  }

  // ─── Cleanup ──────────────────────────────────────────────────────────────────

  void dispose() => _tapController.close();
}
