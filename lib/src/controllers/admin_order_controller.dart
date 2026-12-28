import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/order_rules.dart';
import '../models/payment_model.dart';
import '../models/request_model.dart';
import '../models/user_model.dart';
import '../models/writer_offer_model.dart';
import '../services/firestore_service.dart';
import '../utils/app_exception.dart';
import '../utils/place.dart';
import 'order_actions.dart';

final adminOrderControllerProvider =
    Provider((ref) => AdminOrderController(ref.watch(firestoreServiceProvider)));

class AdminOrderController extends OrderActions {
  const AdminOrderController(super.db);

  Future<void> verify(String orderId, int? pageCount) async {
    if (pageCount == null || pageCount < 1) throw const AppException('Enter the number of pages.');
    final order = await freshOrder(orderId, (o) => o.canVerify);
    await moveOrder(
      order,
      'verified',
      title: 'Order Verified',
      description: 'We checked your order. Pages: $pageCount',
      notify: {'student'},
      changes: {'pageCount': pageCount, 'isPageCountVerified': true},
    );
  }

  /// Available writers, best match first: same college, then same city, then
  /// handwriting score. The current writer stays in the list so that the price
  /// can be edited.
  static List<AppUser> rankWriters(List<AppUser> writers, AppUser? student, {String? currentWriterId}) {
    return writers.where((w) => w.isAvailable || w.uid == currentWriterId).toList()
      ..sort((a, b) {
        final near = nearness(b, student).compareTo(nearness(a, student));
        return near != 0 ? near : (b.handwriting?.score ?? 0).compareTo(a.handwriting?.score ?? 0);
      });
  }

  /// 2 for the same college, 1 for the same city, otherwise 0.
  static int nearness(AppUser writer, AppUser? student) {
    if (student == null) return 0;
    String college(AppUser user) => user.collegeKey ?? collegeKeyFor(user.collegeId, user.city);
    String city(AppUser user) => placeKey(canonicalCity(user.city));
    if (college(writer).isNotEmpty && college(writer) == college(student)) return 2;
    return city(writer).isNotEmpty && city(writer) == city(student) ? 1 : 0;
  }

  Future<double> suggestedPrice(RequestModel order, AppUser? student) async {
    if (order.budget > 0) return order.budget;
    if (order.quotedTotal > 0) return order.quotedTotal;
    final pricing = await db.getPricing(student?.city ?? 'Default');
    return pricing.estimate(pageType: order.pageType, pageCount: order.pageCount, deadline: order.deadline);
  }

  /// Asks the server to offer this order to the best writers. Restarting a
  /// failed search asks everyone again, for example with higher pay.
  Future<void> findWriter(String orderId, {required double price, required double payout}) async {
    _checkPrice(price, payout);
    final order = await freshOrder(orderId, (o) => o.canFindWriter);
    await db.updateRequest(order.id, {
      'budget': price,
      'finalAmount': price,
      'writerPayout': payout,
      'matching': WriterSearch(id: '${DateTime.now().millisecondsSinceEpoch}', state: 'searching').toMap(),
    });
  }

  static void _checkPrice(double price, double payout) {
    if (price < 1) throw const AppException('Enter the price.');
    if (payout < 1 || payout > price) {
      throw const AppException('The writer\'s pay must be more than zero and not more than the price.');
    }
  }

