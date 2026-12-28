import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/college_model.dart';
import '../models/writer_application_model.dart';
import '../services/firestore_service.dart';
import 'auth_provider.dart';

/// The signed-in user's own application, or null if they have not applied.
final myApplicationProvider = StreamProvider.autoDispose<WriterApplication?>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(null);
  return ref.watch(firestoreServiceProvider).getWriterApplicationStream(uid);
});

/// Every application. Admins only.
final writerApplicationsProvider = StreamProvider.autoDispose<List<WriterApplication>>(
    (ref) => ref.watch(firestoreServiceProvider).getWriterApplicationsStream());

/// Colleges that show in search.
final collegesProvider =
    StreamProvider.autoDispose<List<College>>((ref) => ref.watch(firestoreServiceProvider).getCollegesStream());

/// Every college, including new and merged ones. Admins only.
final allCollegesProvider =
    StreamProvider.autoDispose<List<College>>((ref) => ref.watch(firestoreServiceProvider).getAllCollegesStream());
