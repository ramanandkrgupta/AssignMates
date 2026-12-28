import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/request_model.dart';
import '../screens/common/media_viewer_screen.dart';
import '../utils/attachments.dart';
import 'audio_player_widget.dart';

/// Every file on an order, grouped by type. Used by the admin and writer cards.
class OrderAttachments extends StatelessWidget {
  final RequestModel request;

  const OrderAttachments({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final files = Attachments(request.attachmentUrls, voiceNoteUrl: request.voiceNoteUrl);
    if (request.attachmentUrls.isEmpty && files.audio.isEmpty) {
      return Text('No attachments', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12));
    }
    return Column(
      children: [
        for (final (index, url) in files.audio.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AudioPlayerWidget(
              key: ValueKey(url),
              url: url,
              label: files.audio.length == 1 ? 'Voice note' : 'Voice note ${index + 1}',
            ),
          ),
        _group(context, 'Documents', files.documents, Icons.description_outlined, Colors.orange),
        _group(context, 'Photos', files.images, Icons.image_outlined, Colors.blue),
        _group(context, 'Videos', files.videos, Icons.videocam_outlined, Colors.purple),
      ],
    );
  }

  Widget _group(BuildContext context, String label, List<String> urls, IconData icon, Color color) {
    if (urls.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => MediaViewerScreen(urls: urls, title: label))),
          leading: Icon(icon, color: color),
          title: Text('$label (${urls.length})', style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
          trailing: const Icon(Icons.arrow_forward_ios, size: 12, color: Colors.white54),
        ),
      ),
    );
  }
}
