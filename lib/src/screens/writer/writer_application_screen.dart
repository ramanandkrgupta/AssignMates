import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../controllers/writer_application_controller.dart';
import '../../models/college_model.dart';
import '../../models/user_model.dart';
import '../../models/writer_application_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/writer_provider.dart';
import '../../themes/form.dart';
import '../../widgets/college_picker.dart';
import '../../widgets/run_action.dart';

/// Apply to become a writer, and see how the application is going.
class WriterApplicationScreen extends ConsumerStatefulWidget {
  const WriterApplicationScreen({super.key});

  @override
  ConsumerState<WriterApplicationScreen> createState() => _WriterApplicationScreenState();
}

class _WriterApplicationScreenState extends ConsumerState<WriterApplicationScreen> {
  bool _isEditing = false;

  @override
  Widget build(BuildContext context) {
    final application = ref.watch(myApplicationProvider);
    final user = ref.watch(currentUserStreamProvider).value;
    return Theme(
      data: formTheme,
      child: Scaffold(
        appBar: AppBar(title: const Text('Earn as a writer')),
        body: SafeArea(
          child: application.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Center(child: Text('Could not load this page. Check your internet.')),
            data: (application) {
              if (user == null) return const Center(child: CircularProgressIndicator());
              if (application == null || _isEditing) {
                return WriterApplicationForm(
                  user: user,
                  previous: application,
                  onSent: () => setState(() => _isEditing = false),
                );
              }
              return _Status(application: application, onEdit: () => setState(() => _isEditing = true));
            },
          ),
        ),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  final WriterApplication application;
  final VoidCallback onEdit;

  const _Status({required this.application, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, text) = switch (application.status) {
      'approved' => (Icons.verified, Colors.green, 'You are a verified writer', 'New orders will be offered to you in the app.'),
      'changes_needed' => (Icons.edit_note, Colors.orange, 'Please correct your application', application.note),
      'rejected' => (Icons.block, Colors.red, 'Application not accepted', application.note),
      'suspended' => (Icons.block, Colors.red, 'Your writer account is stopped', application.note),
      _ => (
          Icons.hourglass_top,
          brandColor,
          'We are checking your application',
          'Our team will call ${application.phone}. Keep your college ID ready to show on the call. '
              'We do not save a copy of it.'
        ),
    };
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 48),
        Icon(icon, size: 72, color: color),
        const SizedBox(height: 24),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 32),
        if (application.canEdit)
          FilledButton(
            onPressed: onEdit,
            child: Text(application.isPending ? 'Edit my application' : 'Correct and send again'),
          )
        else
          FilledButton(
            onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
            child: const Text('Go to home'),
          ),
      ],
    );
  }
}

class WriterApplicationForm extends ConsumerStatefulWidget {
  final AppUser user;
  final WriterApplication? previous;
  final VoidCallback onSent;

  const WriterApplicationForm({super.key, required this.user, this.previous, required this.onSent});

  @override
  ConsumerState<WriterApplicationForm> createState() => _WriterApplicationFormState();
}

class _WriterApplicationFormState extends ConsumerState<WriterApplicationForm> {
  late final _name = TextEditingController(text: widget.previous?.fullName ?? widget.user.displayName);
  late final _phone = TextEditingController(text: widget.previous?.phone ?? widget.user.phoneNumber);
  late final _course = TextEditingController(text: widget.previous?.course);
  late final _pages = TextEditingController(text: widget.previous?.pagesPerDay.toString());
  late final _upi = TextEditingController(text: widget.previous?.upiId);
  late final Set<String> _pageTypes = {...?widget.previous?.pageTypes};
  late final List<String> _sampleUrls = [...?widget.previous?.sampleUrls];
  late final String _codePhotoUrl = widget.previous?.codePhotoUrl ?? '';
  late College? _college = _startCollege();
  final List<PlatformFile> _newSamples = [];
  PlatformFile? _newCodePhoto;
  bool _agreed = false;
  bool _isSending = false;

  College? _startCollege() {
    if (widget.previous case final app?) {
      return College(id: app.collegeKey, name: app.collegeName, city: app.city);
    }
    final user = widget.user;
    if ((user.collegeKey ?? '').isEmpty) return null;
    return College(id: user.collegeKey!, name: user.collegeId ?? '', city: user.city ?? '');
  }

  @override
  void dispose() {
    for (final controller in [_name, _phone, _course, _pages, _upi]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<List<PlatformFile>> _pickPhotos({bool multiple = false}) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: multiple, withData: kIsWeb);
    return result?.files ?? const [];
  }

  Future<void> _addSamples() async {
    final picked = await _pickPhotos(multiple: true);
    if (!mounted) return;
    final free = WriterApplication.maxSamples - _sampleUrls.length - _newSamples.length;
    setState(() => _newSamples.addAll(picked.take(free)));
  }

