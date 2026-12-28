import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The open tab of each role's home, so that other screens can switch it.
final homeTabIndexProvider = StateProvider<int>((ref) => 0);
final writerTabIndexProvider = StateProvider<int>((ref) => 0);
final adminTabIndexProvider = StateProvider<int>((ref) => 0);
