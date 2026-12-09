
import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';
import '../database/word_progress_dao.dart';
import '../models/vocabulary_word.dart';
import '../models/word_progress.dart';
import 'vocabulary_service.dart';
import 'revision_service.dart';

class LearningService {
  final VocabularyService _vocabularyService;
  final WordProgressDao _progressDao;
  final RevisionService _revisionService;

  int _correctAnswers = 0;
  int _incorrectAnswers = 0;

  LearningService({
    required VocabularyService vocabularyService,
    WordProgressDao? progressDao,
    RevisionService? revisionService,
  })  : _vocabularyService = vocabularyService,
        _progressDao = progressDao ?? WordProgressDao(),
        _revisionService = revisionService ?? RevisionService();

  int get correctAnswers => _correctAnswers;

  int get incorrectAnswers => _incorrectAnswers;

  int get totalAnswers => _correctAnswers + _incorrectAnswers;

  // Récupérer les nouveaux mots à apprendre.
  Future<List<VocabularyWord>> getNewWords({
    int limit = AppConstants.dailyWordGoal,
  }) async {
    if (!_vocabularyService.isLoaded) {
      await _vocabularyService.loadWords();
    }

    final learnedProgress = await _progressDao.getAllProgress();

    final learnedIds = learnedProgress
        .map((progress) => progress.wordId)
        .toSet();

    final newWords = _vocabularyService.words
        .where((word) => !learnedIds.contains(word.id))
        .take(limit)
        .toList();

    return newWords;
  }

  // Commencer une nouvelle session.
  void startSession() {
    _correctAnswers = 0;
    _incorrectAnswers = 0;
  }

  // Enregistrer une bonne réponse.
  Future<void> recordCorrectAnswer(int wordId) async {
    _correctAnswers++;

    await _revisionService.initializeWord(wordId);
  }

  // Enregistrer une mauvaise réponse.
  Future<void> recordIncorrectAnswer(int wordId) async {
    _incorrectAnswers++;

    await _revisionService.initializeWord(wordId);
  }

  // Marquer un mot comme appris.
  Future<void> markWordAsLearned(int wordId) async {
    await _revisionService.initializeWord(wordId);
  }

  // Récupérer la progression quotidienne.
  Future<int> getTodayLearnedCount() async {
    final progress = await _progressDao.getAllProgress();

    final today = AppDateUtils.normalize(DateTime.now());

    return progress.where((item) {
      return AppDateUtils.normalize(item.firstLearnedAt) == today;
    }).length;
  }

  // Calculer le pourcentage de progression quotidienne.
  Future<double> getDailyProgress() async {
    final learned = await getTodayLearnedCount();

    return (learned / AppConstants.dailyWordGoal)
        .clamp(0.0, 1.0);
  }

  // Vérifier si l'objectif quotidien est atteint.
  Future<bool> isDailyGoalCompleted() async {
    final learned = await getTodayLearnedCount();

    return learned >= AppConstants.dailyWordGoal;
  }

  // Calculer le nombre de nouveaux mots encore disponibles.
  Future<int> getRemainingNewWords() async {
    final learned = await _progressDao.getAllProgress();

    return AppConstants.totalEntries - learned.length;
  }

  // Récupérer la progression de chaque mot.
  Future<WordProgress?> getWordProgress(int wordId) {
    return _progressDao.getProgressByWordId(wordId);
  }
}
