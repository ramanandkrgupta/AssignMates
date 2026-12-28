import 'dart:convert';
import 'dart:io';
import 'package:assignmates/src/models/college_model.dart';
import 'package:assignmates/src/utils/phone.dart';
import 'package:assignmates/src/utils/place.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cities and colleges in any spelling, the same as in the service', () {
    final cases = jsonDecode(File('test/fixtures/place_cases.json').readAsStringSync()) as Map;
    for (final [text, city] in cases['cities']) {
      expect(canonicalCity(text), city);
    }
    for (final [name, city, key] in cases['keys']) {
      expect(collegeKeyFor(name, city), key);
    }
  });

  test('colleges are found by part of the name, any spelling, or initials', () {
    const college = College(
        id: '1', name: 'Shri Govindram Seksaria Institute of Technology and Science', city: 'Indore');
    expect(['', 'govindram', 'SGSITS', 's.g.s.i.t.s', 'SEKSARIA inst'].where((q) => !college.matches(q)), isEmpty);
    expect(college.matches('MANIT'), isFalse);
    expect(college.looksLike(const College(id: '2', name: 'SGSITS', city: 'indore')), isTrue);
    expect(college.looksLike(const College(id: '2', name: 'SGSITS', city: 'Bhopal')), isFalse);
  });

  test('phone numbers', () {
    expect(['+91 98765 43210', '09876543210', '9876543210'].map(normalizePhone).toSet(), {'9876543210'});
    expect(['', '12345', '1234567890', '9999999999', '98765432101'].map(normalizePhone).nonNulls, isEmpty);
  });
}
