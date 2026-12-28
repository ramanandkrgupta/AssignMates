import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/chat_message_model.dart';
import '../models/request_model.dart';
import '../services/firestore_service.dart';
import '../utils/contact_filter.dart';
import '../utils/app_exception.dart';

final chatControllerProvider = Provider((ref) => ChatController(ref.watch(firestoreServiceProvider)));

/// Who is looking at a chat. The role decides what they may see.
class ChatViewer {
  final String uid;
  final String role; // 'student', 'writer' or 'admin'
  const ChatViewer(this.uid, this.role);

  bool get isAdmin => role == 'admin';
}

class ChatController {
  final FirestoreService _db;
  const ChatController(this._db);

  Stream<List<ChatMessage>> delivered(String orderId) => _db.getOrderMessagesStream(orderId);

  /// Messages being checked, or blocked. Only admins see other people's.
  Stream<List<ChatMessage>> undelivered(String orderId, ChatViewer viewer) =>
      _db.getOrderOutboxStream(orderId, senderId: viewer.isAdmin ? null : viewer.uid);

  /// Newest first. A message can be in both lists for a moment while it is
  /// being delivered, so it is shown once.
  static List<ChatMessage> merge(List<ChatMessage> delivered, List<ChatMessage> undelivered) => {
        for (final m in undelivered) m.id: m,
        for (final m in delivered) m.id: m,
      }.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Future<void> send(String orderId, ChatViewer viewer, String text) async {
    final message = text.trim();
    if (message.isEmpty) return;
    if (!viewer.isAdmin && containsContactInfo(message)) throw const AppException(contactInfoMessage);
    await _db.sendChatMessage(requestId: orderId, senderId: viewer.uid, text: message);
  }

  /// Never a real name: only the role.
  static String senderName(ChatMessage message, RequestModel order, ChatViewer viewer) {
    if (message.senderId == viewer.uid) return 'You';
    return switch (message.senderRole) {
      'admin' => 'AssignMates support',
      'writer' => viewer.isAdmin ? 'Writer' : 'Your writer',
      'student' => 'Student',
      _ => message.senderId == order.studentId ? 'Student' : 'Writer',
    };
  }

  static String? statusNote(ChatMessage message) => switch ((message.status, message.reason)) {
        ('pending', _) => 'Checking…',
        ('blocked', 'contact_info') => 'Not delivered: contact details cannot be shared.',
        ('blocked', 'order_closed') => 'Not delivered: this order is closed.',
        ('blocked', _) => 'Not delivered.',
        _ => null,
      };
}
