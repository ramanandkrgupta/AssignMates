import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/college_model.dart';
import '../models/user_model.dart';
import '../services/firestore_service.dart';
import '../utils/app_exception.dart';
import '../utils/phone.dart';

final profileControllerProvider = Provider((ref) => ProfileController(ref.watch(firestoreServiceProvider)));

class ProfileController {
  final FirestoreService db;
  const ProfileController(this.db);

  static String _phone(String text) =>
      normalizePhone(text) ?? (throw const AppException('Enter a valid 10-digit mobile number.'));

  static Map<String, dynamic> _college(College college) =>
      {'collegeId': college.name, 'collegeKey': college.id, 'city': college.city};

  /// Saves the first-time details in one step.
  Future<void> completeSetup(String uid,
          {required College college, required String phone, String address = ''}) async =>
      db.updateUser(uid, {
        ..._college(college),
        'phoneNumber': _phone(phone),
        if (address.trim().isNotEmpty) 'location': address.trim(),
      });

  Future<void> saveCollege(String uid, College college) => db.updateUser(uid, _college(college));

  Future<void> savePhone(String uid, String phone) async => db.updateUser(uid, {'phoneNumber': _phone(phone)});

  Future<void> saveAddress(String uid, String address) async {
    if (address.trim().length < 5) throw const AppException('Enter your full address.');
    await db.updateUser(uid, {'location': address.trim()});
  }

  /// Admins only. Writers come from approved applications, so that nobody
  /// skips the checks.
  Future<void> changeRole(AppUser user, String role) async {
    if (role == 'writer' && !user.isWriterApproved) {
      throw const AppException(
          'New writers must apply first: Profile > Earn as a writer. Then approve them in Writers > Applications.');
    }
    await db.updateUserRole(user.uid, role);
  }
}
