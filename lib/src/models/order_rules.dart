import 'request_model.dart';

/// What may happen to an order in each status. firestore.rules enforces the
/// same moves on the server; change both together.
extension OrderRules on RequestModel {
  static const _awaitingPayment = ['assigned', 'payment_pending'];

  bool get isClosed => status == 'completed' || status == 'cancelled';

  /// Rupees still to pay. Differences under one rupee count as paid.
  double get balanceDue {
    final due = budget - paidAmount;
    return due < 1 ? 0 : due;
  }

  /// The student's estimate, adjusted when an admin corrected the page count.
  /// Our own delay never makes it more expensive. 0 when there was no estimate.
  double get quotedTotal => quotedPages < 1 ? quotedPrice : quotedPrice / quotedPages * pageCount;

  bool get canVerify => status == 'created';

  bool get canStudentCancel =>
      paidAmount == 0 && ['created', 'verified', ..._awaitingPayment].contains(status);

  /// `in_progress` is included for older orders that were started unpaid.
  bool get needsFirstPayment =>
      budget > 0 && paidAmount == 0 && [..._awaitingPayment, 'in_progress'].contains(status);

  bool get canWriterSubmitProof => status == 'in_progress' && paidAmount > 0;

  bool get canRequestCorrection => status == 'review_pending' && paidAmount > 0;

  bool get needsRefund => status == 'cancelled' && paidAmount > 0 && paymentStatus != 'refunded';

  bool get canAssignWriter => ['created', 'verified', ..._awaitingPayment, 'in_progress'].contains(status);

  /// A new search can start when there is none, or when the last one failed.
  bool get canFindWriter => status == 'verified' && assignedWriterId == null && !isSearchingWriter;

  bool get isSearchingWriter => status == 'verified' && matching?.state == 'searching';

  /// The price is fixed once the student has paid anything.
  bool get canEditPrice => paidAmount == 0;

  bool get canComplete => status == 'delivering' && balanceDue == 0;

  bool get canRecordPayment => !isClosed && balanceDue > 0;

  String statusAfterPayment(double amount) {
    if (_awaitingPayment.contains(status)) return 'in_progress';
    if (status == 'payment_remaining_pending' && balanceDue - amount < 1) return 'delivering';
    return status;
  }

  String get statusAfterAcceptingProof => balanceDue > 0 ? 'payment_remaining_pending' : 'delivering';
}
