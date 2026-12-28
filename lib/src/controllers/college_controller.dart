import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/college_model.dart';
import '../services/firestore_service.dart';
import '../utils/app_exception.dart';
import '../utils/contact_filter.dart';
import '../utils/place.dart';

final collegeControllerProvider = Provider((ref) => CollegeController(ref.watch(firestoreServiceProvider)));

/// The shared college list: students add to it, admins keep it clean.
class CollegeController {
  final FirestoreService db;
  const CollegeController(this.db);

  /// The college with this name, added to the list if it is new. Another
  /// spelling of a known college returns the known one.
  Future<College> findOrAdd(String name, String city, {required String addedBy}) async {
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final cleanCity = canonicalCity(city);
    if (placeKey(cleanCity).length < 3) throw const AppException('Choose your city.');
    if (placeKey(cleanName).length < 3 || cleanName.length > 100) {
      throw const AppException('Write the full name of your college.');
    }
    // Writers see the college as the delivery area.
    if (containsContactInfo('$cleanName $cleanCity')) throw const AppException(contactInfoMessage);

    final college = College(id: collegeKeyFor(cleanName, cleanCity), name: cleanName, city: cleanCity);
    final existing = await _find(college.id);
    if (existing != null) return existing;
    await db.createCollege(college, addedBy: addedBy);
    return college;
  }

  /// Follows merges, so an old spelling leads to the college that is in use.
  Future<College?> _find(String id) async {
    var college = await db.getCollege(id);
    for (var hops = 0; college?.mergedInto != null && hops < 5; hops++) {
      college = await db.getCollege(college!.mergedInto!) ?? college;
    }
    return college;
  }

  Future<College> latest(College college) async => await _find(college.id) ?? college;

  /// Shows the college in search. [name] corrects the spelling for everyone.
  Future<void> verify(College college, {required String name}) async {
    final cleanName = name.trim();
    if (placeKey(cleanName).length < 3) throw const AppException('Enter the college name.');
    final fixed = College(id: college.id, name: cleanName, city: college.city, isVerified: true);
    await db.updateCollege(college.id, fixed.toMap());
    if (cleanName != college.name) await db.moveCollegeUsers(college.id, fixed);
  }

  /// Joins a wrong spelling to the right college and moves its people there.
  Future<void> merge(College wrong, College right) async {
    final target = await latest(right);
    if (target.id == wrong.id) throw const AppException('These are already the same college.');
    await db.updateCollege(wrong.id, {'status': 'merged', 'mergedInto': target.id});
    await db.moveCollegeUsers(wrong.id, target);
  }

  /// Adds the colleges that people typed before this list existed. Safe to run
  /// again. Returns how many accounts were linked.
  Future<int> importFromUsers(String adminId) async {
    var linked = 0;
    for (final user in await db.getAllUsers()) {
      if ((user.collegeKey ?? '').isNotEmpty || (user.collegeId ?? '').trim().isEmpty) continue;
      try {
        final college = await findOrAdd(user.collegeId!, user.city ?? '', addedBy: adminId);
        await db.updateUser(user.uid,
            {'collegeId': college.name, 'collegeKey': college.id, 'city': college.city});
        linked++;
      } on AppException {
        continue; // No city, or not a real name. The user can choose again.
      }
    }
    return linked;
  }
}
