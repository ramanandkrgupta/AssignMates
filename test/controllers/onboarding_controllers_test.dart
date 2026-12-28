import 'package:assignmates/src/controllers/admin_order_controller.dart';
import 'package:assignmates/src/controllers/college_controller.dart';
import 'package:assignmates/src/controllers/profile_controller.dart';
import 'package:assignmates/src/controllers/writer_application_controller.dart';
import 'package:assignmates/src/models/college_model.dart';
import 'package:assignmates/src/models/order_rules.dart';
import 'package:assignmates/src/models/user_model.dart';
import 'package:assignmates/src/models/writer_application_model.dart';
import 'package:assignmates/src/services/device_service.dart';
import 'package:assignmates/src/utils/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

class FakeDevice extends DeviceService {
  @override
  Future<DeviceInfo> read() async => const DeviceInfo(id: 'd1', model: 'Test phone', os: 'Android 15');
}

AppUser user(String role, {bool approved = false, String? college, String? city}) => AppUser(
    uid: 'applicant1', role: role, isWriterApproved: approved, collegeId: college, city: city, createdAt: DateTime(2027));

ApplicationDraft draft({String phone = '+91 98765 43210', bool agreed = true, int samples = 2, String upi = 'Me@OkAxis'}) =>
    ApplicationDraft(
      fullName: 'Test Applicant',
      phone: phone,
      college: const College(id: 'indore_sgsits', name: 'SGSITS', city: 'Indore'),
      course: 'B.Tech, 2nd year',
      pageTypes: const {'A4'},
      pagesPerDay: 10,
      upiId: upi,
      agreed: agreed,
      newSamples: [for (var i = 0; i < samples; i++) file('$i.jpg')],
      newCodePhoto: file('code.jpg'),
    );

