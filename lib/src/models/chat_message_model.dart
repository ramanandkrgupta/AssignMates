import 'package:cloud_firestore/cloud_firestore.dart';

class ChatMessage {
  final String id;
  final String senderId;
  final String? senderRole;
  final String text;
  final DateTime createdAt;

  /// `delivered`, `pending` (being checked) or `blocked`.
  final String status;
  final String? reason;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.senderRole,
    this.status = 'delivered',
    this.reason,
  });

  factory ChatMessage.fromMap(String id, Map<String, dynamic> map) => ChatMessage(
        id: id,
        senderId: map['senderId'] ?? '',
        senderRole: map['senderRole'],
        text: map['text'] ?? '',
        // Null for a moment after sending, until the server sets the time.
        createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        status: map['status'] ?? 'delivered',
        reason: map['reason'],
      );
}
