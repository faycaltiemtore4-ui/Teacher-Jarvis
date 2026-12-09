import '../models/models.dart';

class AdaptiveAnswer {
  final String questionId;
  final String level;
  final String skill;
  final String ruleTag;
  final bool correct;
  final bool dontKnow;

  AdaptiveAnswer({
    required this.questionId,
    required this.level,
    required this.skill,
    required this.ruleTag,
    required this.correct,
    required this.dontKnow,
  });

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'level': level,
        'skill': skill,
        'ruleTag': ruleTag,
        'correct': correct,
        'dontKnow': dontKnow,
      };

  factory AdaptiveAnswer.fromJson(Map<String, dynamic> j) => AdaptiveAnswer(
        questionId: j['questionId'] as String,
        level: j['level'] as String,
        skill: j['skill'] as String,
        ruleTag: j['ruleTag'] as String,
        correct: j['correct'] == true,
        dontKnow: j['dontKnow'] == true,
      );
}

class LocalPlacementEvalResult {
  final String feedbackFr;
  final double levelShift;
  final int scoreAccuracy;
  final int scoreVocab;
  final int scoreClarity;
  final List<JarvisCorrection> corrections;

  LocalPlacementEvalResult({
    required this.feedbackFr,
    required this.levelShift,
    required this.scoreAccuracy,
    required this.scoreVocab,
    required this.scoreClarity,
    required this.corrections,
  });
}

class LevelTestEngine {
  static const List<String> cefrOrder = ['A1', 'A2', 'B1', 'B2'];
  static const List<String> estimatedOrder = ['A1', 'A2', 'A2+', 'B1', 'B1+'];

  int currentLevelIdx = 1; // Starts at A2
  int consecutiveCorrect = 0;
  int consecutiveWrong = 0;
  int stableCount = 0;
  final List<String> askedIds = [];
  final List<AdaptiveAnswer> answers = [];

  bool get isFinished =>
      answers.length >= 24 || (answers.length >= 8 && stableCount >= 6);

  Map<String, dynamic> toJson() => {
        'currentLevelIdx': currentLevelIdx,
        'consecutiveCorrect': consecutiveCorrect,
        'consecutiveWrong': consecutiveWrong,
        'stableCount': stableCount,
        'askedIds': askedIds,
        'answers': answers.map((a) => a.toJson()).toList(),
      };

  void restoreFromJson(Map<String, dynamic> j) {
    currentLevelIdx = (j['currentLevelIdx'] as int?) ?? 1;
    consecutiveCorrect = (j['consecutiveCorrect'] as int?) ?? 0;
    consecutiveWrong = (j['consecutiveWrong'] as int?) ?? 0;
    stableCount = (j['stableCount'] as int?) ?? 0;
    askedIds
      ..clear()
      ..addAll(List<String>.from((j['askedIds'] as List<dynamic>?) ?? const []));
    answers
      ..clear()
      ..addAll(
        ((j['answers'] as List<dynamic>?) ?? const [])
            .map((e) => AdaptiveAnswer.fromJson(Map<String, dynamic>.from(e as Map))),
      );
  }

  PlacementQuestion? pickNextQuestion(List<PlacementQuestion> bank) {
    if (isFinished) return null;
    final target = cefrOrder[currentLevelIdx];
    final asked = askedIds.toSet();

    final exact = bank.where((q) => q.level == target && !asked.contains(q.id)).toList();
    if (exact.isNotEmpty) {
      final skillCounts = <String, int>{};
      for (final a in answers) {
        skillCounts[a.skill] = (skillCounts[a.skill] ?? 0) + 1;
      }
      exact.sort((a, b) => (skillCounts[a.skill] ?? 0) - (skillCounts[b.skill] ?? 0));
      return exact.first;
    }

    final rest = bank.where((q) => !asked.contains(q.id)).toList();
    if (rest.isEmpty) return null;
    rest.sort((a, b) {
      final da = (cefrOrder.indexOf(a.level) - currentLevelIdx).abs();
      final db = (cefrOrder.indexOf(b.level) - currentLevelIdx).abs();
      return da.compareTo(db);
    });
    return rest.first;
  }

  void recordAnswer(PlacementQuestion q, {required bool correct, required bool dontKnow}) {
    answers.add(AdaptiveAnswer(
      questionId: q.id,
      level: q.level,
      skill: q.skill,
      ruleTag: q.ruleTag,
      correct: correct,
      dontKnow: dontKnow,
    ));
    askedIds.add(q.id);

    consecutiveCorrect = correct ? consecutiveCorrect + 1 : 0;
    consecutiveWrong = !correct ? consecutiveWrong + 1 : 0;
    var levelChanged = false;

    if (consecutiveCorrect >= 2 && currentLevelIdx < cefrOrder.length - 1) {
      currentLevelIdx += 1;
      consecutiveCorrect = 0;
      levelChanged = true;
    } else if (consecutiveWrong >= 2 && currentLevelIdx > 0) {
      currentLevelIdx -= 1;
      consecutiveWrong = 0;
      levelChanged = true;
    }

    stableCount = levelChanged ? 0 : stableCount + 1;
  }

