import 'package:flutter/material.dart';
import '../utils/app_exception.dart';

/// Runs a controller action and tells the user how it went. Returns true when
/// it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return true;
  } catch (e) {
    if (e is! AppException) debugPrint('Action failed: $e');
    messenger.showSnackBar(SnackBar(content: Text(messageFor(e)), backgroundColor: Colors.red[800]));
    return false;
  }
}
