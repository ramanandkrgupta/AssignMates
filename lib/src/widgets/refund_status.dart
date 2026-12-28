import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../controllers/admin_order_controller.dart';
import '../models/order_rules.dart';
import '../models/request_model.dart';
import 'run_action.dart';

/// The refund owed on a cancelled order, or nothing for any other order.
class RefundStatus extends ConsumerWidget {
  final RequestModel request;

  const RefundStatus({super.key, required this.request});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (request.status != 'cancelled' || request.paidAmount <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: request.needsRefund
          ? Row(
              children: [
                Expanded(
                  child: Text('Refund due: ₹${request.paidAmount.toStringAsFixed(0)}',
                      style: GoogleFonts.outfit(color: Colors.orangeAccent, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: () => _markRefunded(context, ref),
                  child: const Text('Mark as refunded'),
                ),
              ],
            )
          : Text('Refunded', style: GoogleFonts.outfit(color: Colors.greenAccent)),
    );
  }

  Future<void> _markRefunded(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Have you sent the refund?'),
        content: const Text('This does not move any money. Make the refund in Razorpay first.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not yet')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes, refunded')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(adminOrderControllerProvider).markRefunded(request.id),
      success: 'Marked as refunded',
    );
  }
}
