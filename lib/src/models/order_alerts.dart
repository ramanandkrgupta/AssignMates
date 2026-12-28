import 'order_rules.dart';
import 'request_model.dart';

/// Something an admin has to do. [isUrgent] ones come first.
class OrderAlert {
  final RequestModel order;
  final String text;
  final bool isUrgent;

  const OrderAlert(this.order, this.text, {this.isUrgent = false});
}

/// The one most important alert for each order that needs a person.
List<OrderAlert> alertsFor(List<RequestModel> orders, DateTime now) {
  final alerts = [for (final order in orders) _alertFor(order, now)].nonNulls.toList();
  alerts.sort((a, b) {
    if (a.isUrgent != b.isUrgent) return a.isUrgent ? -1 : 1;
    return a.order.deadline.compareTo(b.order.deadline);
  });
  return alerts;
}

OrderAlert? _alertFor(RequestModel order, DateTime now) {
  if (order.needsRefund) {
    return OrderAlert(order, 'Send refund: ₹${order.paidAmount.toStringAsFixed(0)}', isUrgent: true);
  }
  if (order.isClosed) return null;

  final timeLeft = order.deadline.difference(now);
  final waiting = now.difference(order.timeline.isEmpty ? order.createdAt : order.timeline.last.timestamp);
  if (timeLeft.isNegative) return OrderAlert(order, 'Deadline passed', isUrgent: true);
  if (order.canVerify) return OrderAlert(order, 'Check the new order', isUrgent: timeLeft.inHours < 24);
  if (order.canFindWriter) {
    return order.matching?.state == 'needs_admin'
        ? OrderAlert(order, 'No writer accepted. Raise the pay or choose a writer.', isUrgent: true)
        : OrderAlert(order, 'Find a writer', isUrgent: timeLeft.inHours < 24);
  }
  if (order.status == 'in_progress' && timeLeft.inHours < 24) {
    return OrderAlert(order, 'Due within a day, no proof yet', isUrgent: true);
  }
  if (order.revisionCount >= 2 && order.status == 'in_progress') {
    return OrderAlert(order, 'Corrected ${order.revisionCount} times. Check with both sides.');
  }
  if (order.needsFirstPayment && waiting.inHours >= 12) return OrderAlert(order, 'Student has not paid for 12 hours');
  if (order.status == 'review_pending' && waiting.inHours >= 12) {
    return OrderAlert(order, 'Student has not checked the proof for 12 hours');
  }
  if (order.status == 'payment_remaining_pending' && waiting.inHours >= 12) {
    return OrderAlert(order, 'Remaining ₹${order.balanceDue.toStringAsFixed(0)} not paid for 12 hours');
  }
  if (order.status == 'delivering') return OrderAlert(order, 'Arrange or confirm delivery');
  return null;
}
