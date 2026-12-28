import 'package:assignmates/src/controllers/admin_order_controller.dart';
import 'package:assignmates/src/controllers/chat_controller.dart';
import 'package:assignmates/src/controllers/student_order_controller.dart';
import 'package:assignmates/src/controllers/writer_controller.dart';
import 'package:assignmates/src/models/chat_message_model.dart';
import 'package:assignmates/src/models/handwriting_model.dart';
import 'package:assignmates/src/models/user_model.dart';
import 'package:assignmates/src/utils/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

final throwsAppException = throwsA(isA<AppException>());

AppUser person(String uid, {String? college, String? city, bool available = true, int? hand}) => AppUser(
      uid: uid,
      collegeId: college,
      city: city,
      isAvailable: available,
      phoneNumber: '1',
      location: 'Hostel 4',
      createdAt: DateTime(2027),
      handwriting: hand == null
          ? null
          : HandwritingReview(legibility: hand, consistency: hand, neatness: hand, spacing: hand),
    );

void main() {
  late FakeFirestoreService db;
  late FakeUploads uploads;
  late StudentOrderController student;
  late AdminOrderController admin;
  late WriterController writer;

  setUp(() {
    db = FakeFirestoreService(order: makeOrder());
    uploads = FakeUploads();
    student = StudentOrderController(db, uploads);
    admin = AdminOrderController(db);
    writer = WriterController(db, uploads);
  });

  group('placing an order', () {
    OrderDraft draft({String instructions = 'Use blue pen', List<String> images = const []}) => OrderDraft(
          instructions: instructions,
          deadline: DateTime(2027, 1, 10),
          pageType: 'A4',
          pageCount: 10,
          images: images.map(file).toList(),
          voiceNotePaths: const ['one', 'two'],
        );

    setUp(() => db
      ..order = null
      ..user = person('student1', college: 'SGSITS', city: 'Indore'));

    test('saves every file and only the area, not the address', () async {
      await student.placeOrder('student1', draft(images: ['a.jpg']));
      expect(db.order!.attachmentUrls, hasLength(3));
      expect(db.order!.deliveryArea, 'SGSITS, Indore');
      expect(db.order!.toMap().toString(), isNot(contains('Hostel 4')));
      expect(db.order!.timeline.single.notificationsSent, {'student': false, 'admin': false});
    });

    test('is not created when an upload fails', () async {
      uploads.failOn = 'b.jpg';
      await expectLater(student.placeOrder('student1', draft(images: ['a.jpg', 'b.jpg'])), throwsAppException);
      expect(db.order, isNull);
    });

    test('refuses contact details and empty instructions', () async {
      await expectLater(student.placeOrder('student1', draft(instructions: 'call 9876543210')), throwsAppException);
      await expectLater(student.placeOrder('student1', draft(instructions: '')), throwsAppException);
      expect(db.order, isNull);
    });
  });

  group('payment', () {
    Future<void> pay(double amount) => student.recordPayment('o', amount: amount, paymentId: 'pay_1');

    test('first payment starts the work and tells the writer, without the price', () async {
      await pay(50);
      expect(db.step!.status, 'in_progress');
      expect(db.step!.notificationsSent.keys, containsAll(['student', 'admin', 'writer']));
      expect(db.step!.roleMessages['writer'], isNot(contains('50')));
      expect(db.clearsBalance, isFalse);
      expect(db.payment!.metadata, isEmpty, reason: 'the writer can read payments');
    });

    test('for an order cancelled meanwhile is kept, and an admin is told to refund', () async {
      db.order = makeOrder(status: 'cancelled');
      await pay(100);
      expect(db.payment!.amount, 100);
      expect(db.step!.status, 'cancelled');
      expect(db.step!.roleMessages['admin'], contains('Refund'));
      expect(db.step!.notificationsSent.containsKey('writer'), isFalse);
    });

    test('recorded by an admin cannot exceed the balance', () async {
      db.order = makeOrder(paid: 50, status: 'payment_remaining_pending');
      Future<void> record(double? amount) =>
          admin.recordManualPayment('o', amount: amount, reference: '', adminId: 'admin1');
      await expectLater(record(60), throwsAppException);
      await expectLater(record(null), throwsAppException);
      await record(50);
      expect(db.step!.status, 'delivering');
    });
  });

  group('student actions', () {
    test('cancelling tells the writer to stop', () async {
      await student.cancel('o', 'Changed my mind');
      expect(db.changes['status'], 'cancelled');
      expect(db.step!.notificationsSent['writer'], isFalse);
    });

    test('without a writer, nothing is queued for one', () async {
      db.order = makeOrder(status: 'created', writer: null);
      await student.cancel('o', 'Changed my mind');
      expect(db.step!.notificationsSent.containsKey('writer'), isFalse);
    });

    test('a paid order cannot be cancelled by the student', () async {
      db.order = makeOrder(status: 'in_progress', paid: 50);
      await expectLater(student.cancel('o', 'x'), throwsAppException);
    });

    test('a correction goes back to the writer and cannot carry contact details', () async {
      db.order = makeOrder(status: 'review_pending', paid: 50);
      await expectLater(student.requestCorrection('o', 'my number 9876543210'), throwsAppException);
      await student.requestCorrection('o', 'Redo page 4');
      expect(db.changes, {'status': 'in_progress', 'revisionNote': 'Redo page 4', 'revisionCount': 1});
    });
  });

  group('writer proof', () {
    test('needs a payment and at least one photo', () async {
      await expectLater(writer.submitProof('o', [file('a.jpg')]), throwsAppException);
      db.order = makeOrder(status: 'in_progress', paid: 50);
      await expectLater(writer.submitProof('o', []), throwsAppException);
      await writer.submitProof('o', [file('a.jpg')]);
      expect(db.changes['status'], 'review_pending');
    });

    test('is not submitted if the order was cancelled during the upload', () async {
      db.order = makeOrder(status: 'in_progress', paid: 50);
      uploads.onUpload = () => db.order = makeOrder(status: 'cancelled', paid: 50);
      await expectLater(writer.submitProof('o', [file('a.jpg')]), throwsAppException);
      expect(db.step, isNull);
    });
  });

  group('admin actions', () {
    test('verifying late does not move an order back', () async {
      await expectLater(admin.verify('o', 5), throwsAppException);
      expect(db.step, isNull);
    });

    test('replacing a writer on a paid order keeps the status and tells the old writer', () async {
      db.order = makeOrder(status: 'in_progress', paid: 50);
      await admin.assignWriter('o', 'writer2', price: 100, payout: 60);
      expect(db.changes['status'], 'in_progress');
      expect(db.changes['assignedWriterId'], 'writer2');
      expect(db.notified, ['writer1']);
      await expectLater(admin.assignWriter('o', 'writer2', price: 120, payout: 60), throwsAppException);
    });

    test('the writer is never told the student\'s price', () async {
      db.order = makeOrder(status: 'verified', writer: null, budget: 0);
      await admin.assignWriter('o', 'writer1', price: 777, payout: 500);
      expect(db.step!.roleMessages['writer'], isNot(contains('777')));
      expect(db.step!.notificationsSent['writer'], isFalse);
      await expectLater(admin.assignWriter('o', 'writer1', price: 100, payout: 200), throwsAppException);
    });

    test('an unpaid order cannot be completed', () async {
      db.order = makeOrder(status: 'delivering', paid: 50);
      await expectLater(admin.complete('o'), throwsAppException);
    });

    test('ranks same college, then same city, then handwriting', () {
      final ranked = AdminOrderController.rankWriters([
        person('far', city: 'Bhopal', hand: 5),
        person('city', city: 'indore ', hand: 3),
        person('cityBetter', city: 'Indore', hand: 5),
        person('college', college: 'sgsits', city: 'Indore'),
        person('off', college: 'SGSITS', available: false),
      ], person('s', college: 'SGSITS', city: 'Indore'));
      expect(ranked.map((w) => w.uid), ['college', 'cityBetter', 'city', 'far']);
    });
  });

  group('chat', () {
    const viewer = ChatViewer('student1', 'student');
    ChatMessage message(String id, {String role = 'writer', String status = 'delivered'}) => ChatMessage(
        id: id, senderId: '${role}1', senderRole: role, text: id, createdAt: DateTime(2027), status: status);

    test('blocks contact details before sending', () async {
      final chat = ChatController(db);
      await expectLater(chat.send('o', viewer, 'my insta id is x'), throwsAppException);
      await chat.send('o', viewer, ' Please use blue pen ');
      expect(db.chat, ['Please use blue pen']);
    });

    test('shows a message once and never a name', () {
      final merged = ChatController.merge([message('a')], [message('a', status: 'pending')]);
      expect(merged.single.status, 'delivered');
      expect(ChatController.senderName(message('a'), makeOrder(), viewer), 'Your writer');
    });
  });
}
