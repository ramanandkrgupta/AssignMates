import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../controllers/writer_application_controller.dart';
import '../../models/writer_application_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/writer_provider.dart';
import '../../services/firestore_service.dart';
import '../../themes/form.dart';
import '../../widgets/reason_dialog.dart';
import '../../widgets/run_action.dart';
import '../common/media_viewer_screen.dart';
import 'writer_review_screen.dart';

/// Everything an admin needs to decide whether an applicant is real.
class WriterApplicationReviewScreen extends ConsumerStatefulWidget {
  final WriterApplication application;

  const WriterApplicationReviewScreen({super.key, required this.application});

  @override
  ConsumerState<WriterApplicationReviewScreen> createState() => _WriterApplicationReviewScreenState();
}

class _WriterApplicationReviewScreenState extends ConsumerState<WriterApplicationReviewScreen> {
  final Set<String> _checks = {};
  bool _isSaving = false;

  static const _checkLabels = {
    'called': ('I called the number', 'The person answered and knows about this application.'),
    'code': ('The code page is right', 'The code is correct, and the handwriting is the same as in the samples.'),
    'identity': ('I saw the college ID', 'On a video call or in person. Name and face match. Do not save a photo of it.'),
    'duplicates': ('I checked for other accounts', 'This is not a second account, and not a writer we stopped.'),
  };

  Future<void> _run(Future<void> Function(WriterApplicationController, String adminId) action, String success,
      {VoidCallback? then}) async {
    final adminId = ref.read(authStateProvider).value?.uid;
    if (adminId == null) return;
    setState(() => _isSaving = true);
    final done = await runAction(
        context, () => action(ref.read(writerApplicationControllerProvider), adminId), success: success);
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (done) then == null ? Navigator.pop(context) : then();
  }

  Future<void> _approve(WriterApplication application) => _run(
        (controller, adminId) => controller.approve(application, adminId: adminId, checks: _checks),
        'Approved. Now check and grade the samples.',
        then: () async {
          final navigator = Navigator.of(context);
          final writer = await ref.read(firestoreServiceProvider).getUser(application.uid);
          if (writer == null) return navigator.pop();
          navigator.pushReplacement(MaterialPageRoute(builder: (_) => WriterReviewScreen(writer: writer)));
        },
      );

  Future<void> _withReason(
      String title, String button, String success, Future<void> Function(WriterApplicationController, String, String) action) async {
    final reason = await askReason(context, title: title, button: button);
    if (reason != null && mounted) await _run((controller, adminId) => action(controller, reason, adminId), success);
  }

  @override
  Widget build(BuildContext context) {
    // Follow the live list, because duplicate checks arrive a moment later.
    final application = ref.watch(writerApplicationsProvider).value?.where((a) => a.uid == widget.application.uid).firstOrNull ??
        widget.application;
    final required = WriterApplicationController.requiredChecks(application);
    final device = application.device;
    return Theme(
      data: formTheme,
      child: Scaffold(
        appBar: AppBar(title: Text(application.fullName)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _warnings(application),
            _row('Status', application.status.replaceAll('_', ' ')),
            if (application.note.isNotEmpty) _row('Reason', application.note),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Phone'),
              subtitle: SelectableText('+91 ${application.phone}'),
              trailing: IconButton.filled(
                tooltip: 'Call',
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: '+91${application.phone}')),
                icon: const Icon(Icons.call),
              ),
            ),
            _row('College', '${application.collegeName}, ${application.city}'),
            _row('Course', application.course),
            _row('Work', '${application.pageTypes.join(', ')} · ${application.pagesPerDay} A4 pages a day'),
            _row('UPI ID', application.upiId),
            _row('Phone used', device == null ? 'Not known' : '${device.model}, ${device.os}, app ${device.appVersion}'),
            const SizedBox(height: 16),
            Text('Code page: must show ${WriterApplication.codeFor(application.uid)}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _photos([application.codePhotoUrl], 'Code page'),
            const SizedBox(height: 16),
            const Text('Samples', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _photos(application.sampleUrls, 'Samples'),
            if (application.isPending) ...[
              const SizedBox(height: 24),
              const Text('Check these yourself', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              for (final check in _checkLabels.entries)
                if (required.contains(check.key))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _checks.contains(check.key),
                    onChanged: (on) => setState(() => on == true ? _checks.add(check.key) : _checks.remove(check.key)),
                    title: Text(check.value.$1),
                    subtitle: Text(check.value.$2),
                  ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _isSaving || !_checks.containsAll(required) ? null : () => _approve(application),
                child: Text(_isSaving ? 'Saving…' : 'Approve as writer'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _isSaving
                    ? null
                    : () => _withReason('What should they correct?', 'Send', 'Sent back',
                        (c, note, admin) => c.askForChanges(application, note, adminId: admin)),
                child: const Text('Ask for a correction'),
              ),
              TextButton(
                onPressed: _isSaving
                    ? null
                    : () => _withReason('Why is it not accepted?', 'Reject', 'Rejected',
                        (c, note, admin) => c.reject(application, note, adminId: admin)),
                style: TextButton.styleFrom(foregroundColor: Colors.red[800]),
                child: const Text('Reject'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _warnings(WriterApplication application) {
    final lines = [
      if (application.flags == null && application.isPending)
        'The duplicate check has not finished. If this stays, the notification service is not running.',
      for (final flag in application.flags ?? const <DuplicateFlag>[]) flag.label,
      if (application.device?.isEmulator ?? false) 'Sent from an emulator on a computer, not a real phone',
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Card(
      color: Colors.red[50],
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Check carefully', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red[900])),
            for (final line in lines) Text('• $line'),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 100, child: Text(label, style: TextStyle(color: Colors.grey[700]))),
            Expanded(child: SelectableText(value)),
          ],
        ),
      );

  Widget _photos(List<String> urls, String title) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, url) in urls.indexed)
            if (url.isNotEmpty)
              InkWell(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => MediaViewerScreen(urls: urls, title: title, initialIndex: index))),
                child: Image.network(url,
                    width: 100,
                    height: 130,
                    fit: BoxFit.cover,
                    semanticLabel: '$title ${index + 1}',
                    errorBuilder: (_, __, ___) => const SizedBox(width: 100, height: 130, child: Icon(Icons.broken_image))),
              ),
        ],
      );
}
