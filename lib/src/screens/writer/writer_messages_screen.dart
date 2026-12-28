import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/order_rules.dart';
import '../../models/request_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/firestore_service.dart';
import '../common/order_chat_screen.dart';

class WriterMessagesScreen extends ConsumerWidget {
  const WriterMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authStateProvider).value?.uid;
    return Scaffold(
      appBar: AppBar(
        title: Text('Messages', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.black)),
        centerTitle: true,
        backgroundColor: const Color(0xFFFFAF00),
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: uid == null
          ? const SizedBox.shrink()
          : StreamBuilder<List<RequestModel>>(
              stream: ref.watch(firestoreServiceProvider).getWriterRequestsStream(uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final orders = (snapshot.data ?? []).where((o) => !o.isClosed).toList()
                  ..sort((a, b) => a.deadline.compareTo(b.deadline));
                if (orders.isEmpty) {
                  return Center(
                    child: Text('No active orders to chat about.',
                        style: GoogleFonts.outfit(fontSize: 16, color: Colors.grey[700])),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 100),
                  children: [
                    for (final order in orders)
                      ListTile(
                        leading: const Icon(Icons.forum_outlined),
                        title: Text('Order #${order.id.substring(0, 8)}'),
                        subtitle: Text('${order.pageCount} pages, ${order.pageType}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => OrderChatScreen(request: order, role: 'writer')),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}
