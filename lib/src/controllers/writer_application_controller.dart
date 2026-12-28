import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/college_model.dart';
import '../models/order_rules.dart';
import '../models/writer_application_model.dart';
import '../services/cloudinary_service.dart';
import '../services/device_service.dart';
import '../services/firestore_service.dart';
import '../utils/app_exception.dart';
import '../utils/phone.dart';
import 'college_controller.dart';

final writerApplicationControllerProvider = Provider((ref) => WriterApplicationController(
    ref.watch(firestoreServiceProvider), cloudinaryServiceProvider, ref.watch(deviceServiceProvider)));

/// What the applicant filled in. Photos are either already uploaded (when an
/// application is corrected) or new files.
class ApplicationDraft {
  final String fullName;
  final String phone;
  final College? college;
  final String course;
  final Set<String> pageTypes;
  final int pagesPerDay;
  final String upiId;
  final List<String> sampleUrls;
  final List<PlatformFile> newSamples;
  final String codePhotoUrl;
  final PlatformFile? newCodePhoto;
  final bool agreed;

  const ApplicationDraft({
    required this.fullName,
    required this.phone,
    required this.college,
    required this.course,
    required this.pageTypes,
    required this.pagesPerDay,
    required this.upiId,
    required this.agreed,
    this.sampleUrls = const [],
    this.newSamples = const [],
    this.codePhotoUrl = '',
    this.newCodePhoto,
  });

  /// What is missing or wrong, or null when it can be sent.
  String? get problem {
    final samples = sampleUrls.length + newSamples.length;
    if (!RegExp(r'\S{2,}\s+\S+').hasMatch(fullName.trim())) return 'Enter your full name, as on your college ID.';
    if (normalizePhone(phone) == null) return 'Enter a valid 10-digit mobile number.';
    if (college == null) return 'Choose your college.';
    if (course.trim().length < 2) return 'Enter your course and year.';
    if (pageTypes.isEmpty) return 'Choose the type of work you can do.';
    if (pagesPerDay < 1 || pagesPerDay > 100) return 'Enter how many pages you can write in a day (1 to 100).';
    if (!RegExp(r'^[\w.\-]{2,}@[a-zA-Z][a-zA-Z0-9]+$').hasMatch(upiId.trim())) {
      return 'Enter a valid UPI ID, such as name@okaxis.';
    }
    if (samples < WriterApplication.minSamples || samples > WriterApplication.maxSamples) {
      return 'Add ${WriterApplication.minSamples} to ${WriterApplication.maxSamples} photos of your handwriting.';
    }
    if (codePhotoUrl.isEmpty && newCodePhoto == null) return 'Add the photo of the page with your code.';
    return agreed ? null : 'Please accept the writer rules.';
  }
}

class WriterApplicationController {
  final FirestoreService db;
  final CloudinaryService _uploads;
  final DeviceService _device;

  const WriterApplicationController(this.db, this._uploads, this._device);

  Future<void> submit(String uid, ApplicationDraft draft) async {
    final problem = draft.problem;
    if (problem != null) throw AppException(problem);
    final previous = await db.getWriterApplication(uid);
    if (previous != null && !previous.canEdit) {
      throw const AppException('This application is closed. Contact support if this is a mistake.');
    }
    final samples = [
      ...draft.sampleUrls,
      for (final photo in draft.newSamples) await _uploads.uploadFile(file: photo, folder: 'writer_samples'),
    ];
    final newCode = draft.newCodePhoto;
    final codePhoto = newCode == null
        ? draft.codePhotoUrl
        : await _uploads.uploadFile(file: newCode, folder: 'writer_verification');
    final college = draft.college!;
    await db.saveWriterApplication(WriterApplication(
      uid: uid,
      fullName: draft.fullName.trim(),
      phone: normalizePhone(draft.phone)!,
      collegeName: college.name,
      collegeKey: college.id,
      city: college.city,
      course: draft.course.trim(),
      pageTypes: draft.pageTypes.toList()..sort(),
      pagesPerDay: draft.pagesPerDay,
      upiId: draft.upiId.trim().toLowerCase(),
      sampleUrls: samples,
      codePhotoUrl: codePhoto,
      device: await _device.read(),
      submittedAt: DateTime.now(),
    ));
  }

