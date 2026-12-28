import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../widgets/in_app_notification.dart';
import 'open_notification.dart';

/// Shows alerts while the app is open, and opens what the user taps.
class NotificationHandler extends ConsumerStatefulWidget {
  final Widget child;
  const NotificationHandler({super.key, required this.child});

  @override
  ConsumerState<NotificationHandler> createState() => _NotificationHandlerState();
}

class _NotificationHandlerState extends ConsumerState<NotificationHandler> {
  StreamSubscription? _alerts;
  AppUser? _user;
  DateTime _lastShown = DateTime.now();

  /// A tap that opened the app, kept until the user has loaded.
  Map<String, dynamic>? _tapped;

  @override
  void initState() {
    super.initState();
    ref.read(notificationServiceProvider).init(onOpen: (data) {
      _tapped = data;
      _openTapped();
    }).catchError((Object e) => debugPrint('Starting notifications failed: $e'));
  }

  @override
  void dispose() {
    _alerts?.cancel();
    super.dispose();
  }

  void _openTapped() {
    final data = _tapped;
    final user = _user;
    if (data == null || user == null || !mounted) return;
    _tapped = null;
    // On a shared phone, an old alert can belong to someone else.
    final target = data['targetUserId'];
    if (target != null && target != user.uid && !(target == 'admin' && user.role == 'admin')) return;
    openNotification(context, ref, role: user.role, type: data['type'], requestId: data['requestId']);
  }

  void _onUser(AppUser? user) {
    final isSame = user?.uid == _user?.uid && user?.role == _user?.role;
    _user = user;
    if (isSame) return;
    _alerts?.cancel();
    if (user == null) return;

    ref.read(notificationServiceProvider).updateToken(user.uid);
    _lastShown = DateTime.now();
    _alerts = ref
        .read(firestoreServiceProvider)
        .getNotificationsStream(user.uid, showAdminNotifications: user.role == 'admin')
        .listen((all) {
      final news = all.where((n) => n.createdAt.isAfter(_lastShown)).toList();
      if (news.isEmpty || !mounted) return;
      _lastShown = news.first.createdAt; // Newest first
      for (final notification in news.reversed) {
        showInAppNotification(
          context,
          notification.title,
          notification.body,
          onTap: () => openNotification(context, ref,
              role: user.role, type: notification.type, requestId: notification.payload?['requestId']),
        );
      }
    }, onError: (Object e) => debugPrint('Notifications stopped: $e'));
    // The home must be on screen before anything opens on top of it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openTapped());
  }

  @override
  Widget build(BuildContext context) {
    // The account must be loaded, not only signed in: a new user has no
    // document to save the push token in yet.
    ref.listen(appUserProvider, (_, next) {
      if (!next.isLoading) _onUser(next.value);
    });
    return widget.child;
  }
}
