import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../controllers/admin_order_controller.dart';
import '../../models/order_rules.dart';
import '../../models/request_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/app_exception.dart';
import '../../widgets/run_action.dart';

/// Assigns or replaces the writer. The best matches come first: same college,
/// then same city, then handwriting score.
class AssignWriterScreen extends ConsumerStatefulWidget {
  final RequestModel request;

  const AssignWriterScreen({super.key, required this.request});

  @override
  ConsumerState<AssignWriterScreen> createState() => _AssignWriterScreenState();
}

class _AssignWriterScreenState extends ConsumerState<AssignWriterScreen> {
  static const _brand = Color(0xFFFFAF00);

  late final FirestoreService _firestore = ref.read(firestoreServiceProvider);
  late final Future<AppUser?> _student = _firestore.getUser(widget.request.studentId);
  late final Stream<List<AppUser>> _writers = _firestore.getWritersStream();
  late final Stream<List<RequestModel>> _orders = _firestore.getAllRequestsStream();

  RequestModel get _request => widget.request;

  Future<void> _assign(AppUser writer) async {
    final controller = ref.read(adminOrderControllerProvider);
    var price = 0.0;
    final loaded = await runAction(
        context, () async => price = await controller.suggestedPrice(_request, await _student));
    if (!loaded || !mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PriceDialog(
        request: _request,
        writer: writer,
        price: price,
        onSave: (price, payout) =>
            controller.assignWriter(_request.id, writer.uid, price: price, payout: payout),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      appBar: AppBar(
        title: Text(_request.assignedWriterId == null ? 'Assign Writer' : 'Change Writer or Price',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.black)),
        centerTitle: true,
        backgroundColor: _brand,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: FutureBuilder<AppUser?>(
        future: _student,
        builder: (context, student) => StreamBuilder<List<RequestModel>>(
          stream: _orders,
          builder: (context, orders) => StreamBuilder<List<AppUser>>(
            stream: _writers,
            builder: (context, snapshot) {
              if (!snapshot.hasData || student.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator(color: _brand));
              }
              final writers = AdminOrderController.rankWriters(snapshot.data!, student.data,
                  currentWriterId: _request.assignedWriterId);
              if (writers.isEmpty) {
                return Center(
                  child: Text('No available writers at the moment.',
                      style: GoogleFonts.outfit(color: Colors.white70, fontSize: 16)),
                );
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final writer in writers)
                    _buildWriter(
                      writer,
                      AdminOrderController.nearness(writer, student.data),
                      orders.data?.where((o) => o.assignedWriterId == writer.uid && !o.isClosed).length,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWriter(AppUser writer, int nearness, int? activeCount) {
    final isCurrent = writer.uid == _request.assignedWriterId;
    final place = [writer.collegeId, writer.city].nonNulls.join(', ');
    return Card(
      color: const Color(0xFF2A2A2A),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(writer.displayName ?? 'Writer',
                      style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(place.isEmpty ? 'College not added' : place,
                      style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (isCurrent) 'Current writer',
                      if (nearness == 2) 'Same college' else if (nearness == 1) 'Same city',
                      'Handwriting ${writer.handwriting?.grade ?? 'not checked'}',
                      if (activeCount != null) '$activeCount active',
                    ].join(' · '),
                    style: GoogleFonts.outfit(color: nearness == 2 ? Colors.greenAccent : _brand, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (writer.phoneNumber != null)
              IconButton(
                icon: const Icon(Icons.call, color: Colors.greenAccent),
                tooltip: 'Call writer',
                onPressed: () => launchUrl(Uri.parse('tel:${writer.phoneNumber}')),
              ),
            ElevatedButton(
              onPressed: () => _assign(writer),
              style: ElevatedButton.styleFrom(backgroundColor: _brand, foregroundColor: Colors.black),
              child: Text(isCurrent ? 'EDIT' : 'ASSIGN'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceDialog extends StatefulWidget {
  final RequestModel request;
  final AppUser writer;
  final double price;
  final Future<void> Function(double price, double payout) onSave;

  const _PriceDialog(
      {required this.request, required this.writer, required this.price, required this.onSave});

  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  late final _price = TextEditingController(text: widget.price.toStringAsFixed(0));
  late final _payout = TextEditingController(text: widget.request.writerPayout?.toStringAsFixed(0));
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    _payout.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // A paid price must stay exactly as it is, including any paise.
    final price = widget.request.canEditPrice ? double.tryParse(_price.text.trim()) : widget.request.budget;
    final payout = double.tryParse(_payout.text.trim());
    if (price == null || payout == null) {
      return setState(() => _error = 'Enter the price and the writer\'s pay.');
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(price, payout);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Assigning writer failed: $e');
      if (mounted) {
        setState(() {
          _error = messageFor(e);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.writer.displayName ?? 'Writer'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.request.pageCount} pages, ${widget.request.pageType}'),
          TextField(
            controller: _price,
            enabled: widget.request.canEditPrice,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Student pays, including delivery',
              prefixText: '₹ ',
              helperText: widget.request.canEditPrice ? null : 'Fixed: the student has already paid',
            ),
          ),
          TextField(
            controller: _payout,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Writer earns', prefixText: '₹ ', errorText: _error, errorMaxLines: 3),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: _saving ? null : _submit, child: const Text('Save')),
      ],
    );
  }
}
