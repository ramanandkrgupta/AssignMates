import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/order_rules.dart';
import '../models/payment_model.dart';
import '../models/request_model.dart';
import '../services/cloudinary_service.dart';
import '../services/firestore_service.dart';
import '../utils/contact_filter.dart';
import '../utils/app_exception.dart';
import 'order_actions.dart';

final studentOrderControllerProvider = Provider(
    (ref) => StudentOrderController(ref.watch(firestoreServiceProvider), cloudinaryServiceProvider));

/// What the student filled in on the create-order screen.
class OrderDraft {
  final String instructions;
  final DateTime deadline;
  final String pageType;
  final int pageCount;

  /// The estimate the student saw. It is saved, so the price cannot creep up.
  final double quotedPrice;
  final List<PlatformFile> pdfs;
  final List<PlatformFile> images;
  final List<PlatformFile> videos;
  final List<String> voiceNotePaths;

  const OrderDraft({
    required this.instructions,
    required this.deadline,
    required this.pageType,
    required this.pageCount,
    this.quotedPrice = 0,
    this.pdfs = const [],
    this.images = const [],
    this.videos = const [],
    this.voiceNotePaths = const [],
  });
}

class StudentOrderController extends OrderActions {
  final CloudinaryService _uploads;

  const StudentOrderController(super.db, this._uploads);

  /// Uploads the files and creates the order. If any upload fails, no order is
  /// created.
  Future<void> placeOrder(String studentId, OrderDraft draft) async {
    final student = await db.getUser(studentId);
    if ((student?.phoneNumber ?? '').isEmpty || (student?.location ?? '').isEmpty) {
      throw const AppException('Please add your mobile number and location.');
    }
    if (draft.instructions.isEmpty) {
      throw const AppException('Please provide instructions for your order.');
    }
    final area = [student?.collegeId, student?.city].nonNulls.join(', ');
    // The writer reads both.
    _rejectContactInfo(draft.instructions);
    _rejectContactInfo(area);

    final voiceNotes = [
      for (final path in draft.voiceNotePaths)
        await _uploads.uploadRecording(path: path, folder: 'requests/audio'),
    ];
    final urls = [
      ...await _uploadAll(draft.pdfs, 'requests/pdfs'),
      ...await _uploadAll(draft.images, 'requests/images'),
      ...await _uploadAll(draft.videos, 'requests/videos'),
      ...voiceNotes,
    ];

    final order = RequestModel(
      id: db.newRequestId(),
      studentId: studentId,
      instructions: draft.instructions,
      deadline: draft.deadline,
      budget: 0,
      status: 'created',
      attachmentUrls: urls,
      mediaUrls: const {},
      voiceNoteUrl: voiceNotes.firstOrNull,
      pageType: draft.pageType,
      pageCount: draft.pageCount,
      quotedPrice: draft.quotedPrice,
      quotedPages: draft.pageCount,
      createdAt: DateTime.now(),
      deliveryArea: area,
    );
    await db.createRequest(order.copyWithTimeline([
      buildStep(
        order,
        'created',
        title: 'Order Created',
        description: 'We have received your order and will check it soon.',
        notify: {'student', 'admin'},
        messages: {'admin': 'New order: ${draft.pageCount} pages from ${student?.city ?? 'unknown city'}.'},
      ),
    ]));
  }

  Future<List<String>> _uploadAll(List<PlatformFile> files, String folder) async =>
      [for (final file in files) await _uploads.uploadFile(file: file, folder: folder)];

  /// Saves a payment that Razorpay reported as successful.
  Future<void> recordPayment(
    String orderId, {
    required double amount,
    required String paymentId,
    String? razorpayOrderId,
    String? signature,
  }) async {
    // No status check here: the money has been taken, so it must be recorded.
    final order = await freshOrder(orderId, (_) => true);
    final wasCancelled = order.status == 'cancelled';
    final startsWork = order.paidAmount == 0 && !wasCancelled;
    final paid = '₹${amount.toStringAsFixed(0)}';

    await db.recordPayment(
      order.id,
      // Never add the student's details here: the writer can read the order.
      PaymentTransaction(
        transactionId: paymentId,
        orderId: razorpayOrderId ?? 'unknown_oid',
        signature: signature,
        amount: amount,
        status: 'success',
        method: 'razorpay',
        timestamp: DateTime.now(),
      ),
      buildStep(
        order,
        order.statusAfterPayment(amount),
        title: wasCancelled ? 'Paid After Cancellation' : 'Payment Received',
        description: wasCancelled
            ? 'We received $paid for a cancelled order. Our team will arrange your refund.'
            : 'We received $paid. ${startsWork ? 'Your writer can start now.' : 'Your order will be delivered soon.'}',
        notify: {'student', 'admin', if (startsWork) 'writer'},
        messages: {
          if (wasCancelled) 'admin': 'Refund needed: $paid was paid after this order was cancelled.',
          if (startsWork) 'writer': 'The student has paid. You can start work now.',
        },
      ),
      clearsBalance: order.balanceDue - amount < 1,
    );
  }

  Future<void> acceptWork(String orderId) async {
    final order = await freshOrder(orderId, (o) => o.status == 'review_pending');
    await moveOrder(
      order,
      order.statusAfterAcceptingProof,
      title: 'Work Accepted',
      description: order.balanceDue > 0
          ? 'The student accepted the work. The remaining payment is due.'
          : 'The student accepted the work. It is ready for delivery.',
      notify: {'admin', 'writer'},
      messages: {'writer': 'The student accepted your work.'},
    );
  }

  Future<void> requestCorrection(String orderId, String note) async {
    final text = note.trim();
    if (text.isEmpty) throw const AppException('Please describe the correction.');
    _rejectContactInfo(text);
    final order = await freshOrder(orderId, (o) => o.canRequestCorrection);
    await moveOrder(
      order,
      'in_progress',
      title: 'Correction Requested',
      description: 'The student asked for a correction: $text',
      notify: {'admin', 'writer'},
      changes: {'revisionNote': text, 'revisionCount': order.revisionCount + 1},
    );
  }

  Future<void> cancel(String orderId, String reason) async {
    final order = await freshOrder(orderId, (o) => o.canStudentCancel);
    await moveOrder(
      order,
      'cancelled',
      title: 'Order Cancelled',
      description: 'Cancelled by you. Reason: $reason',
      notify: {'admin', 'writer'},
      messages: {
        'admin': 'Cancelled by the student. Reason: $reason',
        'writer': 'This order was cancelled. Please stop work.',
      },
      changes: {'cancelledBy': 'user', 'cancellationReason': reason},
    );
  }

  static void _rejectContactInfo(String text) {
    if (containsContactInfo(text)) throw const AppException(contactInfoMessage);
  }
}
