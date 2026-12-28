import '../utils/place.dart';

/// A college in the shared list. Students add the ones that are missing, and
/// they appear in search after an admin checks them.
class College {
  final String id;
  final String name;
  final String city;
  final bool isVerified;

  /// Set when an admin found that this is another spelling of that college.
  final String? mergedInto;

  const College({
    required this.id,
    required this.name,
    required this.city,
    this.isVerified = false,
    this.mergedInto,
  });

  /// Matches part of the name in any spelling, or its initials: "sgsits" finds
  /// "Shri Govindram Seksaria Institute of Technology and Science".
  bool matches(String query) {
    final key = placeKey(query);
    return key.isEmpty || placeKey(name).contains(key) || (key.length > 1 && _initials.startsWith(key));
  }

  String get _initials => name
      .toLowerCase()
      .split(RegExp(r'[\s,.()&-]+'))
      .where((word) => word.isNotEmpty && !const {'of', 'and', 'the', 'for'}.contains(word))
      .map((word) => word[0])
      .join();

  /// Probably the same college under another name. Used to suggest merges.
  bool looksLike(College other) =>
      id != other.id &&
      placeKey(city) == placeKey(other.city) &&
      (matches(other.name) || other.matches(name));

  Map<String, dynamic> toMap() => {'name': name, 'city': city, 'status': isVerified ? 'verified' : 'new'};

  factory College.fromMap(String id, Map<String, dynamic> map) => College(
        id: id,
        name: map['name'] ?? '',
        city: map['city'] ?? '',
        isVerified: map['status'] == 'verified',
        mergedInto: map['mergedInto'],
      );
}
