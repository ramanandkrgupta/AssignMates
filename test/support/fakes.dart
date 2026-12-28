import 'package:assignmates/src/models/payment_model.dart';
import 'package:assignmates/src/models/pricing_model.dart';
import 'package:assignmates/src/models/request_model.dart';
import 'package:assignmates/src/models/timeline_step.dart';
import 'package:assignmates/src/models/user_model.dart';
import 'package:assignmates/src/models/writer_offer_model.dart';
import 'package:assignmates/src/services/cloudinary_service.dart';
import 'package:assignmates/src/services/firestore_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps one order in memory and remembers what was written. Never touches
/// Firebase.
class FakeFirestoreService extends Fake implements FirestoreService {
  RequestModel? order;
  AppUser? user;

  TimelineStep? step;
  Map<String, dynamic> changes = {};
  PaymentTransaction? payment;
  bool? clearsBalance;
  final notified = <String>[];
  final chat = <String>[];
  final answers = <String, bool>{};
  List<WriterOffer> offers = [];
  DateTime? serviceAliveAt;

  FakeFirestoreService({this.order, this.user});

  @override
  String newRequestId() => 'order-0001';

  @override
  Future<RequestModel?> getRequest(String requestId) async => order;

  @override
  Future<AppUser?> getUser(String uid) async => user;

  @override
  Future<PricingModel> getPricing(String city) async => PricingModel.defaultPricing();

  @override
  Future<void> createRequest(RequestModel request) async => order = request;

  @override
  Future<void> updateRequest(String requestId, Map<String, dynamic> data) async => changes = data;

  @override
  Future<void> answerOffer(String offerId, {required bool accept}) async => answers[offerId] = accept;

  @override
  Stream<List<WriterOffer>> getOpenOffersStream(String writerId) => Stream.value(offers);

  @override
  Stream<DateTime?> getServiceAliveStream() => Stream.value(serviceAliveAt);

  @override
  Future<void> updateUser(String uid, Map<String, dynamic> data) async => changes = data;

  @override
  Future<void> updateRequestStatusWithStep(String requestId, String status, TimelineStep step,
      {Map<String, dynamic>? additionalData}) async {
    this.step = step;
    changes = {'status': status, ...?additionalData};
  }

  @override
  Future<void> recordPayment(String requestId, PaymentTransaction payment, TimelineStep step,
      {required bool clearsBalance}) async {
    this.payment = payment;
    this.step = step;
    this.clearsBalance = clearsBalance;
  }

  @override
  Future<void> sendNotification({
    required String targetUserId,
    required String title,
    required String body,
    String? type,
    Map<String, dynamic>? payload,
  }) async =>
      notified.add(targetUserId);

  @override
  Future<void> sendChatMessage(
          {required String requestId, required String senderId, required String text}) async =>
      chat.add(text);
}

class FakeUploads extends Fake implements CloudinaryService {
  /// Uploading a file with this name fails.
  String? failOn;

  /// Runs during each upload, to change things while it is in progress.
  void Function()? onUpload;

  @override
  Future<String> uploadFile({required PlatformFile file, String folder = 'assignments'}) async {
    onUpload?.call();
    if (file.name == failOn) throw UploadException(file.name);
    return 'https://files.test/$folder/${file.name}';
  }

  @override
  Future<String> uploadRecording({required String path, required String folder}) async =>
      'https://files.test/$folder/$path';
}

PlatformFile file(String name) => PlatformFile(name: name, size: 1);

RequestModel makeOrder({
  String status = 'assigned',
  double budget = 100,
  double paid = 0,
  String? writer = 'writer1',
  String paymentStatus = 'unpaid',
  DateTime? deadline,
  int revisions = 0,
  WriterSearch? matching,
}) =>
    RequestModel(
      id: 'order-0001',
      studentId: 'student1',
      instructions: 'Write it',
      deadline: deadline ?? DateTime(2027, 1, 10),
      revisionCount: revisions,
      matching: matching,
      budget: budget,
      status: status,
      attachmentUrls: const [],
      mediaUrls: const {},
      pageType: 'A4',
      pageCount: 10,
      createdAt: DateTime(2027),
      assignedWriterId: writer,
      paidAmount: paid,
      paymentStatus: paymentStatus,
    );