void main() {
  late FakeFirestoreService db;
  late FakeUploads uploads;
  late WriterApplicationController applications;
  final fails = throwsA(isA<AppException>());
  const allChecks = {'called', 'code', 'identity', 'duplicates'};

  setUp(() {
    db = FakeFirestoreService(user: user('student'));
    uploads = FakeUploads();
    applications = WriterApplicationController(db, uploads, FakeDevice());
  });

  group('writer application', () {
    test('saves clean details, photos and the device', () async {
      await applications.submit('applicant1', draft());
      final saved = db.application!;
      expect((saved.phone, saved.upiId, saved.device!.id, saved.status), ('9876543210', 'me@okaxis', 'd1', 'pending'));
      expect(saved.sampleUrls, hasLength(2));
      expect(saved.codePhotoUrl, contains('code.jpg'));
    });

    test('incomplete, failed and closed applications are not saved', () async {
      for (final bad in [draft(phone: '123'), draft(agreed: false), draft(samples: 1), draft(samples: 5), draft(upi: 'x')]) {
        await expectLater(applications.submit('applicant1', bad), fails);
      }
      uploads.failOn = '1.jpg';
      await expectLater(applications.submit('applicant1', draft()), throwsA(anything));
      expect(db.application, isNull);
      uploads.failOn = null;
      for (final status in ['approved', 'rejected', 'suspended']) {
        db.application = makeApplication(status: status);
        await expectLater(applications.submit('applicant1', draft()), fails);
      }
    });

    test('each account has its own fixed code', () {
      final codes = {for (var i = 0; i < 200; i++) WriterApplication.codeFor('user$i')};
      expect(codes, hasLength(greaterThan(195)));
      expect(WriterApplication.codeFor('user1'), WriterApplication.codeFor('user1'));
    });

    test('approving needs every check, and makes a verified writer', () async {
      final seen = db.application = makeApplication();
      await expectLater(applications.approve(seen, adminId: 'adm', checks: {'called', 'code'}), fails);
      expect(db.decision, isNull);
      await applications.approve(seen, adminId: 'adm', checks: {'called', 'code', 'identity'});
      expect(db.decision!['status'], 'approved');
      expect(db.userDecision, containsPair('role', 'writer'));
      expect(db.userDecision, containsPair('isWriterApproved', true));
      expect(db.userDecision!.containsKey('approvedSampleUrls'), isFalse); // Still needs the handwriting review.
      expect(db.notified, ['applicant1']);
    });

    test('duplicates, or no duplicate check yet, need an extra check', () async {
      for (final flags in [
        null,
        [const DuplicateFlag(reason: 'phone', name: 'X', status: 'suspended')]
      ]) {
        final seen = db.application = makeApplication(flags: flags);
        await expectLater(
            applications.approve(seen, adminId: 'adm', checks: {'called', 'code', 'identity'}), fails);
        await applications.approve(seen, adminId: 'adm', checks: allChecks);
      }
    });

    test('cannot approve what changed after it was opened, or an admin account', () async {
      db.application = makeApplication(submitted: 6);
      await expectLater(applications.approve(makeApplication(), adminId: 'adm', checks: allChecks), fails);
      db.application = makeApplication(status: 'rejected');
      await expectLater(applications.approve(makeApplication(), adminId: 'adm', checks: allChecks), fails);
      db.application = makeApplication();
      db.user = user('admin');
      await expectLater(applications.approve(makeApplication(), adminId: 'adm', checks: allChecks), fails);
    });

    test('old duplicate results do not count after an edit', () {
      final map = {...makeApplication().toMap(), 'flags': [], 'checkedAt': 4};
      expect(WriterApplication.fromMap(map).flags, isNull);
      expect(WriterApplication.fromMap({...map, 'checkedAt': 5}).flags, isEmpty);
    });

    test('stopping a writer needs a reason and no open orders', () async {
      db.user = user('writer');
      await expectLater(applications.suspend('applicant1', '', adminId: 'adm'), fails);
      db.writerOrders = [makeOrder(status: 'in_progress')];
      await expectLater(applications.suspend('applicant1', 'Shared a number', adminId: 'adm'), fails);
      db.writerOrders = [makeOrder(status: 'completed')];
      await applications.suspend('applicant1', 'Shared a number', adminId: 'adm');
      expect(db.userDecision, {'role': 'student', 'isWriterApproved': false, 'isAvailable': false});
      expect(db.decision!['submittedAt'], isNotNull); // So that it shows in the admin's list.
    });

    test('an unverified existing writer who is only asked for changes keeps working', () async {
      db.user = user('writer');
      final seen = db.application = makeApplication();
      await applications.askForChanges(seen, 'The code photo is blurred', adminId: 'adm');
      expect(db.userDecision, isNull);
    });
  });

  test('the writer role is only for verified people', () async {
    final profiles = ProfileController(db);
    await expectLater(profiles.changeRole(user('student'), 'writer'), fails);
    expect(db.newRole, isNull);
    await profiles.changeRole(user('student', approved: true), 'writer');
    expect(db.newRole, 'writer');
  });

  group('colleges', () {
    late CollegeController colleges;
    setUp(() => colleges = CollegeController(db));

    test('another spelling finds the same college, also after a merge', () async {
      final first = await colleges.findOrAdd('  SGSITS ', 'indore', addedBy: 'u');
      expect((first.id, first.name, first.city, first.isVerified), ('indore_sgsits', 'SGSITS', 'Indore', false));
      expect((await colleges.findOrAdd('s.g.s.i.t.s', 'Indore City', addedBy: 'u')).name, 'SGSITS');
      expect(db.colleges, hasLength(1));

      final wrong = await colleges.findOrAdd('SGSITS Indore', 'Indore', addedBy: 'u');
      await colleges.merge(wrong, first);
      expect(db.movedTo[wrong.id]!.id, first.id);
      expect((await colleges.findOrAdd('sgsits indore', 'Indore', addedBy: 'u')).id, first.id);
      await expectLater(colleges.merge(first, wrong), fails); // Would make a loop.
    });

    test('junk and phone numbers are refused', () async {
      for (final name in ['', '..', 'Call 9876543210', 'x' * 101]) {
        await expectLater(colleges.findOrAdd(name, 'Indore', addedBy: 'u'), fails);
      }
      await expectLater(colleges.findOrAdd('SGSITS', '', addedBy: 'u'), fails);
    });

    test('correcting a name updates the people who chose it', () async {
      final college = await colleges.findOrAdd('sgsit', 'Indore', addedBy: 'u');
      await colleges.verify(college, name: 'SGSITS');
      expect(db.colleges[college.id]!.isVerified, isTrue);
      expect(db.movedTo[college.id]!.name, 'SGSITS');
    });

    test('import links old accounts and skips the ones without a city', () async {
      db.users = [user('student', college: 'sgsits', city: 'indore'), user('student', college: 'MANIT')];
      expect(await colleges.importFromUsers('adm'), 1);
      expect(db.changes, {'collegeId': 'sgsits', 'collegeKey': 'indore_sgsits', 'city': 'Indore'});
    });
  });

  test('the price stays what the student was shown, unless the pages change', () async {
    final admin = AdminOrderController(db);
    final order = makeOrder(budget: 0, quotedPrice: 250, quotedPages: 10);
    expect(await admin.suggestedPrice(order, null), 250);
    expect(makeOrder(budget: 0, quotedPrice: 250, quotedPages: 5).quotedTotal, 500);
    expect(makeOrder().quotedTotal, 0);
  });
}
