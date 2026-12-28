import 'package:flutter/material.dart';
import '../models/order_rules.dart';
import '../models/request_model.dart';
import '../utils/app_exception.dart';

/// Asks an admin for the student's price and the writer's pay. Closes with
/// `true` once [onSave] has worked.
class PriceDialog extends StatefulWidget {
  final RequestModel request;
  final String title;
  final double price;
  final Future<void> Function(double price, double payout) onSave;

  const PriceDialog(
      {super.key, required this.request, required this.title, required this.price, required this.onSave});

  @override
  State<PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<PriceDialog> {
  late final _price = TextEditingController(text: widget.price.toStringAsFixed(0));
  late final _payout = TextEditingController(text: widget.request.writerPayout?.toStringAsFixed(0));
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    _payout.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // A paid price must stay exactly as it is, including any paise.
    final price = widget.request.canEditPrice ? double.tryParse(_price.text.trim()) : widget.request.budget;
    final payout = double.tryParse(_payout.text.trim());
    if (price == null || payout == null) {
      return setState(() => _error = 'Enter the price and the writer\'s pay.');
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(price, payout);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Assigning writer failed: $e');
      if (mounted) {
        setState(() {
          _error = messageFor(e);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.request.pageCount} pages, ${widget.request.pageType}'),
          TextField(
            controller: _price,
            enabled: widget.request.canEditPrice,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Student pays, including delivery',
              prefixText: '₹ ',
              helperText: !widget.request.canEditPrice
                  ? 'Fixed: the student has already paid'
                  : widget.request.quotedTotal > 0
                      ? 'The student was shown ₹${widget.request.quotedTotal.toStringAsFixed(0)} before delivery'
                      : null,
              helperMaxLines: 2,
            ),
          ),
          TextField(
            controller: _payout,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Writer earns', prefixText: '₹ ', errorText: _error, errorMaxLines: 3),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: _saving ? null : _submit, child: const Text('Save')),
      ],
    );
  }
}
