import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_model.dart';
import '../models/request_model.dart';
import '../models/notification_model.dart';
import '../models/pricing_model.dart';
import '../models/enquiry_model.dart';
import '../models/payment_model.dart';
import '../models/timeline_step.dart';
import '../models/chat_message_model.dart';
import '../models/handwriting_model.dart';
import '../models/college_model.dart';
import '../models/writer_application_model.dart';
import '../models/writer_offer_model.dart';
import '../models/writer_profile_model.dart';
import '../utils/place.dart';

// ... (existing constants)

final firestoreProvider = Provider<FirebaseFirestore>((ref) {
  return FirebaseFirestore.instance;
});

final firestoreServiceProvider = Provider<FirestoreService>((ref) {
  return FirestoreService(ref.read(firestoreProvider));
});

class FirestoreService {
  final FirebaseFirestore _db;

  FirestoreService(this._db);

  CollectionReference get requestsCollection => _db.collection('requests');
  CollectionReference get enquiriesCollection => _db.collection('enquiries');

  Future<void> createUser(AppUser user) async {
    await _db.collection('users').doc(user.uid).set(user.toMap());
  }

  Future<void> updateUser(String uid, Map<String, dynamic> data) async {
    await _db.collection('users').doc(uid).update(data);
  }

  String newRequestId() => _db.collection('requests').doc().id;

  Future<void> createRequest(RequestModel request) async {
    await _db.collection('requests').doc(request.id).set(request.toMap());
  }

  Future<RequestModel?> getRequest(String requestId) async {
    final doc = await _db.collection('requests').doc(requestId).get();
    return doc.exists ? RequestModel.fromMap(doc.data()!) : null;
  }

  Stream<RequestModel?> getRequestStream(String requestId) => _db
      .collection('requests')
      .doc(requestId)
      .snapshots()
      .map((doc) => doc.exists ? RequestModel.fromMap(doc.data()!) : null);

  Future<AppUser?> getUser(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (doc.exists) {
      return AppUser.fromMap(doc.data()!);
    }
    return null;
  }

