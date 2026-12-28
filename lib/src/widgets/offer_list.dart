import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../controllers/writer_controller.dart';
import '../models/writer_offer_model.dart';
import '../services/firestore_service.dart';
import 'run_action.dart';

/// Orders this writer can accept, with the time left. The first writer to
/// accept gets the order.
class OfferList extends ConsumerStatefulWidget {
  final String writerId;
  final bool showEmpty;

  const OfferList({super.key, required this.writerId, this.showEmpty = false});

  @override
  ConsumerState<OfferList> createState() => _OfferListState();
}

class _OfferListState extends ConsumerState<OfferList> {
  late final _offers = ref.read(firestoreServiceProvider).getOpenOffersStream(widget.writerId);
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _answer(WriterOffer offer, {required bool accept}) => runAction(
        context,
        () => ref.read(writerControllerProvider).answerOffer(offer, accept: accept),
        success: accept ? 'Accepted. Checking if you were first…' : 'Offer declined',
      );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<WriterOffer>>(
      stream: _offers,
      builder: (context, snapshot) {
        final now = DateTime.now();
        final offers = (snapshot.data ?? []).where((o) => o.response != null || !o.isExpired(now)).toList()
          ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
        if (offers.isEmpty) {
          return widget.showEmpty
              ? Text('No new offers. Stay available and we will notify you.',
                  textAlign: TextAlign.center, style: GoogleFonts.outfit(color: Colors.grey[700], fontSize: 16))
              : const SizedBox.shrink();
        }
        return Column(children: [for (final offer in offers) _buildOffer(offer, now)]);
      },
    );
  }

  Widget _buildOffer(WriterOffer offer, DateTime now) {
    final left = offer.expiresAt.difference(now);
    final clock = '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';
    final small = GoogleFonts.outfit(color: Colors.white70, fontSize: 14);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFAF00), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Earn ₹${offer.payout.toStringAsFixed(0)}',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              ),
              if (offer.response == null)
                Text(clock,
                    style: GoogleFonts.outfit(
                        color: const Color(0xFFFFAF00), fontSize: 20, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 6),
          Text('${offer.pageCount} pages, ${offer.pageType} · Due ${DateFormat('d MMM, h:mm a').format(offer.deadline)}',
              style: small),
          if (offer.deliveryArea?.isNotEmpty ?? false) Text('Deliver near ${offer.deliveryArea}', style: small),
          const SizedBox(height: 6),
          Text(offer.instructions, maxLines: 3, overflow: TextOverflow.ellipsis, style: small),
          const SizedBox(height: 12),
          if (offer.response == null)
            Row(
              children: [
                TextButton(
                  onPressed: () => _answer(offer, accept: false),
                  child: const Text('Decline', style: TextStyle(color: Colors.white70)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _answer(offer, accept: true),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green[700],
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: const Text('ACCEPT', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            )
          else
            Text(offer.response == 'accept' ? 'Checking if you were first…' : 'Declined', style: small),
        ],
      ),
    );
  }
}
