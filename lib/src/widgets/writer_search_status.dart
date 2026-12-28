import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/order_rules.dart';
import '../models/request_model.dart';

/// How the automatic search for a writer is going, with a button to start it.
class WriterSearchStatus extends StatelessWidget {
  final RequestModel request;
  final VoidCallback onFind;

  const WriterSearchStatus({super.key, required this.request, required this.onFind});

  @override
  Widget build(BuildContext context) {
    final search = request.matching;
    if (request.isSearchingWriter) {
      return Text(
        search!.round == 0
            ? 'Finding writers…'
            : 'Waiting for a writer to accept. Round ${search.round}, ${search.asked} asked.',
        style: GoogleFonts.outfit(color: Colors.lightBlueAccent, fontSize: 14),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (search?.state == 'needs_admin')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${search!.asked} writers were asked and nobody accepted. Raise the pay and try again, or choose a writer.',
              style: GoogleFonts.outfit(color: Colors.orangeAccent, fontSize: 14),
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: onFind,
            icon: const Icon(Icons.bolt),
            label: const Text('Find a writer automatically'),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFAF00), foregroundColor: Colors.black),
          ),
        ),
      ],
    );
  }
}
