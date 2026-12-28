import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../models/writer_application_model.dart';
import '../../providers/writer_provider.dart';
import '../../themes/form.dart';
import 'writer_application_review_screen.dart';

/// People who want to write. The ones waiting for an answer come first.
class WriterApplicationsScreen extends ConsumerWidget {
  const WriterApplicationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Theme(
      data: formTheme,
      child: Scaffold(
        appBar: AppBar(title: const Text('Writer applications')),
        body: ref.watch(writerApplicationsProvider).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => const Center(child: Text('Could not load applications.')),
              data: (all) {
                if (all.isEmpty) return const Center(child: Text('No applications yet.'));
                final waiting = all.where((a) => a.isPending).toList();
                final others = all.where((a) => !a.isPending).toList();
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _heading('Waiting for you (${waiting.length})'),
                    // Longest wait first.
                    for (final application in waiting.reversed) _tile(context, application),
                    if (others.isNotEmpty) _heading('Already answered'),
                    for (final application in others) _tile(context, application),
                  ],
                );
              },
            ),
      ),
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );

  Widget _tile(BuildContext context, WriterApplication application) => Card(
        child: ListTile(
          leading: Icon(switch (application.status) {
            'pending' => Icons.hourglass_top,
            'approved' => Icons.verified,
            'changes_needed' => Icons.edit_note,
            _ => Icons.block,
          }),
          title: Text(application.fullName),
          subtitle: Text([
            application.collegeName,
            DateFormat('d MMM, h:mm a').format(application.submittedAt),
            if (application.isPending && (application.flags?.isNotEmpty ?? false)) 'Matches another account',
            if (!application.isPending) application.status.replaceAll('_', ' '),
          ].where((part) => part.isNotEmpty).join(' · ')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => WriterApplicationReviewScreen(application: application))),
        ),
      );
}
