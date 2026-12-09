import '../models/models.dart';
import '../data/database_helper.dart';

class SrsEngine {
  static String addDays(String baseIso, int days) {
    final dt = DateTime.parse(baseIso).add(Duration(days: days));
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Exact SM-2 algorithm (§6.4): q = 1 (Encore), 3 (Difficile), 4 (Bien), 5 (Facile)
  static SrsCard gradeCard(SrsCard card, int q, {String? referenceDate}) {
    final ref = referenceDate ?? todayIso();
    var reps = card.reps;
    var interval = card.interval;
    var lapses = card.lapses;

    if (q < 3) {
      reps = 0;
      interval = 1;
      lapses += 1;
    } else {
      reps += 1;
      if (reps == 1) {
        interval = 1;
      } else if (reps == 2) {
        interval = 6;
      } else {
        interval = (interval * card.ease).round().clamp(1, 3650);
      }
    }

    final nextEase = (card.ease + 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02))
        .clamp(1.3, 4.0);

    return SrsCard(
      id: card.id,
      type: card.type,
      front: card.front,
      back: card.back,
      example: card.example,
      topic: card.topic,
      ruleTag: card.ruleTag,
      ease: double.parse(nextEase.toStringAsFixed(2)),
      interval: interval,
      reps: reps,
      lapses: lapses,
      due: addDays(ref, interval),
    );
  }

  static int previewIntervalDays(SrsCard card, int q) =>
      gradeCard(card, q).interval;
}