  /// Assigns or replaces the writer, or edits the price and the writer's pay.
  Future<void> assignWriter(String orderId, String writerId,
      {required double price, required double payout}) async {
    _checkPrice(price, payout);
    final order = await freshOrder(
        orderId, (o) => o.canAssignWriter && (o.canEditPrice || o.budget == price));

    final previousWriterId = order.assignedWriterId;
    final isSameWriter = previousWriterId == writerId;
    final isPaid = order.paidAmount > 0;
    final rupees = '₹${price.toStringAsFixed(0)}';
    await moveOrder(
      order,
      isPaid ? order.status : 'assigned',
      title: isSameWriter ? 'Order Updated' : (previousWriterId == null ? 'Writer Assigned' : 'Writer Changed'),
      description: switch ((isPaid, isSameWriter)) {
        (true, true) => 'The writer\'s pay was updated.',
        (true, false) => 'A new writer is now working on your order. Your price stays the same.',
        (false, true) => 'The price of your order is now $rupees. Please pay to start the work.',
        (false, false) =>
          'A writer has been assigned to your order. Final price: $rupees. Please pay to start the work.',
      },
      notify: {if (!isPaid || !isSameWriter) 'student', 'writer'},
      messages: {
        'writer': isSameWriter
            ? 'The details of your order were updated. Please check it in the app.'
            : isPaid
                ? 'You have a new paid order. Open the app to see the details and start.'
                : 'You have a new order. Please do not start until we tell you that the student has paid.',
      },
      hasWriter: true,
      changes: {
        'assignedWriterId': writerId,
        'budget': price,
        'finalAmount': price,
        'writerPayout': payout,
      },
    );

    // The timeline reaches only the current writer, so tell the old one here.
    if (previousWriterId != null && !isSameWriter) {
      await db.sendNotification(
        targetUserId: previousWriterId,
        title: 'Order given to another writer',
        body: 'Please stop work on order #${order.id.substring(0, 8)}.',
        type: 'order_reassigned',
        payload: {'requestId': order.id},
      );
    }
  }

  /// Records money received outside the app, such as cash or a payment link.
  Future<void> recordManualPayment(String orderId,
      {required double? amount, required String reference, required String adminId}) async {
    final order = await freshOrder(orderId, (o) => o.canRecordPayment);
    if (amount == null || amount <= 0 || amount > order.balanceDue + 1) {
      throw AppException('Enter an amount up to ₹${order.balanceDue.toStringAsFixed(0)}.');
    }
    final startsWork = order.paidAmount == 0;
    await db.recordPayment(
      order.id,
      PaymentTransaction(
        transactionId: reference.isEmpty ? 'manual' : reference,
        orderId: 'manual',
        amount: amount,
        status: 'success',
        method: 'manual',
        timestamp: DateTime.now(),
        metadata: {'recordedBy': adminId},
      ),
      buildStep(
        order,
        order.statusAfterPayment(amount),
        title: 'Payment Received',
        description: 'We received ₹${amount.toStringAsFixed(0)}.',
        notify: {'student', if (startsWork) 'writer'},
        messages: {if (startsWork) 'writer': 'The student has paid. You can start work now.'},
      ),
      clearsBalance: order.balanceDue - amount < 1,
    );
  }

  Future<void> setDeliveryTime(RequestModel order, String time) async {
    if (time.trim().isEmpty) throw const AppException('Enter the delivery time.');
    await db.updateRequest(order.id, {'estimatedDeliveryTime': time.trim()});
    // This is not a status change, so there is no timeline step to notify from.
    await db.sendNotification(
      targetUserId: order.studentId,
      title: 'Delivery Update',
      body: 'Estimated delivery: ${time.trim()}',
      type: 'delivery_update',
      payload: {'requestId': order.id},
    );
  }

  Future<void> complete(String orderId) async {
    final order = await freshOrder(orderId, (o) => o.canComplete);
    await moveOrder(
      order,
      'completed',
      title: 'Order Completed',
      description: 'Order delivered and completed.',
      notify: {'student', 'writer'},
      changes: {'deliveryCompletedAt': DateTime.now().millisecondsSinceEpoch},
    );
  }

  Future<void> cancel(String orderId, String reason) async {
    final order = await freshOrder(orderId, (o) => !o.isClosed);
    final refund = order.paidAmount > 0 ? ' We will refund ₹${order.paidAmount.toStringAsFixed(0)}.' : '';
    await moveOrder(
      order,
      'cancelled',
      title: 'Order Cancelled',
      description: 'Cancelled by AssignMates. Reason: $reason.$refund',
      notify: {'student', 'writer'},
      messages: {'writer': 'This order was cancelled. Please stop work.'},
      changes: {'cancelledBy': 'admin', 'cancellationReason': reason},
    );
  }

  /// Notes that a refund was sent. This does not move any money.
  Future<void> markRefunded(String orderId) async {
    final order = await freshOrder(orderId, (o) => o.needsRefund);
    await moveOrder(
      order,
      'cancelled',
      title: 'Refund Sent',
      description: 'We have refunded ₹${order.paidAmount.toStringAsFixed(0)}.',
      notify: {'student'},
      changes: {'paymentStatus': 'refunded'},
    );
  }
}
