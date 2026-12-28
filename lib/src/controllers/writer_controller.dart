import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/handwriting_model.dart';
import '../models/order_rules.dart';
import '../models/user_model.dart';
import '../models/writer_offer_model.dart';
import '../services/cloudinary_service.dart';
import '../services/firestore_service.dart';
import '../utils/app_exception.dart';
import 'order_actions.dart';

final writerControllerProvider = Provider(
    (ref) => WriterController(ref.watch(firestoreServiceProvider), cloudinaryServiceProvider));

/// A writer's proof and handwriting samples, and the admin's review of them.
class WriterController extends OrderActions {
  static const maxProofPhotos = 4;
  static const maxSamples = 4;

  final CloudinaryService _uploads;

  const WriterController(super.db, this._uploads);

  Future<void> submitProof(String orderId, List<PlatformFile> photos) async {
    if (photos.isEmpty) throw const AppException('Add at least one photo.');
    if (photos.length > maxProofPhotos) {
      throw const AppException('You can add up to $maxProofPhotos photos.');
    }
    await freshOrder(orderId, (o) => o.canWriterSubmitProof);
    final urls = [
      for (final photo in photos)
        await _uploads.uploadFile(file: photo, folder: 'verification_proofs/$orderId'),
    ];
    // Uploading can take minutes; the order may have been cancelled meanwhile.
    final order = await freshOrder(orderId, (o) => o.canWriterSubmitProof);
    await moveOrder(
      order,
      'review_pending',
      title: 'Proof Submitted',
      description: 'Your work is ready. Check the photos, then accept it or ask for a correction.',
      notify: {'student', 'admin'},
      messages: {'admin': 'The writer uploaded proof photos.'},
      changes: {'verificationPhotos': urls},
    );
  }

  /// The server decides who gets the order: the first writer to accept.
  Future<void> answerOffer(WriterOffer offer, {required bool accept, DateTime? now}) async {
    if (offer.isExpired(now ?? DateTime.now())) throw const AppException('This offer has ended.');
    await db.answerOffer(offer.id, accept: accept);
  }

  Future<void> addSamples(AppUser writer, List<PlatformFile> photos) async {
    final free = maxSamples - writer.sampleWorkUrls.length;
    if (photos.length > free) {
      throw AppException('You can add $free more. The limit is $maxSamples samples.');
    }
    final urls = [
      for (final photo in photos) await _uploads.uploadFile(file: photo, folder: 'writer_samples'),
    ];
    await db.updateUser(writer.uid, {
      'sampleWorkUrls': [...writer.sampleWorkUrls, ...urls],
    });
  }

  Future<void> removeSample(AppUser writer, String url) => db.updateUser(writer.uid, {
        'sampleWorkUrls': writer.sampleWorkUrls.where((u) => u != url).toList(),
      });

  Future<void> saveReview(String writerId, HandwritingReview review,
          {required Set<String> approvedSamples, required String adminId}) =>
      db.saveHandwritingReview(writerId, review,
          approvedSampleUrls: approvedSamples.toList(), reviewedBy: adminId);
}
