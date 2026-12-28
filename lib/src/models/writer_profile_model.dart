/// What a student may know about a writer. Built by the notification service;
/// it never holds a name, phone number, email or address.
class WriterProfile {
  final String code;
  final String? handwritingGrade;
  final List<String> sampleWorkUrls;

  const WriterProfile({required this.code, this.handwritingGrade, this.sampleWorkUrls = const []});

  factory WriterProfile.fromMap(Map<String, dynamic> map) => WriterProfile(
        code: map['code'] ?? 'Writer',
        handwritingGrade: map['handwritingGrade'],
        sampleWorkUrls: List<String>.from(map['sampleWorkUrls'] ?? []),
      );
}
