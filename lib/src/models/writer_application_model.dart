/// The phone an application was sent from. Used only to find fake accounts.
class DeviceInfo {
  final String id;
  final String model;
  final String os;
  final String appVersion;
  final bool isEmulator;

  const DeviceInfo(
      {required this.id, required this.model, required this.os, this.appVersion = '', this.isEmulator = false});

  Map<String, dynamic> toMap() =>
      {'id': id, 'model': model, 'os': os, 'appVersion': appVersion, 'isEmulator': isEmulator};

  factory DeviceInfo.fromMap(Map<String, dynamic> map) => DeviceInfo(
        id: map['id'] ?? '',
        model: map['model'] ?? 'Unknown phone',
        os: map['os'] ?? '',
        appVersion: map['appVersion'] ?? '',
        isEmulator: map['isEmulator'] ?? false,
      );
}

/// Another application that shares a phone number, UPI ID or device.
class DuplicateFlag {
  final String reason; // 'phone', 'upi' or 'device'
  final String name;
  final String status;

  const DuplicateFlag({required this.reason, required this.name, required this.status});

  String get label => 'Same ${switch (reason) {
        'phone' => 'phone number',
        'upi' => 'UPI ID',
        _ => 'phone device',
      }} as $name ($status)';

  factory DuplicateFlag.fromMap(Map<String, dynamic> map) =>
      DuplicateFlag(reason: map['reason'] ?? '', name: map['name'] ?? 'another account', status: map['status'] ?? '');
}

/// A person asking to become a writer. Only that person and admins can read it.
class WriterApplication {
  static const minSamples = 2;
  static const maxSamples = 4;

  final String uid;
  final String fullName;
  final String phone;
  final String collegeName;
  final String collegeKey;
  final String city;
  final String course;
  final List<String> pageTypes;
  final int pagesPerDay;
  final String upiId;
  final List<String> sampleUrls;

  /// Photo of a page the applicant wrote by hand with [codeFor] on it. It shows
  /// that the handwriting is theirs and not a photo from the internet.
  final String codePhotoUrl;
  final DeviceInfo? device;

  /// `pending`, `changes_needed`, `approved`, `rejected` or `suspended`.
  final String status;

  /// What the admin asked for, or why it was refused. The applicant sees this.
  final String note;
  final DateTime submittedAt;

  /// Null until the notification service has looked for duplicates.
  final List<DuplicateFlag>? flags;

  const WriterApplication({
    required this.uid,
    required this.fullName,
    required this.phone,
    required this.collegeName,
    required this.collegeKey,
    required this.city,
    required this.course,
    required this.pageTypes,
    required this.pagesPerDay,
    required this.upiId,
    required this.sampleUrls,
    required this.codePhotoUrl,
    required this.submittedAt,
    this.device,
    this.status = 'pending',
    this.note = '',
    this.flags,
  });

  bool get isPending => status == 'pending';
  bool get canEdit => status == 'pending' || status == 'changes_needed';

  /// The code this person must write by hand. Worked out from the account, so
  /// it cannot be changed in the application.
  static String codeFor(String uid) {
    var hash = 7;
    for (final unit in uid.codeUnits) {
      hash = (hash * 31 + unit) % 900000;
    }
    return 'AM-${100000 + hash}';
  }

  /// Only what the applicant may write. Admins and the service add the rest.
  Map<String, dynamic> toMap() => {
        'uid': uid,
        'fullName': fullName,
        'phone': phone,
        'collegeName': collegeName,
        'collegeKey': collegeKey,
        'city': city,
        'course': course,
        'pageTypes': pageTypes,
        'pagesPerDay': pagesPerDay,
        'upiId': upiId,
        'sampleUrls': sampleUrls,
        'codePhotoUrl': codePhotoUrl,
        'device': device?.toMap(),
        'status': 'pending',
        'submittedAt': submittedAt.millisecondsSinceEpoch,
      };

  factory WriterApplication.fromMap(Map<String, dynamic> map) {
    // Flags from before the last edit are out of date.
    final isChecked = map['flags'] != null && map['checkedAt'] == map['submittedAt'];
    return WriterApplication(
      uid: map['uid'] ?? '',
      fullName: map['fullName'] ?? '',
      phone: map['phone'] ?? '',
      collegeName: map['collegeName'] ?? '',
      collegeKey: map['collegeKey'] ?? '',
      city: map['city'] ?? '',
      course: map['course'] ?? '',
      pageTypes: List<String>.from(map['pageTypes'] ?? const []),
      pagesPerDay: (map['pagesPerDay'] as num? ?? 0).toInt(),
      upiId: map['upiId'] ?? '',
      sampleUrls: List<String>.from(map['sampleUrls'] ?? const []),
      codePhotoUrl: map['codePhotoUrl'] ?? '',
      device: map['device'] == null ? null : DeviceInfo.fromMap(Map<String, dynamic>.from(map['device'])),
      status: map['status'] ?? 'pending',
      note: map['note'] ?? '',
      submittedAt: DateTime.fromMillisecondsSinceEpoch((map['submittedAt'] as num? ?? 0).toInt()),
      flags: isChecked
          ? [for (final flag in map['flags']) DuplicateFlag.fromMap(Map<String, dynamic>.from(flag))]
          : null,
    );
  }
}