  String computeBaseLevel() {
    final perLevel = <String, List<bool>>{
      'A1': [],
      'A2': [],
      'B1': [],
      'B2': [],
    };
    for (final a in answers) {
      perLevel[a.level]?.add(a.correct);
    }

    double ratioFor(String lvl) {
      final list = perLevel[lvl] ?? const [];
      if (list.isEmpty) return 0;
      return list.where((e) => e).length / list.length;
    }

    String? qualified;
    for (final lvl in cefrOrder) {
      final list = perLevel[lvl]!;
      if (list.length >= 3 && ratioFor(lvl) >= 0.7) {
        qualified = lvl;
      }
    }

    if (qualified == 'B2' || qualified == 'B1') {
      final b2List = perLevel['B2']!;
      if (qualified == 'B2' || (b2List.length >= 2 && ratioFor('B2') >= 0.5)) {
        return 'B1+';
      }
      return 'B1';
    }
    if (qualified == 'A2') {
      final b1List = perLevel['B1']!;
      if (b1List.length >= 2 && ratioFor('B1') >= 0.5) {
        return 'A2+';
      }
      return 'A2';
    }
    if (qualified == 'A1') {
      final a2List = perLevel['A2']!;
      return (a2List.length >= 2 && ratioFor('A2') >= 0.5) ? 'A2' : 'A1';
    }

    if (answers.isEmpty) return 'A2';
    final totalOk = answers.where((a) => a.correct).length;
    final r = totalOk / answers.length;
    if (r >= 0.75) return 'B1';
    if (r >= 0.5) return 'A2';
    return 'A1';
  }

  static String applyShift(String baseLevel, double shift) {
    final idx = estimatedOrder.indexOf(baseLevel);
    if (idx == -1) return baseLevel;
    if (shift >= 0.25 && idx < estimatedOrder.length - 1) return estimatedOrder[idx + 1];
    if (shift <= -0.25 && idx > 0) return estimatedOrder[idx - 1];
    return baseLevel;
  }

  static int entryDayForLevel(String level) {
    switch (level) {
      case 'A1':
        return -13; // 14-day Basics + 90 days
      case 'A2+':
        return 16; // Second half of Niveau 1 toward B1
      case 'B1':
        return 31;
      case 'B1+':
        return 61;
      default:
        return 1;
    }
  }

  static String entryDescriptionForLevel(String level) {
    switch (level) {
      case 'A1':
        return 'Module Bases (14 jours) puis parcours 90 jours adapté à tes priorités.';
      case 'A2+':
        return 'Départ accéléré au Jour 16 / 90 pour consolider tes derniers points A2 avant le Niveau 2.';
      case 'B1':
        return 'Départ direct au Niveau 2 (Jour 31 / 90) avec ciblage de tes lacunes B1.';
      case 'B1+':
        return 'Départ au Niveau 3 (Jour 61 / 90) : fluidité et anglais technique IoT/télécoms.';
      default:
        return 'Départ au Jour 1 / 90 avec priorité sur tes lacunes repérées pendant le test.';
    }
  }

  /// Offline/no-key heuristic fallback so placement NEVER traps the user on first launch
  static LocalPlacementEvalResult evaluateWritingLocally(String writing, String adaptiveLevel) {
    final lower = writing.toLowerCase();
    final words = writing.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final corrections = <JarvisCorrection>[];

    if (RegExp(r'\bi\s+am\s+agree\b').hasMatch(lower)) {
      corrections.add(JarvisCorrection(
        wrong: 'I am agree',
        right: 'I agree',
        ruleTag: 'present-simple',
        ruleFr: "'Agree' est un verbe d'action, jamais précédé de 'am/is/are'.",
      ));
    }
    if (RegExp(r'\bsuggest\s+to\b').hasMatch(lower)) {
      corrections.add(JarvisCorrection(
        wrong: 'suggest to + verbe',
        right: 'suggest + verbe-ing',
        ruleTag: 'suggest-ing',
        ruleFr: "Après 'suggest', utilise la forme en -ing.",
      ));
    }
    if (RegExp(r'\bsince\s+\d+\s+(day|days|week|weeks|month|months|year|years|hour|hours)\b')
        .hasMatch(lower)) {
      corrections.add(JarvisCorrection(
        wrong: 'since + durée',
        right: 'for + durée',
        ruleTag: 'preposition-time',
        ruleFr: "Utilise 'for' devant une durée, 'since' devant une date.",
      ));
    }
    if (RegExp(r'\byesterday\s+i\s+go\b').hasMatch(lower)) {
      corrections.add(JarvisCorrection(
        wrong: 'Yesterday I go',
        right: 'Yesterday I went',
        ruleTag: 'past-irregular',
        ruleFr: "Au passé, 'go' devient 'went'.",
      ));
    }
    if (RegExp(r'\bif\s+[^,.!?]*\bwill\b').hasMatch(lower)) {
      corrections.add(JarvisCorrection(
        wrong: 'If ... will ...',
        right: 'If + présent, ... will + verbe',
        ruleTag: 'conditional-1',
        ruleFr: "Pas de 'will' juste après 'if' au conditionnel 1.",
      ));
    }

    final hasComplex = RegExp(r'\b(although|because|however|therefore|which|when|if|since)\b')
        .hasMatch(lower);
    final acc = (72 - corrections.length * 10 + (words.length >= 15 ? 6 : 0)).clamp(40, 88);
    final vocab = (55 + words.map((w) => w.toLowerCase()).toSet().length.clamp(0, 25)).clamp(40, 90);
    final clarity = (words.length >= 12 ? 75 : 58).clamp(45, 90);

    var shift = 0.0;
    if (words.length >= 24 && corrections.isEmpty && hasComplex) {
      shift = 0.5;
    } else if (words.length < 8 || corrections.length >= 2) {
      shift = -0.5;
    }

    return LocalPlacementEvalResult(
      feedbackFr: corrections.isEmpty
          ? 'Analyse locale ($adaptiveLevel) : tes phrases sont claires et ton parcours démarre sur tes priorités.'
          : 'Analyse locale ($adaptiveLevel) : ${corrections.length} point(s) repéré(s) et ajouté(s) à tes révisions.',
      levelShift: shift,
      scoreAccuracy: acc,
      scoreVocab: vocab,
      scoreClarity: clarity,
      corrections: corrections.take(3).toList(),
    );
  }
}
