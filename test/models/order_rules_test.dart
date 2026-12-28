import 'package:assignmates/src/models/handwriting_model.dart';
import 'package:assignmates/src/models/order_rules.dart';
import 'package:assignmates/src/models/pricing_model.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

void main() {
  test('an unpaid order cannot move on', () {
    final started = makeOrder(status: 'in_progress');
    expect(started.canWriterSubmitProof, isFalse);
    expect(started.needsFirstPayment, isTrue, reason: 'the pay button must not disappear');
    expect(makeOrder(status: 'delivering').canComplete, isFalse);
    expect(makeOrder(status: 'delivering', paid: 100).canComplete, isTrue);
  });

  test('payments move the order only when they should', () {
    expect(makeOrder().statusAfterPayment(50), 'in_progress');
    expect(makeOrder(status: 'payment_remaining_pending', paid: 50).statusAfterPayment(50), 'delivering');
    expect(makeOrder(status: 'payment_remaining_pending', paid: 50).statusAfterPayment(20),
        'payment_remaining_pending');
    expect(makeOrder(status: 'cancelled').statusAfterPayment(100), 'cancelled');
  });

  test('accepting the proof asks for any unpaid balance', () {
    expect(makeOrder(paid: 50).statusAfterAcceptingProof, 'payment_remaining_pending');
    expect(makeOrder(paid: 100).statusAfterAcceptingProof, 'delivering');
  });

  test('verify, cancel and price edits stop at the right time', () {
    expect(makeOrder(status: 'created').canVerify, isTrue);
    expect(makeOrder().canVerify, isFalse);
    expect(makeOrder().canStudentCancel, isTrue);
    expect(makeOrder(paid: 50).canStudentCancel, isFalse);
    expect(makeOrder(paid: 50).canEditPrice, isFalse);
    expect(makeOrder(status: 'review_pending', paid: 50).canAssignWriter, isFalse);
  });

  test('price includes the short-deadline surcharge', () {
    final pricing = PricingModel.defaultPricing();
    final now = DateTime(2027);
    double price(int days, [String type = 'A4']) => pricing.estimate(
        pageType: type, pageCount: 10, deadline: now.add(Duration(days: days)), now: now);
    expect(price(10), 40);
    expect(price(2), 50); // 3 days or fewer, counting today
    expect(price(1), 60);
    expect(price(0), 70);
    expect(price(0, 'EdSheet'), 2300);
  });

  test('handwriting score weighs legibility most', () {
    HandwritingReview review(int l, int c, int n, int s) =>
        HandwritingReview(legibility: l, consistency: c, neatness: n, spacing: s);
    expect(review(5, 5, 5, 5).grade, 'A');
    expect(review(1, 1, 1, 1).grade, 'D');
    expect(review(5, 1, 1, 1).score, greaterThan(review(1, 5, 1, 1).score));
  });
}
