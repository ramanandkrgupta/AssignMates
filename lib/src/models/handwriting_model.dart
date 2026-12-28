/// An admin's review of a writer's samples. Each part is scored 1 to 5.
class HandwritingReview {
  final int legibility;
  final int consistency;
  final int neatness;
  final int spacing;
  final String note;

  const HandwritingReview({
    this.legibility = 3,
    this.consistency = 3,
    this.neatness = 3,
    this.spacing = 3,
    this.note = '',
  });

  /// Legibility counts most, because unreadable work gets rejected.
  double get score => (legibility * 40 + consistency * 25 + neatness * 20 + spacing * 15) / 100;

  String get grade => switch (score) {
        >= 4.25 => 'A',
        >= 3.5 => 'B',
        >= 2.5 => 'C',
        _ => 'D',
      };

  Map<String, dynamic> toMap() => {
        'legibility': legibility,
        'consistency': consistency,
        'neatness': neatness,
        'spacing': spacing,
        'note': note,
        'score': score,
        'grade': grade,
      };

  factory HandwritingReview.fromMap(Map<String, dynamic> map) => HandwritingReview(
        legibility: map['legibility'] ?? 3,
        consistency: map['consistency'] ?? 3,
        neatness: map['neatness'] ?? 3,
        spacing: map['spacing'] ?? 3,
        note: map['note'] ?? '',
      );
}
