import 'package:assignmates/src/controllers/writer_controller.dart';
import 'package:assignmates/src/models/request_model.dart';
import 'package:assignmates/src/models/writer_offer_model.dart';
import 'package:assignmates/src/screens/admin/needs_action_list.dart';
import 'package:assignmates/src/services/firestore_service.dart';
import 'package:assignmates/src/widgets/offer_list.dart';
import 'package:assignmates/src/widgets/refund_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

void main() {
  Future<void> show(WidgetTester tester, FakeFirestoreService db, Widget child) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        firestoreServiceProvider.overrideWithValue(db),
        writerControllerProvider.overrideWithValue(WriterController(db, FakeUploads())),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ));
    await tester.pump();
  }

  WriterOffer offer(String id, Duration left, {String? response}) => WriterOffer(
      id: id,
      pageCount: 12,
      pageType: 'A4',
      deadline: DateTime(2027, 1, 3),
      payout: 240,
      expiresAt: DateTime.now().add(left),
      response: response);

  testWidgets('a writer sees open offers and can accept', (tester) async {
    final db = FakeFirestoreService()
      ..offers = [offer('open', const Duration(minutes: 9)), offer('ended', const Duration(minutes: -1))];
    await show(tester, db, const SingleChildScrollView(child: OfferList(writerId: 'w')));
    expect(find.text('Earn ₹240'), findsOneWidget);
    await tester.tap(find.text('ACCEPT'));
    await tester.pump();
    expect(db.answers, {'open': true});
    expect(tester.takeException(), isNull);
  });

  testWidgets('an answered offer has no buttons', (tester) async {
    final db = FakeFirestoreService()..offers = [offer('x', const Duration(minutes: 5), response: 'accept')];
    await show(tester, db, const SingleChildScrollView(child: OfferList(writerId: 'w')));
    expect(find.text('ACCEPT'), findsNothing);
    expect(find.text('Checking if you were first…'), findsOneWidget);
  });

  testWidgets('To do warns when the service is down and opens the order', (tester) async {
    RequestModel? opened;
    final order = makeOrder(status: 'verified', writer: null, deadline: DateTime.now().add(const Duration(days: 5)));
    final db = FakeFirestoreService()..serviceAliveAt = DateTime.now().subtract(const Duration(hours: 1));
    await show(tester, db, NeedsActionList(orders: [order], onOpen: (o) => opened = o));
    expect(find.text('Notification service is not running'), findsOneWidget);
    await tester.tap(find.text('Find a writer'));
    expect(opened, order);
  });

  testWidgets('a refund can be marked as sent only while it is due', (tester) async {
    final due = makeOrder(status: 'cancelled', paid: 100);
    final db = FakeFirestoreService(order: due);
    await show(tester, db, RefundStatus(request: due));
    await tester.tap(find.text('Mark as refunded'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, refunded'));
    await tester.pumpAndSettle();
    expect(db.changes['paymentStatus'], 'refunded');

    await show(tester, db, RefundStatus(request: makeOrder(status: 'cancelled', paid: 100, paymentStatus: 'refunded')));
    expect(find.text('Mark as refunded'), findsNothing);
    expect(find.text('Refunded'), findsOneWidget);
  });

  testWidgets('To do shows no warning when the service is running', (tester) async {
    final db = FakeFirestoreService()..serviceAliveAt = DateTime.now();
    await show(tester, db, NeedsActionList(orders: const [], onOpen: (_) {}));
    expect(find.text('Notification service is not running'), findsNothing);
    expect(find.textContaining('No orders need you'), findsOneWidget);
  });
}
