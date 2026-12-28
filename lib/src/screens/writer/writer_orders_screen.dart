import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import '../../models/request_model.dart';
import '../../services/firestore_service.dart';
import '../../providers/auth_provider.dart';
import '../../models/order_rules.dart';
import '../../controllers/writer_controller.dart';
import '../../widgets/order_attachments.dart';
import '../../widgets/run_action.dart';
import '../common/order_chat_screen.dart';

class WriterOrdersScreen extends ConsumerStatefulWidget {
  const WriterOrdersScreen({super.key});

  @override
  ConsumerState<WriterOrdersScreen> createState() => _WriterOrdersScreenState();
}

class _WriterOrdersScreenState extends ConsumerState<WriterOrdersScreen> {
  String? _uploadingOrderId;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    if (user == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('My Active Assignments', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.phone, color: Color(0xFFFFAF00)),
            onPressed: () => _callAdmin(),
            tooltip: 'Call Admin',
          ),
        ],
      ),
      body: StreamBuilder<List<RequestModel>>(
        stream: ref.read(firestoreServiceProvider).getWriterRequestsStream(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFFFFAF00)));
          }
          final orders = (snapshot.data ?? []).where((r) => r.status != 'completed' && r.status != 'cancelled').toList();

          if (orders.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.assignment_outlined, size: 64, color: Colors.white24),
                  const SizedBox(height: 16),
                  Text('No active orders.', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 18)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), // Added bottom padding for navigation
            itemCount: orders.length,
            itemBuilder: (context, index) => _buildOrderCard(orders[index]),
          );
        },
      ),
    );
  }

  Widget _buildOrderCard(RequestModel request) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Order #${request.id.substring(0, 8)}', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, letterSpacing: 1)),
                    Text('${request.pageCount} Pages | ${request.pageType}', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  ],
                ),
                _buildStatusBadge(request.status),
              ],
            ),
          ),
          const Divider(color: Colors.white10, height: 1),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetail(Icons.event, 'Due ${DateFormat('d MMM yyyy, h:mm a').format(request.deadline)}'),
                if (request.deliveryArea?.isNotEmpty ?? false)
                  _buildDetail(Icons.location_on_outlined, 'Deliver near ${request.deliveryArea}'),
                _buildDetail(Icons.payments_outlined, request.writerPayout == null
                    ? 'Your pay: ask the admin'
                    : 'You earn ₹${request.writerPayout!.toStringAsFixed(0)}'),
                if (request.revisionNote != null && request.status == 'in_progress')
                  _buildNotice('Correction requested: ${request.revisionNote}', Colors.orange),
                const SizedBox(height: 16),
                _buildSectionTitle('INSTRUCTIONS'),
                const SizedBox(height: 8),
                Text(request.instructions, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 20),

                _buildSectionTitle('ATTACHMENTS'),
                const SizedBox(height: 8),
                OrderAttachments(request: request),

                const SizedBox(height: 24),
                if (request.needsFirstPayment)
                  _buildNotice('Waiting for the student to pay. Please do not start yet.', Colors.blue)
                else if (request.canWriterSubmitProof) ...[
                  Text('Before you upload, check that no name or phone number is in the photos.',
                      style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _uploadingOrderId != null ? null : () => _uploadVerificationPhotos(request),
                      icon: _uploadingOrderId == request.id
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : const Icon(Icons.file_upload_outlined),
                      label: Text(_uploadingOrderId == request.id ? 'UPLOADING...' : 'UPLOAD PROOF & COMPLETE', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFAF00),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ] else if (request.status == 'review_pending')
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.green.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle, color: Colors.green, size: 20),
                        const SizedBox(width: 8),
                        Text('Proof Submitted', style: GoogleFonts.outfit(color: Colors.green, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                OrderChatButton(request: request, role: 'writer'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(title, style: GoogleFonts.outfit(color: const Color(0xFFFFAF00), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1));
  }

  Widget _buildStatusBadge(String status) {
    Color color = Colors.blue;
    if (status == 'review_pending') color = Colors.orange;
    if (status == 'delivering') color = Colors.purple;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(status.toUpperCase().replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildDetail(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFFFFAF00)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: GoogleFonts.outfit(color: Colors.white, fontSize: 14))),
        ],
      ),
    );
  }

  Widget _buildNotice(String text, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
    );
  }

  Future<void> _callAdmin() async {
    const adminPhone = '7742880154'; // Replace with actual admin phone if dynamic
    final uri = Uri.parse('tel:$adminPhone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _uploadVerificationPhotos(RequestModel request) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true, withData: kIsWeb);
    if (result == null || result.files.isEmpty || !mounted) return;

    setState(() => _uploadingOrderId = request.id);
    await runAction(
      context,
      () => ref.read(writerControllerProvider).submitProof(request.id, result.files),
      success: 'Work submitted for review',
    );
    if (mounted) setState(() => _uploadingOrderId = null);
  }
}
