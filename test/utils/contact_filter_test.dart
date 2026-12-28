import 'dart:convert';
import 'dart:io';
import 'package:assignmates/src/utils/attachments.dart';
import 'package:assignmates/src/utils/contact_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The Node service is tested with the same file.
  final cases = jsonDecode(File('test/fixtures/contact_cases.json').readAsStringSync()) as Map;

  for (final text in (cases['blocked'] as List).cast<String>()) {
    test('blocks: $text', () => expect(containsContactInfo(text), isTrue));
  }
  for (final text in (cases['allowed'] as List).cast<String>()) {
    test('allows: $text', () => expect(containsContactInfo(text), isFalse));
  }

  test('every attachment lands in exactly one group', () {
    final urls = [
      'https://x/requests/audio/a.aac',
      'https://x/requests/audio/b.aac',
      'https://x/v1/requests/pdfs/c.pdf',
      'https://x/v1/d.JPG?w=1',
      'https://x/requests/videos/e.mp4',
      'https://x/unknown',
    ];
    final files = Attachments(urls, voiceNoteUrl: urls.first);
    expect(files.audio, urls.sublist(0, 2));
    expect(files.documents, [urls[2], urls[5]]);
    expect(files.images, [urls[3]]);
    expect(files.videos, [urls[4]]);
  });
}
