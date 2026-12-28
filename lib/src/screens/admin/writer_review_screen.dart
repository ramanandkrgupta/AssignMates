import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/handwriting_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../controllers/writer_application_controller.dart';
import '../../controllers/writer_controller.dart';
import '../../widgets/reason_dialog.dart';
import '../../widgets/run_action.dart';
import '../common/media_viewer_screen.dart';

/// Admin checks a writer's samples and grades the handwriting. Students see
/// only the approved samples and the grade.
class WriterReviewScreen extends ConsumerStatefulWidget {
  final AppUser writer;

  const WriterReviewScreen({super.key, required this.writer});

  @override
  ConsumerState<WriterReviewScreen> createState() => _WriterReviewScreenState();
}

class _WriterReviewScreenState extends ConsumerState<WriterReviewScreen> {
  static const _brand = Color(0xFFFFAF00);

  late final Set<String> _approved =
      widget.writer.approvedSampleUrls.where(widget.writer.sampleWorkUrls.contains).toSet();
  late int _legibility = widget.writer.handwriting?.legibility ?? 3;
  late int _consistency = widget.writer.handwriting?.consistency ?? 3;
  late int _neatness = widget.writer.handwriting?.neatness ?? 3;
  late int _spacing = widget.writer.handwriting?.spacing ?? 3;
  late final _note = TextEditingController(text: widget.writer.handwriting?.note);
  bool _saving = false;

  HandwritingReview get _review => HandwritingReview(
        legibility: _legibility,
        consistency: _consistency,
        neatness: _neatness,
        spacing: _spacing,
        note: _note.text.trim(),
      );

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final admin = ref.read(authStateProvider).value;
    if (admin == null) return;
    setState(() => _saving = true);
    final saved = await runAction(
      context,
      () => ref.read(writerControllerProvider).saveReview(widget.writer.uid, _review,
          approvedSamples: _approved, adminId: admin.uid),
      success: 'Review saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.pop(context);
  }

  Future<void> _suspend() async {
    final adminId = ref.read(authStateProvider).value?.uid;
    final reason = await askReason(context, title: 'Why are you stopping this writer?', button: 'Stop writer');
    if (reason == null || adminId == null || !mounted) return;
    setState(() => _saving = true);
    final done = await runAction(
      context,
      () => ref.read(writerApplicationControllerProvider).suspend(widget.writer.uid, reason, adminId: adminId),
      success: 'Writer stopped',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final writer = widget.writer;
    final samples = writer.sampleWorkUrls;
    return Scaffold(
      appBar: AppBar(
        title: Text(writer.displayName ?? 'Writer',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.black)),
        backgroundColor: _brand,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text([writer.collegeId, writer.city].nonNulls.join(', ')),
          const SizedBox(height: 16),
          Text('Samples', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
          const Text('Approve only photos with no name, roll number, phone number or face. '
              'Students see approved photos.'),
          const SizedBox(height: 8),
          if (samples.isEmpty) const Text('This writer has not added samples yet.'),
          for (final (index, url) in samples.indexed)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _approved.contains(url),
              onChanged: (value) =>
                  setState(() => value == true ? _approved.add(url) : _approved.remove(url)),
              title: Text('Sample ${index + 1}'),
              subtitle: const Text('Tap the photo to open it'),
              secondary: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => MediaViewerScreen(urls: samples, title: 'Samples', initialIndex: index)),
                ),
                child: Image.network(url,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 48)),
              ),
            ),
          const SizedBox(height: 24),
          Text('Handwriting: grade ${_review.grade} (${_review.score.toStringAsFixed(1)} of 5)',
              style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
          _slider('Easy to read', _legibility, (v) => _legibility = v),
          _slider('Same style on every page', _consistency, (v) => _consistency = v),
          _slider('Neat, few corrections', _neatness, (v) => _neatness = v),
          _slider('Spacing and margins', _spacing, (v) => _spacing = v),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Private note (admins only)'),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            style: ElevatedButton.styleFrom(backgroundColor: _brand, foregroundColor: Colors.black),
            child: Text(_saving ? 'Saving…' : 'Save review'),
          ),
          const SizedBox(height: 24),
          TextButton(
            onPressed: _saving ? null : _suspend,
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Stop this writer'),
          ),
        ],
      ),
    );
  }

  Widget _slider(String label, int value, void Function(int) onChanged) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 1,
            max: 5,
            divisions: 4,
            label: '$value',
            activeColor: _brand,
            onChanged: (v) => setState(() => onChanged(v.round())),
          ),
        ),
      ],
    );
  }
}
