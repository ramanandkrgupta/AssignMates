import 'package:assignmates/src/controllers/admin_order_controller.dart';
import 'package:assignmates/src/controllers/writer_controller.dart';
import 'package:assignmates/src/models/writer_offer_model.dart';
import 'package:assignmates/src/utils/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

void main() {
  test('starting a search saves the price, the pay and a new search', () async {
    final db = FakeFirestoreService(order: makeOrder(status: 'verified', writer: null, budget: 0));
    await AdminOrderController(db).findWriter('order-0001', price: 300, payout: 200);
    expect(db.changes['budget'], 300);
    expect(db.changes['writerPayout'], 200);
    expect(db.changes['matching'], containsPair('state', 'searching'));
    expect(db.changes.containsKey('status'), isFalse);
  });

  test('a search needs a verified order with no writer and no running search', () async {
    for (final order in [
      makeOrder(status: 'created', writer: null),
      makeOrder(status: 'assigned'),
      makeOrder(status: 'verified', writer: null, matching: const WriterSearch(id: '1', state: 'searching')),
    ]) {
      final db = FakeFirestoreService(order: order);
      await expectLater(AdminOrderController(db).findWriter('order-0001', price: 300, payout: 200),
          throwsA(isA<AppException>()));
      expect(db.changes, isEmpty);
    }
  });

  test('the writer must earn something, and not more than the price', () async {
    final db = FakeFirestoreService(order: makeOrder(status: 'verified', writer: null));
    for (final payout in [0.0, 301.0]) {
      await expectLater(AdminOrderController(db).findWriter('order-0001', price: 300, payout: payout),
          throwsA(isA<AppException>()));
    }
  });

  test('an offer can be answered only while it is open', () async {
    final db = FakeFirestoreService();
    final end = DateTime(2027, 1, 1, 10);
    final offer = WriterOffer(
        id: 'f1', pageCount: 5, pageType: 'A4', deadline: DateTime(2027, 1, 3), payout: 100, expiresAt: end);
    final writer = makeWriterController(db);
    await expectLater(writer.answerOffer(offer, accept: true, now: end), throwsA(isA<AppException>()));
    expect(db.answers, isEmpty);
    await writer.answerOffer(offer, accept: true, now: end.subtract(const Duration(seconds: 1)));
    expect(db.answers, {'f1': true});
  });
}

WriterController makeWriterController(FakeFirestoreService db) => WriterController(db, FakeUploads());