  Future<void> _send() async {
    setState(() => _isSending = true);
    final sent = await runAction(
      context,
      () => ref.read(writerApplicationControllerProvider).submit(
            widget.user.uid,
            ApplicationDraft(
              fullName: _name.text,
              phone: _phone.text,
              college: _college,
              course: _course.text,
              pageTypes: _pageTypes,
              pagesPerDay: int.tryParse(_pages.text.trim()) ?? 0,
              upiId: _upi.text,
              sampleUrls: _sampleUrls,
              newSamples: _newSamples,
              codePhotoUrl: _codePhotoUrl,
              newCodePhoto: _newCodePhoto,
              agreed: _agreed,
            ),
          ),
      success: 'Application sent',
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    if (sent) widget.onSent();
  }

  @override
  Widget build(BuildContext context) {
    final code = WriterApplication.codeFor(widget.user.uid);
    final hasCodePhoto = _newCodePhoto != null || _codePhotoUrl.isNotEmpty;
    final sampleCount = _sampleUrls.length + _newSamples.length;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.previous?.status == 'changes_needed')
          Card(
            color: Colors.orange[50],
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Please correct this'),
              subtitle: Text(widget.previous!.note),
            ),
          )
        else
          const Text('Write assignments and earn. We check every writer, so please fill this in truthfully. '
              'Students never see your name, phone number or college.'),
        _title('About you'),
        _field(_name, 'Full name, as on your college ID', capitals: TextCapitalization.words),
        _field(_phone, 'Mobile number', type: TextInputType.phone, prefix: '+91 ', helper: 'We will call this number.'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
              side: const BorderSide(color: Colors.black45), borderRadius: BorderRadius.circular(4)),
          title: Text(_college?.name ?? 'Choose your college'),
          subtitle: _college == null ? null : Text(_college!.city),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final college = await pickCollege(context, selected: _college);
            if (college != null && mounted) setState(() => _college = college);
          },
        ),
        const SizedBox(height: 16),
        _field(_course, 'Course and year', hint: 'B.Tech CSE, 2nd year'),
        _title('Your work'),
        for (final (type, label) in const [('A4', 'A4 assignments and practical files'), ('EdSheet', 'Ed Sheets (engineering drawing)')])
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(label),
            value: _pageTypes.contains(type),
            onChanged: (on) => setState(() => on == true ? _pageTypes.add(type) : _pageTypes.remove(type)),
          ),
        _field(_pages, 'A4 pages you can write in a day',
            type: TextInputType.number, helper: 'Be honest: we use this to choose orders you can finish.'),
        _title('Your handwriting'),
        const Text('Photos of 2 to 4 pages you wrote. Hide any name, roll number or phone number.'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, url) in _sampleUrls.indexed)
              InputChip(label: Text('Page ${index + 1}'), onDeleted: () => setState(() => _sampleUrls.remove(url))),
            for (final (index, photo) in _newSamples.indexed)
              InputChip(
                  label: Text('Page ${_sampleUrls.length + index + 1}'),
                  onDeleted: () => setState(() => _newSamples.remove(photo))),
            if (sampleCount < WriterApplication.maxSamples)
              ActionChip(avatar: const Icon(Icons.add_a_photo, size: 18), label: const Text('Add photos'), onPressed: _addSamples),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          color: brandColor.withValues(alpha: 0.12),
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Prove it is your handwriting', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                const Text('On a blank page, write this code, today\'s date and three lines from any book. '
                    'Then take a photo of the page.'),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: SelectableText(code, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await _pickPhotos();
                    if (picked.isNotEmpty && mounted) setState(() => _newCodePhoto = picked.first);
                  },
                  icon: Icon(hasCodePhoto ? Icons.check_circle : Icons.add_a_photo),
                  label: Text(hasCodePhoto ? 'Photo added. Change' : 'Add the photo'),
                ),
              ],
            ),
          ),
        ),
        _title('Payment'),
        _field(_upi, 'UPI ID', type: TextInputType.emailAddress, hint: 'name@okaxis', helper: 'We pay your earnings here.'),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _agreed,
          onChanged: (on) => setState(() => _agreed = on ?? false),
          title: const Text('I agree to the writer rules'),
          subtitle: const Text('I will not share contact details with students or take orders outside AssignMates. '
              'AssignMates may save my phone model, Android version, app version and a device ID to stop fake accounts.'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _isSending ? null : _send,
          child: Text(_isSending ? 'Sending photos…' : 'Send application'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 12),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );

  Widget _field(TextEditingController controller, String label,
          {TextInputType? type,
          String? hint,
          String? helper,
          String? prefix,
          TextCapitalization capitals = TextCapitalization.none}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: controller,
          keyboardType: type,
          textCapitalization: capitals,
          decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, prefixText: prefix),
        ),
      );
}
