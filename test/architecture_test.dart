import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Keeps the layers apart. See docs/architecture.md.
void main() {
  Iterable<File> dartFiles(String dir) => Directory('lib/src/$dir')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));

  void forbid(String dir, String reason, RegExp pattern, {Set<String> except = const {}}) {
    test('$dir: $reason', () {
      final offenders = dartFiles(dir)
          .where((f) => !except.contains(f.uri.pathSegments.last))
          .where((f) => pattern.hasMatch(f.readAsStringSync()))
          .map((f) => f.path);
      expect(offenders, isEmpty);
    });
  }

  forbid('models', 'do not know about services, controllers or screens',
      RegExp(r"import .*/(services|controllers|screens|widgets)/"));
  forbid('services', 'do not know about controllers or screens',
      RegExp(r"import .*/(controllers|screens|widgets)/"));
  forbid('controllers', 'do not know about the user interface',
      RegExp(r"import .*(/(screens|widgets)/|flutter/(material|widgets|cupertino))"));
  forbid('screens', 'change orders only through a controller',
      RegExp(r'firestoreService(Provider\))?\s*\.'
          r'(updateRequest\w*|createRequest|recordPayment|saveHandwritingReview|sendChatMessage)\('),
      // Old screens that nothing opens.
      except: {'admin_request_details_screen.dart', 'writer_request_details_screen.dart'});
}