  Stream<AppUser?> getUserStream(String uid) {
    return _db.collection('users').doc(uid).snapshots().map((snapshot) {
      if (snapshot.exists) {
        return AppUser.fromMap(snapshot.data()!);
      }
      return null;
    });
  }
  Stream<List<RequestModel>> getStudentRequests(String studentId) {
    return _db
        .collection('requests')
        .where('studentId', isEqualTo: studentId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => RequestModel.fromMap(doc.data())).toList();
    });
  }

  Stream<List<RequestModel>> getWriterRequestsStream(String writerId) {
    return _db
        .collection('requests')
        .where('assignedWriterId', isEqualTo: writerId)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => RequestModel.fromMap(doc.data())).toList();
    });
  }

  Future<List<AppUser>> getAllUsers() async {
    final snapshot = await _db.collection('users').get();
    return snapshot.docs.map((doc) => AppUser.fromMap(doc.data())).toList();
  }
  Future<void> updateRequest(String requestId, Map<String, dynamic> data) async {
    await _db.collection('requests').doc(requestId).update(data);
  }
  Future<void> updateUserRole(String uid, String role) async {
    final data = <String, dynamic>{'role': role};
    if (role == 'writer') {
      data['isAvailable'] = true;
    }
    await _db.collection('users').doc(uid).update(data);
  }
  Future<void> updateRequestStatus(String requestId, String status, {Map<String, dynamic>? additionalData}) async {
    final data = <String, dynamic>{'status': status};
    if (additionalData != null) {
      data.addAll(additionalData);
    }
    await _db.collection('requests').doc(requestId).update(data);
  }

  Future<List<RequestModel>> getAllRequests() async {
     final snapshot = await _db.collection('requests').orderBy('createdAt', descending: true).get();
     return snapshot.docs.map((doc) => RequestModel.fromMap(doc.data())).toList();
  }

  Stream<List<RequestModel>> getAllRequestsStream() {
    return _db.collection('requests').orderBy('createdAt', descending: true).snapshots().map((snapshot) {
      return snapshot.docs.map((doc) => RequestModel.fromMap(doc.data())).toList();
    });
  }

  Future<List<AppUser>> getAdmins() async {
    final snapshot = await _db.collection('users').where('role', isEqualTo: 'admin').get();
    return snapshot.docs.map((doc) => AppUser.fromMap(doc.data())).toList();
  }

  Stream<List<AppUser>> getWritersStream() {
    return _db
        .collection('users')
        .where('role', isEqualTo: 'writer')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => AppUser.fromMap(doc.data())).toList();
    });
  }

  Future<void> updateFcmToken(String uid, String? token) async {
    await _db.collection('users').doc(uid).update({'fcmToken': token});
  }

  // --- Notification Methods ---

  Future<void> createNotification(NotificationModel notification) async {
    await _db.collection('notifications').doc(notification.id).set(notification.toMap());
  }

  Future<void> sendNotification({
    required String targetUserId,
    required String title,
    required String body,
    String? type,
    Map<String, dynamic>? payload,
  }) async {
    final docRef = _db.collection('notifications').doc();
    final notification = NotificationModel(
      id: docRef.id,
      targetUserId: targetUserId,
      title: title,
      body: body,
      createdAt: DateTime.now(),
      status: 'pending',
      type: type,
      payload: payload,
    );
    await docRef.set(notification.toMap());
  }

  Stream<List<NotificationModel>> getNotificationsStream(String userId, {bool showAdminNotifications = false}) {
    // Determine the list of targeted user IDs to filter by
    final targetIds = [userId];
    if (showAdminNotifications) {
      targetIds.add('admin');
    }

    return _db
        .collection('notifications')
        .where('targetUserId', whereIn: targetIds)
        .snapshots()
        .map((snapshot) {
      final notifs = snapshot.docs.map((doc) => NotificationModel.fromMap(doc.data())).toList();
      notifs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return notifs;
    });
  }

  Future<void> markNotificationAsRead(String notificationId) async {
    await _db.collection('notifications').doc(notificationId).update({'isRead': true});
  }

  Future<void> markAllNotificationsAsRead(String userId, {bool includeAdmin = false}) async {
    final snapshot = await _db
        .collection('notifications')
        .where('targetUserId', whereIn: [userId, if (includeAdmin) 'admin'])
        .where('isRead', isEqualTo: false)
        .limit(500) // The most that one batch can update
        .get();

    if (snapshot.docs.isEmpty) return;

    final batch = _db.batch();
    for (var doc in snapshot.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  Future<void> deleteNotification(String notificationId) async {
    await _db.collection('notifications').doc(notificationId).delete();
  }

  // --- Pricing Methods ---

  Future<void> setPricing(PricingModel pricing) async {
    print('FirestoreService: Setting pricing for ${pricing.id} with data: ${pricing.toMap()}');
    // Use the pricing.id (which should be city name lowercased or unique id) as doc id
    await _db.collection('pricing').doc(pricing.id).set(pricing.toMap());
  }

  Future<PricingModel> getPricing(String city) async {
    try {
      // 1. The city in any spelling. There is one document per city.
      final snapshot = await _db.collection('pricing').get();
      final key = placeKey(canonicalCity(city));
      for (final doc in snapshot.docs) {
        final pricing = PricingModel.fromMap(doc.data());
        if (key.isNotEmpty && doc.id != 'default' && placeKey(canonicalCity(pricing.city)) == key) return pricing;
      }

      // 2. Fetch default
      final defaultSnapshot = await _db.collection('pricing').doc('default').get();
      if (defaultSnapshot.exists) {
        return PricingModel.fromMap(defaultSnapshot.data()!);
      }
    } catch (e) {
      // ignore
    }

    // 3. Code default
    return PricingModel.defaultPricing();
  }

  Stream<List<PricingModel>> getAllPricingStream() {
    print('FirestoreService: Listening to getAllPricingStream');
    return _db.collection('pricing').snapshots().map((snapshot) {
      print('FirestoreService: Pricing snapshot received. Docs: ${snapshot.docs.length}');
      return snapshot.docs.map((doc) => PricingModel.fromMap(doc.data())).toList();
    });
  }

  Future<void> deletePricing(String id) async {
    if (id == 'default') return; // Protect default
    await _db.collection('pricing').doc(id).delete();
  }

  // --- New Methods for Detailed Flow ---

  /// Saves the payment, the new status and the timeline step in one write, so
  /// an interrupted connection cannot leave an order half updated.
  Future<void> recordPayment(String requestId, PaymentTransaction payment, TimelineStep step,
      {required bool clearsBalance}) async {
    await _db.collection('requests').doc(requestId).update({
      'payments': FieldValue.arrayUnion([payment.toMap()]),
      'paymentStatus': clearsBalance ? 'fully_paid' : 'half_paid',
      // Stays true after the final payment: the order was paid in two parts.
      if (!clearsBalance) 'isHalfPayment': true,
      'paidAmount': FieldValue.increment(payment.amount),
      'status': step.status,
      'timeline': FieldValue.arrayUnion([step.toMap()]),
    });
  }

  Future<void> addTimelineStep(String requestId, TimelineStep step) async {
    await _db.collection('requests').doc(requestId).update({
      'timeline': FieldValue.arrayUnion([step.toMap()]),
      'status': step.status,
    });
  }

  Future<void> updateRequestStatusWithStep(String requestId, String status, TimelineStep step, {Map<String, dynamic>? additionalData}) async {
    final data = <String, dynamic>{
      'status': status,
      'timeline': FieldValue.arrayUnion([step.toMap()]),
    };
    if (additionalData != null) {
      data.addAll(additionalData);
    }
    await _db.collection('requests').doc(requestId).update(data);
  }

  // --- Writer Profiles (safe for students to read) ---

  Stream<List<WriterProfile>> getWriterProfilesStream() {
    return _db.collection('writer_profiles').snapshots().map(
        (snapshot) => snapshot.docs.map((doc) => WriterProfile.fromMap(doc.data())).toList());
  }

  Future<WriterProfile?> getWriterProfile(String writerId) async {
    final doc = await _db.collection('writer_profiles').doc(writerId).get();
    return doc.exists ? WriterProfile.fromMap(doc.data()!) : null;
  }

  Future<void> saveHandwritingReview(String writerId, HandwritingReview review,
      {required List<String> approvedSampleUrls, required String reviewedBy}) async {
    await _db.collection('users').doc(writerId).update({
      'approvedSampleUrls': approvedSampleUrls,
      'handwriting': {
        ...review.toMap(),
        'reviewedBy': reviewedBy,
        'reviewedAt': DateTime.now().millisecondsSinceEpoch,
      },
    });
  }

  // --- Colleges ---

  /// Colleges an admin has checked.
  Stream<List<College>> getCollegesStream() => _colleges(
      _db.collection('colleges').where('status', isEqualTo: 'verified'));

  /// Every college, for admins.
  Stream<List<College>> getAllCollegesStream() => _colleges(_db.collection('colleges'));

  Stream<List<College>> _colleges(Query<Map<String, dynamic>> query) => query.snapshots().map((snapshot) =>
      snapshot.docs.map((doc) => College.fromMap(doc.id, doc.data())).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  Future<College?> getCollege(String id) async {
    final doc = await _db.collection('colleges').doc(id).get();
    return doc.exists ? College.fromMap(doc.id, doc.data()!) : null;
  }

  Future<void> createCollege(College college, {required String addedBy}) async {
    await _db.collection('colleges').doc(college.id).set({
      ...college.toMap(),
      'addedBy': addedBy,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> updateCollege(String id, Map<String, dynamic> data) async {
    await _db.collection('colleges').doc(id).update(data);
  }

  /// Gives everyone at college [fromId] the name and ID of [to].
  Future<void> moveCollegeUsers(String fromId, College to) async {
    final users = await _db.collection('users').where('collegeKey', isEqualTo: fromId).get();
    for (var start = 0; start < users.docs.length; start += 400) {
      final batch = _db.batch();
      for (final doc in users.docs.skip(start).take(400)) {
        batch.update(doc.reference, {'collegeId': to.name, 'collegeKey': to.id, 'city': to.city});
      }
      await batch.commit();
    }
  }

  // --- Writer Applications ---

  DocumentReference<Map<String, dynamic>> _application(String uid) =>
      _db.collection('writer_applications').doc(uid);

  Future<WriterApplication?> getWriterApplication(String uid) async {
    final doc = await _application(uid).get();
    return doc.exists ? WriterApplication.fromMap(doc.data()!) : null;
  }

  Stream<WriterApplication?> getWriterApplicationStream(String uid) => _application(uid)
      .snapshots()
      .map((doc) => doc.exists ? WriterApplication.fromMap(doc.data()!) : null);

  /// All applications, newest first, for admins.
  Stream<List<WriterApplication>> getWriterApplicationsStream() => _db
      .collection('writer_applications')
      .orderBy('submittedAt', descending: true)
      .snapshots()
      .map((snapshot) => snapshot.docs.map((doc) => WriterApplication.fromMap(doc.data())).toList());

  Future<void> saveWriterApplication(WriterApplication application) async {
    await _application(application.uid).set(application.toMap(), SetOptions(merge: true));
  }

  /// Saves an admin's decision and the change to the account together.
  Future<void> decideWriterApplication(String uid,
      {required Map<String, dynamic> application, Map<String, dynamic>? user}) async {
    final batch = _db.batch();
    batch.set(_application(uid), application, SetOptions(merge: true));
    if (user != null) batch.update(_db.collection('users').doc(uid), user);
    await batch.commit();
  }

  // --- Writer Offers ---

  Stream<List<WriterOffer>> getOpenOffersStream(String writerId) {
    return _db
        .collection('offers')
        .where('writerId', isEqualTo: writerId)
        .where('status', isEqualTo: 'open')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => WriterOffer.fromMap(doc.id, doc.data())).toList());
  }

  Future<void> answerOffer(String offerId, {required bool accept}) async {
    await _db.collection('offers').doc(offerId).update({'response': accept ? 'accept' : 'decline'});
  }

  /// When the notification service was last known to be running.
  Stream<DateTime?> getServiceAliveStream() {
    return _db.collection('settings').doc('service_status').snapshots().map((doc) {
      final aliveAt = doc.data()?['aliveAt'];
      return aliveAt == null ? null : DateTime.fromMillisecondsSinceEpoch(aliveAt);
    });
  }

  // --- Order Chat ---

  /// Messages the server has checked and delivered, oldest first.
  Stream<List<ChatMessage>> getOrderMessagesStream(String requestId) {
    return _db
        .collection('requests')
        .doc(requestId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((snapshot) => snapshot.docs.reversed
            .map((doc) => ChatMessage.fromMap(doc.id, doc.data()))
            .toList());
  }

  /// Messages still being checked, or blocked. Admins see everyone's; others
  /// must pass their own [senderId].
  Stream<List<ChatMessage>> getOrderOutboxStream(String requestId, {String? senderId}) {
    Query<Map<String, dynamic>> query =
        _db.collection('chat_outbox').where('requestId', isEqualTo: requestId);
    if (senderId != null) query = query.where('senderId', isEqualTo: senderId);
    return query.snapshots().map((snapshot) =>
        snapshot.docs.map((doc) => ChatMessage.fromMap(doc.id, doc.data())).toList());
  }

  Future<void> sendChatMessage({required String requestId, required String senderId, required String text}) async {
    await _db.collection('chat_outbox').add({
      'requestId': requestId,
      'senderId': senderId,
      'text': text,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // --- Enquiry Methods ---

  Future<void> submitEnquiry(EnquiryModel enquiry) async {
    await _db.collection('enquiries').doc(enquiry.id).set(enquiry.toMap());
  }

  Stream<List<EnquiryModel>> getEnquiriesStream() {
    return _db.collection('enquiries')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => EnquiryModel.fromMap(doc.data())).toList();
    });
  }

  Future<void> resolveEnquiry(String id) async {
    await _db.collection('enquiries').doc(id).update({'isResolved': true});
  }

  // --- Community Links Methods ---

  Future<void> updateCommunityLinks(Map<String, String> links) async {
    await _db.collection('settings').doc('community_links').set(links);
  }

  Stream<Map<String, String>> getCommunityLinksStream() {
    return _db.collection('settings').doc('community_links').snapshots().map((snapshot) {
      if (snapshot.exists) {
        return Map<String, String>.from(snapshot.data()!);
      }
      return {};
    });
  }
}

