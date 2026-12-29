import 'dart:async';
import 'dart:ui';

import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../../data/datasources/local/prefs_source.dart';
import '../../domain/repositories/i_auth_repository.dart';
import '../../domain/repositories/i_notification_repository.dart';
import '../constants/route_names.dart';
import '../di/injection.dart';
import '../router/app_router.dart';
import '../router/top_location.dart';
import 'chat_delivery_service.dart';
import 'chat_inbox_sync.dart';
import 'push_banner_policy.dart';
import 'home_widget_service.dart';
import 'location_sync_service.dart';
import '../utils/app_snack_bar.dart';

/// Used by the app shell to show pushes that arrive while the app is open.
final GlobalKey<ScaffoldMessengerState> rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Runs in its own isolate when a data-only push arrives with the app in the
/// background or killed. Notification messages are shown by the OS; the only
/// data-only message is the partner's "locate" request.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // This isolate starts without plugins; the widget sync needs storage, path_provider and home_widget.
  DartPluginRegistrant.ensureInitialized();
  switch (message.data['action']) {
    case 'locate':       await LocationSyncService.answerLocateRequest();
    case 'canvas_widget': await HomeWidgetService.syncFromServer();
    case 'chat_delivered':
      await ChatDeliveryService.answerPush(coupleId: '${message.data['couple_id']}', senderId: '${message.data['sender_id']}');
  }
}

abstract final class PushNotificationService {
  static Future<void> init() async {
    final messaging = FirebaseMessaging.instance;

    await messaging.requestPermission(alert: true, badge: true, sound: true);
    await messaging.setForegroundNotificationPresentationOptions(
      alert: false, badge: true, sound: false,
    );

    await saveToken();
    messaging.onTokenRefresh.listen((_) => saveToken());

    // Foreground: show an in-app banner (the OS does not draw one).
    FirebaseMessaging.onMessage.listen(_showBanner);
    // Background -> tap.
    FirebaseMessaging.onMessageOpenedApp.listen(_openTarget);
    // Terminated -> tap.
    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openTarget(initial));
    }
  }

  static Future<void> saveToken() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await getIt<IAuthRepository>().updateFcmToken(uid, token);
    } catch (_) {}
  }

  static void _showBanner(RemoteMessage message) {
    // Silent: the partner drew something, so redraw the home-screen widget.
    if (message.data['action'] == 'canvas_widget') {
      HomeWidgetService.syncFromServer();
      return;
    }
    // Save the new notification on this phone (the server only holds it until then).
    getIt<INotificationRepository>().collect();
    // A chat push means a message is waiting: fetch it now, whatever the live connection is doing.
    if (message.data['type'] == 'chat') unawaited(ChatInboxSync.pullNow());
    // The user switched push notifications off: no banners either.
    if (!getIt<PrefsSource>().notificationsEnabled) return;
    // The chat is open: its messages show there, so no banner on top of it.
    final path = topLocation(AppRouter.router);
    if (!pushShowsBanner(type: message.data['type'] as String?, currentPath: path)) return;
    if (message.data['action'] == 'locate') {
      LocationSyncService.answerLocateRequest();
      return;
    }
    final n = message.notification;
    if (n == null) return;
    rootMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(appSnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Text([n.title, n.body].whereType<String>().join(' — ')),
        action: SnackBarAction(label: 'View', onPressed: () => _openTarget(message)),
      ));
  }

  static void _openTarget(RemoteMessage message) {
    if (Supabase.instance.client.auth.currentUser == null) return;
    // Home goes underneath, so Back from the opened screen lands on Home instead of closing the app.
    // A chat notification opens the chat and a cycle one the cycle screen; every other one opens the
    // notifications screen.
    final target = switch (message.data['type']) {
      'chat'  => RouteNames.chat,
      'cycle' => RouteNames.cycle,
      _       => RouteNames.notifications,
    };
    getIt<INotificationRepository>().collect(); // fetch it now so the list is filled when the screen opens
    // The chat is not fetched by the line above: pull its waiting messages (and renew the live connection,
    // which may have slept) so they are there when the chat opens, not some seconds later.
    if (message.data['type'] == 'chat') unawaited(ChatInboxSync.pullNow(refreshStream: true));
    AppRouter.router
      ..go(RouteNames.home)
      ..push(target);
  }
}
