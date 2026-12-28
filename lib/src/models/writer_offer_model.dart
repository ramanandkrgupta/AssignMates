/// An order offered to a writer. Holds nothing about the student.
class WriterOffer {
  final String id;
  final int pageCount;
  final String pageType;
  final DateTime deadline;
  final String? deliveryArea;
  final double payout;
  final String instructions;
  final DateTime expiresAt;

  /// `accept`, `decline`, or null until the writer answers.
  final String? response;

  const WriterOffer({
    required this.id,
    required this.pageCount,
    required this.pageType,
    required this.deadline,
    required this.payout,
    required this.expiresAt,
    this.deliveryArea,
    this.instructions = '',
    this.response,
  });

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);

  factory WriterOffer.fromMap(String id, Map<String, dynamic> map) => WriterOffer(
        id: id,
        pageCount: map['pageCount'] ?? 0,
        pageType: map['pageType'] ?? 'A4',
        deadline: DateTime.fromMillisecondsSinceEpoch((map['deadline'] as num? ?? 0).toInt()),
        deliveryArea: map['deliveryArea'],
        payout: (map['payout'] as num? ?? 0).toDouble(),
        instructions: map['instructions'] ?? '',
        expiresAt: DateTime.fromMillisecondsSinceEpoch((map['expiresAt'] as num? ?? 0).toInt()),
        response: map['response'],
      );
}

/// Progress of the automatic search for a writer. The app starts a search; the
/// notification service writes everything after that.
class WriterSearch {
  final String id;

  /// `searching`, `found`, `needs_admin` or `stopped`.
  final String state;
  final int round;
  final int asked;

  const WriterSearch({required this.id, required this.state, this.round = 0, this.asked = 0});

  Map<String, dynamic> toMap() =>
      {'searchId': id, 'state': state, 'round': round, 'asked': asked, 'nextRoundAt': 0};

  factory WriterSearch.fromMap(Map<String, dynamic> map) => WriterSearch(
        id: map['searchId'] ?? '',
        state: map['state'] ?? '',
        round: (map['round'] as num? ?? 0).toInt(),
        asked: (map['asked'] as num? ?? 0).toInt(),
      );
}
