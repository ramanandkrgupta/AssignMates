import 'package:flutter/material.dart';

/// Asks for a reason. Returns null when cancelled.
Future<String?> askReason(BuildContext context, {required String title, required String button}) =>
    showDialog<String>(context: context, builder: (_) => _ReasonDialog(title: title, button: button));

class _ReasonDialog extends StatefulWidget {
  final String title;
  final String button;

  const _ReasonDialog({required this.title, required this.button});

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _reason,
          autofocus: true,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'The person will see this'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: _reason.text.trim().length < 5 ? null : () => Navigator.pop(context, _reason.text.trim()),
            child: Text(widget.button),
          ),
        ],
      );
}
