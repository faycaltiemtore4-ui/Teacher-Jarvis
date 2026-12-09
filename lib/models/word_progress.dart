
class WordProgress {
  final int wordId;

  // Boîte Leitner actuelle (1 à 5)
  final int box;

  // Dates de progression
  final DateTime firstLearnedAt;
  final DateTime nextReviewAt;
  final DateTime? lastReviewedAt;

  // Statistiques
  final int correctCount;
  final int incorrectCount;

  const WordProgress({
    required this.wordId,
    required this.box,
    required this.firstLearnedAt,
    required this.nextReviewAt,
    this.lastReviewedAt,
    required this.correctCount,
    required this.incorrectCount,
  });

  /// Crée un objet à partir d'une ligne SQLite.
  factory WordProgress.fromMap(Map<String, dynamic> map) {
    return WordProgress(
      wordId: map['word_id'] as int,
      box: map['box'] as int,
      firstLearnedAt: DateTime.parse(
        map['first_learned_at'] as String,
      ),
      nextReviewAt: DateTime.parse(
        map['next_review_at'] as String,
      ),
      lastReviewedAt: map['last_reviewed_at'] == null
          ? null
          : DateTime.parse(
        map['last_reviewed_at'] as String,
      ),
      correctCount: map['correct_count'] as int,
      incorrectCount: map['incorrect_count'] as int,
    );
  }

  /// Convertit la progression en données SQLite.
  Map<String, dynamic> toMap() {
    return {
      'word_id': wordId,
      'box': box,
      'first_learned_at': firstLearnedAt.toIso8601String(),
      'next_review_at': nextReviewAt.toIso8601String(),
      'last_reviewed_at': lastReviewedAt?.toIso8601String(),
      'correct_count': correctCount,
      'incorrect_count': incorrectCount,
    };
  }

  /// Crée une nouvelle progression pour un mot découvert.
  factory WordProgress.initial({
    required int wordId,
    required DateTime learnedAt,
  }) {
    return WordProgress(
      wordId: wordId,
      box: 1,
      firstLearnedAt: learnedAt,
      nextReviewAt: DateTime(
        learnedAt.year,
        learnedAt.month,
        learnedAt.day,
      ).add(const Duration(days: 1)),
      lastReviewedAt: null,
      correctCount: 0,
      incorrectCount: 0,
    );
  }
}
