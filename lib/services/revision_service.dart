
import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';
import '../database/word_progress_dao.dart';
import '../models/word_progress.dart';

class RevisionService {
  final WordProgressDao _progressDao;

  RevisionService({
    WordProgressDao? progressDao,
  }) : _progressDao = progressDao ?? WordProgressDao();

  // Enregistrer un nouveau mot appris.
  Future<WordProgress> initializeWord(int wordId) async {
    final existingProgress =
    await _progressDao.getProgressByWordId(wordId);

    if (existingProgress != null) {
      return existingProgress;
    }

    final progress = WordProgress.initial(
      wordId: wordId,
      learnedAt: DateTime.now(),
    );

    await _progressDao.saveProgress(progress);

    return progress;
  }

  // Traiter une réponse correcte.
  Future<WordProgress> markAsCorrect(int wordId) async {
    final current = await _getOrInitialize(wordId);

    final newBox = current.box < AppConstants.totalLeitnerBoxes
        ? current.box + 1
        : AppConstants.totalLeitnerBoxes;

    final updated = _createUpdatedProgress(
      current: current,
      newBox: newBox,
      wasCorrect: true,
    );

    await _progressDao.saveProgress(updated);

    return updated;
  }

  // Traiter une réponse incorrecte.
  Future<WordProgress> markAsIncorrect(int wordId) async {
    final current = await _getOrInitialize(wordId);

    final updated = _createUpdatedProgress(
      current: current,
      newBox: 1,
      wasCorrect: false,
    );

    await _progressDao.saveProgress(updated);

    return updated;
  }

  // Retrouver ou initialiser la progression.
  Future<WordProgress> _getOrInitialize(int wordId) async {
    final progress = await _progressDao.getProgressByWordId(wordId);

    return progress ?? await initializeWord(wordId);
  }

  // Construire la nouvelle progression.
  WordProgress _createUpdatedProgress({
    required WordProgress current,
    required int newBox,
    required bool wasCorrect,
  }) {
    final now = DateTime.now();

    final interval =
    AppConstants.leitnerIntervals[newBox - 1];

    final nextReview = AppDateUtils.addDays(now, interval);

    return WordProgress(
      wordId: current.wordId,
      box: newBox,
      firstLearnedAt: current.firstLearnedAt,
      nextReviewAt: nextReview,
      lastReviewedAt: now,
      correctCount:
      current.correctCount + (wasCorrect ? 1 : 0),
      incorrectCount:
      current.incorrectCount + (wasCorrect ? 0 : 1),
    );
  }

  // Récupérer les mots à réviser.
  Future<List<WordProgress>> getDueWords() {
    return _progressDao.getDueProgress();
  }

  // Récupérer les mots d'une boîte.
  Future<List<WordProgress>> getWordsInBox(int box) {
    return _progressDao.getProgressByBox(box);
  }

  // Nombre de mots dans une boîte.
  Future<int> getBoxCount(int box) {
    return _progressDao.countWordsInBox(box);
  }

  // Nombre total de mots appris.
  Future<int> getLearnedWordCount() {
    return _progressDao.countAllProgress();
  }

  // Nombre total de mots à réviser.
  Future<int> getDueWordCount() async {
    final words = await getDueWords();
    return words.length;
  }
}
