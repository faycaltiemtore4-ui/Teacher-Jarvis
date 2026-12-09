
class DatabaseTables {
  DatabaseTables._();

  // Table de progression des mots
  static const String wordProgress = 'word_progress';

  // Table des sessions d'apprentissage
  static const String learningSessions = 'learning_sessions';

  // Historique des révisions
  static const String reviewHistory = 'review_history';

  // Structure SQL de la progression
  static const String createWordProgress = '''
    CREATE TABLE $wordProgress (
      word_id INTEGER PRIMARY KEY,
      box INTEGER NOT NULL DEFAULT 1,
      first_learned_at TEXT NOT NULL,
      next_review_at TEXT NOT NULL,
      last_reviewed_at TEXT,
      correct_count INTEGER NOT NULL DEFAULT 0,
      incorrect_count INTEGER NOT NULL DEFAULT 0
    )
  ''';

  // Structure SQL des sessions
  static const String createLearningSessions = '''
    CREATE TABLE $learningSessions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      session_date TEXT NOT NULL UNIQUE,
      words_learned INTEGER NOT NULL DEFAULT 0,
      correct_answers INTEGER NOT NULL DEFAULT 0,
      incorrect_answers INTEGER NOT NULL DEFAULT 0,
      completed INTEGER NOT NULL DEFAULT 0
    )
  ''';

  // Structure SQL de l'historique des révisions
  static const String createReviewHistory = '''
    CREATE TABLE $reviewHistory (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      word_id INTEGER NOT NULL,
      reviewed_at TEXT NOT NULL,
      was_correct INTEGER NOT NULL,
      previous_box INTEGER NOT NULL,
      new_box INTEGER NOT NULL,
      FOREIGN KEY (word_id)
        REFERENCES $wordProgress(word_id)
        ON DELETE CASCADE
    )
  ''';
}
