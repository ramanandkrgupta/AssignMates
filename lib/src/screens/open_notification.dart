import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/navigation_provider.dart';
import '../services/firestore_service.dart';
import 'admin/admin_orders_screen.dart';
import 'admin/writer_applications_screen.dart';
import 'common/order_chat_screen.dart';
import 'writer/writer_application_screen.dart';

/// Goes to what a notification is about: the chat, the order, the offers or a
/// writer application. [role] is the role of the signed-in user.
Future<void> openNotification(BuildContext context, WidgetRef ref,
    {required String role, String? type, String? requestId}) async {
  final navigator = Navigator.of(context);
  void push(Widget screen) => navigator.push(MaterialPageRoute(builder: (_) => screen));
  final isAdmin = role == 'admin';

  if (type == 'writer_application') {
    navigator.popUntil((route) => route.isFirst);
    return push(isAdmin ? const WriterApplicationsScreen() : const WriterApplicationScreen());
  }
  if (requestId == null) return;
  if (type == 'chat_message') {
    try {
      final order = await ref.read(firestoreServiceProvider).getRequest(requestId);
      if (order != null && navigator.mounted) {
        navigator.popUntil((route) => route.isFirst);
        return push(OrderChatScreen(request: order, role: role));
      }
    } catch (e) {
      debugPrint('Opening the chat failed: $e'); // Not on this order any more.
    }
  }
  if (!navigator.mounted) return;
  navigator.popUntil((route) => route.isFirst);
  if (isAdmin) return push(AdminOrdersScreen(orderId: requestId));
  // The Orders tab, which also shows a writer's open offers.
  final tab = role == 'writer' ? writerTabIndexProvider : homeTabIndexProvider;
  ref.read(tab.notifier).state = 1;
}
