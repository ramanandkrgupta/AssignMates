import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../controllers/college_controller.dart';
import '../../models/college_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/writer_provider.dart';
import '../../themes/form.dart';
import '../../widgets/run_action.dart';

/// Colleges that students added. An admin approves each one, or joins it to a
/// college that is already in the list.
class CollegesScreen extends ConsumerStatefulWidget {
  const CollegesScreen({super.key});

  @override
  ConsumerState<CollegesScreen> createState() => _CollegesScreenState();
}

class _CollegesScreenState extends ConsumerState<CollegesScreen> {
  String _query = '';
  bool _isBusy = false;

  Future<void> _run(Future<void> Function(CollegeController) action, [String? success]) async {
    setState(() => _isBusy = true);
    await runAction(context, () => action(ref.read(collegeControllerProvider)), success: success);
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _import() async {
    final adminId = ref.read(authStateProvider).value?.uid;
    if (adminId == null) return;
    var linked = 0;
    await _run((controller) async => linked = await controller.importFromUsers(adminId));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$linked accounts linked to a college')));
    }
  }

  Future<void> _edit(College college, List<College> verified) async {
    final result = await showDialog<Object>(
      context: context,
      builder: (_) => _CollegeDialog(
        college: college,
        others: verified.where((c) => c.id != college.id && c.city == college.city).toList(),
      ),
    );
    if (result is String) await _run((c) => c.verify(college, name: result), 'Saved');
    if (result is College) await _run((c) => c.merge(college, result), 'Joined to ${result.name}');
  }

  @override
  Widget build(BuildContext context) {
    final all = (ref.watch(allCollegesProvider).value ?? const <College>[])
        .where((c) => c.mergedInto == null)
        .toList();
    final verified = all.where((c) => c.isVerified).toList();
    final waiting = all.where((c) => !c.isVerified).toList();
    return Theme(
      data: formTheme,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Colleges'),
          actions: [
            PopupMenuButton<void>(
              itemBuilder: (_) => [
                PopupMenuItem(onTap: _isBusy ? null : _import, child: const Text('Add colleges from existing users')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            if (_isBusy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                onChanged: (text) => setState(() => _query = text),
                decoration: const InputDecoration(labelText: 'Search', prefixIcon: Icon(Icons.search)),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _heading('New: check these (${waiting.length})'),
                  for (final college in waiting.where((c) => c.matches(_query)))
                    _tile(college, verified,
                        hint: verified.where(college.looksLike).map((c) => c.name).firstOrNull),
                  _heading('In the list (${verified.length})'),
                  for (final college in verified.where((c) => c.matches(_query))) _tile(college, verified),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );

  Widget _tile(College college, List<College> verified, {String? hint}) => Card(
        child: ListTile(
          title: Text(college.name),
          subtitle: Text(hint == null ? college.city : '${college.city} · May be the same as $hint'),
          trailing: const Icon(Icons.edit_outlined),
          onTap: _isBusy ? null : () => _edit(college, verified),
        ),
      );
}

/// Returns a `String` to approve with that name, or a `College` to join.
class _CollegeDialog extends StatefulWidget {
  final College college;
  final List<College> others;

  const _CollegeDialog({required this.college, required this.others});

  @override
  State<_CollegeDialog> createState() => _CollegeDialogState();
}

class _CollegeDialogState extends State<_CollegeDialog> {
  late final _name = TextEditingController(text: widget.college.name);
  late College? _same = widget.others.where(widget.college.looksLike).firstOrNull;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.college.isVerified ? 'Edit college' : 'Check college'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: _name, maxLines: null, decoration: const InputDecoration(labelText: 'Official name')),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.pop(context, _name.text),
                child: Text(widget.college.isVerified ? 'Save name' : 'Correct: add to list'),
              ),
              if (widget.others.isNotEmpty) ...[
                const Divider(height: 32),
                const Text('Or it is another name for:'),
                DropdownButton<College>(
                  isExpanded: true,
                  value: _same,
                  hint: const Text('Choose a college'),
                  items: [
                    for (final other in widget.others)
                      DropdownMenuItem(value: other, child: Text(other.name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (college) => setState(() => _same = college),
                ),
                OutlinedButton(
                  onPressed: _same == null ? null : () => Navigator.pop(context, _same),
                  child: const Text('Join them'),
                ),
              ],
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
      );
}
