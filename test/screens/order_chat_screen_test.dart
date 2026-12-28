import 'package:assignmates/src/models/chat_message_model.dart';
import 'package:assignmates/src/providers/auth_provider.dart';
import 'package:assignmates/src/screens/common/order_chat_screen.dart';
import 'package:assignmates/src/services/firestore_service.dart';
import 'package:assignmates/src/utils/contact_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import '../support/fakes.dart';

class _ChatFirestore extends FakeFirestoreService {
  @override
  Stream<List<ChatMessage>> getOrderMessagesStream(String requestId) => Stream.value([
        ChatMessage(
            id: 'm1', senderId: 'writer1', senderRole: 'writer', text: 'Which pen?', createdAt: DateTime(2027)),
      ]);

  @override
  Stream<List<ChatMessage>> getOrderOutboxStream(String requestId, {String? senderId}) => Stream.value([]);
}

void main() {
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<_ChatFirestore> open(WidgetTester tester, {String status = 'in_progress'}) async {
    final db = _ChatFirestore();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        firestoreServiceProvider.overrideWithValue(db),
        authStateProvider.overrideWith((ref) => Stream.value(null)),
      ],
      child: MaterialApp(home: OrderChatScreen(request: makeOrder(status: status), role: 'student')),
    ));
    await tester.pumpAndSettle();
    return db;
  }

  testWidgets('blocks a phone number and keeps the text so it can be corrected', (tester) async {
    final db = await open(tester);
    expect(find.text('Which pen?'), findsOneWidget);
    expect(find.textContaining('Your writer'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'call 98765 43210');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(db.chat, isEmpty);
    expect(find.text(contactInfoMessage), findsOneWidget);
    expect(find.text('call 98765 43210'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Blue pen please');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(db.chat, ['Blue pen please']);
  });

  testWidgets('a closed order is read-only', (tester) async {
    await open(tester, status: 'completed');
    expect(find.byType(TextField), findsNothing);
  });
}
