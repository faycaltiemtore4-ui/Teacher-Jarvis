class AppConstants {
  AppConstants._();

  static const int totalEntries = 458;
  static const int distinctWords = 453;
  static const int dailyWordGoal = 10;
  static const int learningDaysPerWeek = 6;
  static const int revisionDaysPerWeek = 1;
  static const int totalLeitnerBoxes = 5;
  static const List<int> leitnerIntervals = [1, 3, 7, 14, 30];
  static const int sentencesPerWord = 3;
  static const int quizChoicesCount = 4;
  static const int defaultSessionSize = 10;
  static const String englishLanguage = 'en-US';
  static const String frenchLanguage = 'fr-FR';
  static const String databaseName = 'teacher_jarvis.db';
  static const int databaseVersion = 1;
}