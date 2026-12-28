import 'package:assignmates/src/models/order_alerts.dart';
import 'package:assignmates/src/models/request_model.dart';
import 'package:assignmates/src/models/writer_offer_model.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

void main() {
  // Orders are created on 1 January and due on 10 January.
  final soon = DateTime(2027, 1, 1, 1);
  String? alert(RequestModel order, [DateTime? now]) => alertsFor([order], now ?? soon).firstOrNull?.text;

  test('orders that are moving need nobody', () {
    expect(alert(makeOrder(status: 'assigned')), isNull);
    expect(alert(makeOrder(status: 'in_progress', paid: 100)), isNull);
    expect(alert(makeOrder(status: 'completed', paid: 100), DateTime(2028)), isNull);
    expect(
        alert(makeOrder(status: 'verified', writer: null, matching: const WriterSearch(id: '1', state: 'searching'))),
        isNull);
  });

  test('each problem has its own alert', () {
    final later = DateTime(2027, 1, 1, 13);
    expect(alert(makeOrder(status: 'created', writer: null)), 'Check the new order');
    expect(alert(makeOrder(status: 'verified', writer: null)), 'Find a writer');
    expect(
        alert(makeOrder(status: 'verified', writer: null, matching: const WriterSearch(id: '1', state: 'needs_admin'))),
        contains('No writer accepted'));
    expect(alert(makeOrder(status: 'assigned'), later), contains('not paid'));
    expect(alert(makeOrder(status: 'review_pending', paid: 100), later), contains('not checked the proof'));
    expect(alert(makeOrder(status: 'payment_remaining_pending', paid: 50), later), contains('₹50'));
    expect(alert(makeOrder(status: 'in_progress', paid: 100, revisions: 2)), contains('Corrected 2 times'));
    expect(alert(makeOrder(status: 'in_progress', paid: 100), DateTime(2027, 1, 9, 12)), contains('no proof yet'));
    expect(alert(makeOrder(status: 'delivering', paid: 100)), contains('delivery'));
    expect(alert(makeOrder(status: 'cancelled', paid: 100)), 'Send refund: ₹100');
  });

  test('urgent alerts come first, then the nearest deadline', () {
    final orders = [
      makeOrder(status: 'verified', writer: null, deadline: DateTime(2027, 1, 9)),
      makeOrder(status: 'verified', writer: null, deadline: DateTime(2027, 1, 5)),
      makeOrder(status: 'cancelled', paid: 100, deadline: DateTime(2027, 1, 20)),
    ];
    expect(alertsFor(orders, soon).map((a) => a.order.deadline.day), [20, 5, 9]);
  });

  test('a search survives saving and loading', () {
    final order = makeOrder(matching: const WriterSearch(id: '7', state: 'found', round: 2, asked: 9));
    final loaded = RequestModel.fromMap(order.toMap()).matching!;
    expect([loaded.id, loaded.state, loaded.round, loaded.asked], ['7', 'found', 2, 9]);
    expect(RequestModel.fromMap(makeOrder().toMap()).matching, isNull);
  });
}
