import 'package:assignmates/src/models/user_model.dart';
import 'package:assignmates/src/providers/auth_provider.dart';
import 'package:assignmates/src/providers/navigation_provider.dart';
import 'package:assignmates/src/screens/admin/admin_orders_screen.dart';
import 'package:assignmates/src/screens/admin/writer_application_review_screen.dart';
import 'package:assignmates/src/screens/admin/writer_applications_screen.dart';
import 'package:assignmates/src/screens/auth/profile_setup_screen.dart';
import 'package:assignmates/src/screens/common/order_chat_screen.dart';
import 'package:assignmates/src/screens/notification_handler.dart';
import 'package:assignmates/src/screens/writer/writer_application_screen.dart';
import 'package:assignmates/src/services/firestore_service.dart';
import 'package:assignmates/src/services/notification_service.dart';
import 'package:assignmates/src/models/notification_model.dart';
import 'package:assignmates/src/models/college_model.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

class FakeUser extends Fake implements User {
  @override
  String get uid => 'applicant1';
}

class FakeNotifications extends Fake implements NotificationService {
  late void Function(Map<String, dynamic>) tap;
  final tokensFor = <String>[];

  @override
  Future<void> init({required void Function(Map<String, dynamic> data) onOpen}) async => tap = onOpen;

  @override
  Future<void> updateToken(String userId) async => tokensFor.add(userId);
}

class Db extends FakeFirestoreService {
  @override
  Stream<List<NotificationModel>> getNotificationsStream(String userId, {bool showAdminNotifications = false}) =>
      const Stream.empty();
}

void main() {
  late Db db;
  late FakeNotifications notifications;
  late ProviderContainer container;

  AppUser user(String role) => AppUser(uid: 'applicant1', role: role, createdAt: DateTime(2027));

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [
      firestoreServiceProvider.overrideWithValue(db),
      notificationServiceProvider.overrideWithValue(notifications),
      authStateProvider.overrideWith((_) => Stream.value(FakeUser())),
    ]);
    addTearDown(container.dispose);
    container.listen(authStateProvider, (_, __) {}); // SplashScreen does this in the app.
    await tester.pumpWidget(const SizedBox()); // Forget the screen before this one.
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(home: screen)));
    await tester.pump();
    await tester.pump();
  }

  setUp(() {
    db = Db()..user = user('student');
    notifications = FakeNotifications();
  });

  group('tapping a notification', () {
    Future<void> tap(WidgetTester tester, String role, Map<String, dynamic> data) async {
      db.user = user(role);
      await show(tester, const NotificationHandler(child: Text('home')));
      notifications.tap(data);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      tester.takeException(); // Screens that need Firebase only have to open here.
    }

    testWidgets('opens the Orders tab for a writer and a student', (tester) async {
      await tap(tester, 'writer', {'type': 'order_offer', 'requestId': 'o1', 'targetUserId': 'applicant1'});
      expect(container.read(writerTabIndexProvider), 1);
      expect(notifications.tokensFor, ['applicant1']);
      await tap(tester, 'student', {'type': 'request_update', 'requestId': 'o1', 'targetUserId': 'applicant1'});
      expect(container.read(homeTabIndexProvider), 1);
    });

    testWidgets('opens the order for an admin', (tester) async {
      await tap(tester, 'admin', {'type': 'match_failed', 'requestId': 'o1', 'targetUserId': 'admin'});
      expect(find.byType(AdminOrdersScreen), findsOneWidget);
    });

    testWidgets('opens applications for an admin', (tester) async {
      await tap(tester, 'admin', {'type': 'writer_application', 'targetUserId': 'admin'});
      expect(find.byType(WriterApplicationsScreen), findsOneWidget);
    });

    testWidgets('does nothing when it was for someone else who used this phone', (tester) async {
      await tap(tester, 'student', {'type': 'chat_message', 'requestId': 'o1', 'targetUserId': 'previous'});
      expect(find.byType(OrderChatScreen), findsNothing);
      expect(container.read(homeTabIndexProvider), 0);
    });
  });

  testWidgets('setup: a college that is not listed can be added', (tester) async {
    db.colleges['indore_iet'] = const College(id: 'indore_iet', name: 'IET DAVV', city: 'Indore', isVerified: true);
    await show(tester, const ProfileSetupScreen());
    await tester.tap(find.text('Indore'));
    await tester.pump();
    expect(find.text('IET DAVV'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'SGSITS');
    await tester.pump();
    await tester.tap(find.text('Add "SGSITS"'));
    await tester.pumpAndSettle();
    expect(db.colleges['indore_sgsits']!.name, 'SGSITS');
    expect(find.text('Your mobile number'), findsOneWidget);
  });

  testWidgets('applicant sees the form, then the status', (tester) async {
    await show(tester, const WriterApplicationScreen());
    expect(find.text('Send application'), findsOneWidget);
    db.application = makeApplication();
    await show(tester, const WriterApplicationScreen());
    expect(find.text('We are checking your application'), findsOneWidget);
  });

  testWidgets('admin can approve only after every check', (tester) async {
    db.application = makeApplication(flags: null);
    await show(tester, WriterApplicationReviewScreen(application: db.application!));
    tester.takeException(); // Photos cannot load in tests.
    FilledButton approve() => tester.widget(find.widgetWithText(FilledButton, 'Approve as writer'));
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      expect(approve().onPressed, isNull);
      await tester.tap(find.byType(CheckboxListTile).at(i));
      await tester.pump();
    }
    expect(approve().onPressed, isNotNull);
  });
}