  /// The latest version, if it still waits for an answer. The applicant may
  /// have edited it while the admin was reading.
  Future<WriterApplication> _fresh(WriterApplication seen) async {
    final latest = await db.getWriterApplication(seen.uid);
    if (latest == null || !latest.isPending || latest.submittedAt != seen.submittedAt) {
      throw const AppException('This application has changed. Open it again.');
    }
    return latest;
  }

  /// Makes the person a writer. [checks] are the steps the admin did by hand.
  Future<void> approve(WriterApplication seen, {required String adminId, required Set<String> checks}) async {
    final application = await _fresh(seen);
    if (!checks.containsAll(requiredChecks(application))) {
      throw const AppException('Finish every check first.');
    }
    final user = await db.getUser(application.uid);
    if (user == null || user.role == 'admin') throw const AppException('This account cannot become a writer.');
    // The college may have been merged since the application was sent.
    final college = await CollegeController(db).latest(College(
        id: application.collegeKey, name: application.collegeName, city: application.city));
    await db.decideWriterApplication(
      application.uid,
      application: {..._decision('approved', '', adminId), 'checks': checks.toList()..sort()},
      user: {
        'role': 'writer',
        'isWriterApproved': true,
        'isAvailable': true,
        'phoneNumber': application.phone,
        'collegeId': college.name,
        'collegeKey': college.id,
        'city': college.city,
        'pageTypes': application.pageTypes,
        'pagesPerDay': application.pagesPerDay,
        // An admin still approves and grades each sample before students see it.
        'sampleWorkUrls': application.sampleUrls,
      },
    );
    await _tell(application.uid, 'You are now a writer', 'Your account is verified. New orders will be offered to you in the app.');
  }

  /// The checks an admin must tick for this application.
  static Set<String> requiredChecks(WriterApplication application) => {
        'called',
        'code',
        'identity',
        if (application.flags?.isNotEmpty ?? true) 'duplicates',
      };

  Future<void> askForChanges(WriterApplication seen, String note, {required String adminId}) async {
    final application = await _fresh(seen);
    _requireNote(note);
    await db.decideWriterApplication(application.uid, application: _decision('changes_needed', note, adminId));
    await _tell(application.uid, 'Please correct your application', note.trim());
  }

  Future<void> reject(WriterApplication seen, String note, {required String adminId}) async {
    final application = await _fresh(seen);
    _requireNote(note);
    await _close(application.uid, 'rejected', note, adminId);
    await _tell(application.uid, 'Application not accepted', note.trim());
  }

  /// Stops an approved writer. They cannot apply again from this account.
  Future<void> suspend(String uid, String note, {required String adminId}) async {
    _requireNote(note);
    await _close(uid, 'suspended', note, adminId);
    await _tell(uid, 'Writer account stopped', note.trim());
  }

  Future<void> _close(String uid, String status, String note, String adminId) async {
    final orders = await db.getWriterRequestsStream(uid).first;
    if (orders.any((order) => !order.isClosed)) {
      throw const AppException('This writer has open orders. Give them to another writer first.');
    }
    final user = await db.getUser(uid);
    // Writers from before applications existed have no application yet.
    final isNew = await db.getWriterApplication(uid) == null;
    await db.decideWriterApplication(
      uid,
      application: {
        if (isNew) ...{
          'uid': uid,
          'fullName': user?.displayName ?? 'Writer',
          'phone': normalizePhone(user?.phoneNumber ?? '') ?? '',
          'submittedAt': DateTime.now().millisecondsSinceEpoch,
        },
        ..._decision(status, note, adminId),
      },
      user: user?.role == 'writer' ? {'role': 'student', 'isWriterApproved': false, 'isAvailable': false} : null,
    );
  }

  static void _requireNote(String note) {
    if (note.trim().length < 5) throw const AppException('Write the reason. The person will see it.');
  }

  static Map<String, dynamic> _decision(String status, String note, String adminId) => {
        'status': status,
        'note': note.trim(),
        'reviewedBy': adminId,
        'reviewedAt': DateTime.now().millisecondsSinceEpoch,
      };

  Future<void> _tell(String uid, String title, String body) =>
      db.sendNotification(targetUserId: uid, title: title, body: body, type: 'writer_application');
}
