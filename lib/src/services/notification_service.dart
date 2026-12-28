import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'firestore_service.dart';
import '../providers/auth_provider.dart';
import '../models/notification_model.dart';

final notificationServiceProvider = Provider((ref) => NotificationService(ref));

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Use a separate core initialization if needed for background persistence
  // But for just showing a notification, local_notifications suffice.
  print("Handling a background message: ${message.messageId}");

  // We don't need to manually show here if it's a 'Notification' message (Firebase handles it)
  // If it's a 'Data' message, we might need to show local notification manually.
}

class NotificationService {
  final Ref _ref;
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  NotificationService(this._ref);

  bool _isReady = false;

  /// Signing out can bring a new token, which must not go to the old user.
  bool _isDropped = false;

  /// Runs when the user taps a notification from this app. It gets the data
  /// that the server sent: `type`, `requestId` and `targetUserId`.
  Future<void> init({required void Function(Map<String, dynamic> data) onOpen}) async {
    if (_isReady) return; // A second listener would show every alert twice.
    _isReady = true;

    const androidInit = AndroidInitializationSettings('@drawable/am_notif_icon');
    const iosInit = DarwinInitializationSettings();
    await _localNotifications.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) onOpen(Map<String, dynamic>.from(jsonDecode(payload)));
      },
    );
    FirebaseMessaging.onMessage.listen(_showLocalNotification);
    FirebaseMessaging.onMessageOpenedApp.listen((message) => onOpen(message.data));
    _fcm.onTokenRefresh.listen((_) => _checkAndSyncToken());

    // The app was closed and a notification opened it.
    final first = await _fcm.getInitialMessage();
    if (first != null) onOpen(first.data);
  }

  /// Stops alerts for the previous user of this phone. Works as far as the
  /// connection allows, and never blocks signing in or out.
  Future<void> dropToken({String? uid}) async {
    _isDropped = true;
    try {
      if (uid != null) {
        await _ref.read(firestoreServiceProvider).updateFcmToken(uid, null).timeout(const Duration(seconds: 4));
      }
    } catch (e) {
      debugPrint('Clearing the saved push token failed: $e');
    }
    try {
      await _fcm.deleteToken().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('Deleting the push token failed: $e');
    }
  }

  /// Called on first app launch during onboarding
  Future<void> startEarlyPermissionRequest() async {
    print("Requesting early notification permission...");
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      print('User granted permission');
      // Attempt to get text token immediately and save it if user is logged in
      // or at least cache it internally by FCM SDK
      await _checkAndSyncToken();
    } else {
      print('User declined or has not accepted permission');
    }
  }

  Future<void> updateToken(String uid) async {
    _isDropped = false;
    await _checkAndSyncToken(uid: uid);
  }

  Future<void> _checkAndSyncToken({String? uid}) async {
    if (_isDropped) return;
    try {
      String? token = await _fcm.getToken();
      
      // If specific UID provided, sync to that user
      if (uid != null && token != null) {
        await _ref.read(firestoreServiceProvider).updateFcmToken(uid, token);
         print('FCM Token Sync (Explicit UID) for $uid');
      } 
      // Otherwise, if we can find a current user from auth provider, sync
      else if (token != null) {
        final user = _ref.read(authStateProvider).value;
        if (user != null) {
          await _ref.read(firestoreServiceProvider).updateFcmToken(user.uid, token);
          print('FCM Token Sync (Auth Provider) for ${user.uid}');
        }
      }
    } catch (e) {
      print('Error updating token: $e');
    }
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    await showLocalNotification(
        title: notification.title ?? '', body: notification.body ?? '', payload: jsonEncode(message.data));
  }

  Future<void> showLocalNotification({required String title, required String body, String? payload}) async {
    final androidDetails = AndroidNotificationDetails(
      'order_updates_channel',
      'Order Updates',
      channelDescription: 'Get real-time updates for your assignment orders',
      importance: Importance.max,
      priority: Priority.high,
      icon: '@drawable/am_notif_icon',
      largeIcon: const DrawableResourceAndroidBitmap('@drawable/notification_icon'),
      color: const Color(0xFFFFAF00),
      category: AndroidNotificationCategory.status,
      styleInformation: const BigTextStyleInformation(''),
      ticker: 'Order Update',
      vibrationPattern: Int64List.fromList([0, 500, 200, 500]),
      enableLights: true,
      ledColor: const Color(0xFFFFAF00),
      ledOnMs: 1000,
      ledOffMs: 500,
      showWhen: true,
      enableVibration: true,
      playSound: true,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.active,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: payload,
    );
  }

  /// Sends a notification to a specific list of tokens
  /// This typically requires a backend or FCM Server Key.
  Future<void> sendNotification({
    required String targetUserId,
    required String title,
    required String body,
    String? type,
    Map<String, dynamic>? payload,
  }) async {
    // 1. Persist to Firestore (Backend Listener will pick this up and send FCM)
    await _ref.read(firestoreServiceProvider).sendNotification(
      targetUserId: targetUserId,
      title: title,
      body: body,
      type: type,
      payload: payload,
    );
    print('Notification Persisted: $title - $body for $targetUserId');
  }

  Future<void> notifyAdmins({
    required String title, 
    required String body, 
    String? type, 
    Map<String, dynamic>? payload
  }) async {
    await sendNotification(
      targetUserId: 'admin', 
      title: title, 
      body: body,
      type: 'admin_alert', // specific type for admin?
      payload: payload
    );
  }

  Future<void> notifyUser({
    required String userId, 
    required String title, 
    required String body,
    String? type,
    Map<String, dynamic>? payload,
  }) async {
    await sendNotification(
      targetUserId: userId, 
      title: title, 
      body: body,
      type: type,
      payload: payload,
    );
  }
}
