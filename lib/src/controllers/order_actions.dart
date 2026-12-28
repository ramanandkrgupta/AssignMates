import '../models/request_model.dart';
import '../models/timeline_step.dart';
import '../services/firestore_service.dart';
import '../utils/app_exception.dart';

/// Shared by the controllers that change an order.
abstract class OrderActions {
  final FirestoreService db;
  const OrderActions(this.db);

  /// Reads the latest order and checks that the action is still allowed. The
  /// screen may be showing an order that someone else has just changed.
  Future<RequestModel> freshOrder(String orderId, bool Function(RequestModel) isAllowed) async {
    final order = await db.getRequest(orderId);
    if (order == null || !isAllowed(order)) {
      throw const AppException('This order has changed. Please check it and try again.');
    }
    return order;
  }

  /// Moves [order] to [status] and records it in the timeline. The roles in
  /// [notify] get a push; [messages] gives a role its own wording.
  Future<void> moveOrder(
    RequestModel order,
    String status, {
    required String title,
    required String description,
    Set<String> notify = const {},
    Map<String, String> messages = const {},
    Map<String, dynamic>? changes,
    bool hasWriter = false,
  }) {
    return db.updateRequestStatusWithStep(
      order.id,
      status,
      buildStep(order, status,
          title: title, description: description, notify: notify, messages: messages, hasWriter: hasWriter),
      additionalData: changes,
    );
  }

  TimelineStep buildStep(
    RequestModel order,
    String status, {
    required String title,
    required String description,
    Set<String> notify = const {},
    Map<String, String> messages = const {},
    bool hasWriter = false,
  }) {
    return TimelineStep(
      status: status,
      title: title,
      description: description,
      timestamp: DateTime.now(),
      roleMessages: messages,
      notificationsSent: {
        for (final role in notify)
          // Without a writer, the message would reach whoever is assigned later.
          if (role != 'writer' || hasWriter || order.assignedWriterId != null) role: false,
      },
    );
  }
}
