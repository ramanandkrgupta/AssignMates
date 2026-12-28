import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../models/chat_message_model.dart';
import '../../models/request_model.dart';
import '../../models/order_rules.dart';
import '../../providers/auth_provider.dart';
import '../../controllers/chat_controller.dart';
import '../../widgets/run_action.dart';

/// Chat about one order between the student, the writer and support.
///
/// Nobody sees a name or a number here. Messages go to `chat_outbox`, and the
/// server delivers the ones that hold no contact details.
class OrderChatScreen extends ConsumerStatefulWidget {
  final RequestModel request;

  /// `student`, `writer` or `admin`.
  final String role;

  const OrderChatScreen({super.key, required this.request, required this.role});

  @override
  ConsumerState<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends ConsumerState<OrderChatScreen> {
  static const _brand = Color(0xFFFFAF00);

  final _controller = TextEditingController();
  late final _chat = ref.read(chatControllerProvider);
  late final _viewer = ChatViewer(ref.read(authStateProvider).value?.uid ?? '', widget.role);
  late final _messages = _chat.delivered(widget.request.id);
  late final _outbox = _chat.undelivered(widget.request.id, _viewer);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text;
    _controller.clear();
    final sent = await runAction(context, () => _chat.send(widget.request.id, _viewer, text));
    // Give the text back so the user can correct it.
    if (!sent && mounted && _controller.text.isEmpty) _controller.text = text;
  }

  @override
  Widget build(BuildContext context) {
    final canWrite = _viewer.isAdmin || !widget.request.isClosed;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Order chat', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: _brand.withValues(alpha: 0.12),
              child: Text(
                'Your name and number stay private. Contact details cannot be sent, '
                'and AssignMates can read this chat to help you.',
                style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12),
              ),
            ),
            Expanded(child: _buildMessages()),
            canWrite ? _buildInput() : _buildClosed(),
          ],
        ),
      ),
    );
  }

  Widget _buildMessages() {
    return StreamBuilder<List<ChatMessage>>(
      stream: _messages,
      builder: (context, messages) => StreamBuilder<List<ChatMessage>>(
        stream: _outbox,
        builder: (context, outbox) {
          if (messages.hasError) {
            return const Center(
              child: Text('Could not load messages. Please try again.', style: TextStyle(color: Colors.white70)),
            );
          }
          if (!messages.hasData) {
            return const Center(child: CircularProgressIndicator(color: _brand));
          }
          final all = ChatController.merge(messages.data!, outbox.data ?? const []);
          if (all.isEmpty) {
            return const Center(
              child: Text('No messages yet. Ask anything about this order.', style: TextStyle(color: Colors.white54)),
            );
          }
          return ListView.builder(
            reverse: true,
            padding: const EdgeInsets.all(16),
            itemCount: all.length,
            itemBuilder: (context, index) => _buildBubble(all[index]),
          );
        },
      ),
    );
  }

  Widget _buildBubble(ChatMessage message) {
    final isMine = message.senderId == _viewer.uid;
    final note = ChatController.statusNote(message);
    final isBlocked = message.status == 'blocked';
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        decoration: BoxDecoration(
          color: isMine ? _brand.withValues(alpha: 0.2) : const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isBlocked ? Colors.redAccent : Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${ChatController.senderName(message, widget.request, _viewer)} · ${DateFormat('d MMM, h:mm a').format(message.createdAt)}',
              style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(message.text, style: GoogleFonts.outfit(color: Colors.white, fontSize: 15)),
            if (note != null) ...[
              const SizedBox(height: 4),
              Text(note,
                  style: GoogleFonts.outfit(color: isBlocked ? Colors.redAccent : Colors.white54, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInput() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: 4,
              minLines: 1,
              maxLength: 1000,
              style: const TextStyle(color: Colors.white),
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Write a message',
                hintStyle: const TextStyle(color: Colors.white38),
                counterText: '',
                filled: true,
                fillColor: const Color(0xFF1E1E1E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(
            onPressed: _send,
            icon: const Icon(Icons.send, color: _brand),
            tooltip: 'Send',
          ),
        ],
      ),
    );
  }

  Widget _buildClosed() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text('This order is closed. Contact support if you need help.',
          textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
    );
  }
}

/// Opens the chat for [request].
class OrderChatButton extends StatelessWidget {
  final RequestModel request;
  final String role;

  const OrderChatButton({super.key, required this.request, required this.role});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => OrderChatScreen(request: request, role: role)),
        ),
        icon: const Icon(Icons.chat_bubble_outline, size: 18),
        label: Text('Order chat', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFFFAF00),
          side: const BorderSide(color: Color(0xFFFFAF00)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
