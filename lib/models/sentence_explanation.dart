
class SentenceExplanation {
  final String translation;
  final String meaning;
  final List<DifficultWordExplanation> difficultWords;
  final List<VerbAnalysis> verbs;
  final List<GrammarExplanation> grammar;
  final List<AdditionalExample> additionalExamples;

  const SentenceExplanation({
    required this.translation,
    required this.meaning,
    required this.difficultWords,
    required this.verbs,
    required this.grammar,
    required this.additionalExamples,
  });

  factory SentenceExplanation.fromJson(Map<String, dynamic> json) {
    return SentenceExplanation(
      translation: json['translation']?.toString() ?? '',
      meaning: json['meaning']?.toString() ?? '',
      difficultWords: (json['difficult_words'] as List? ?? [])
          .map((item) => DifficultWordExplanation.fromJson(
          Map<String, dynamic>.from(item)))
          .toList(),
      verbs: (json['verbs'] as List? ?? [])
          .map((item) => VerbAnalysis.fromJson(
          Map<String, dynamic>.from(item)))
          .toList(),
      grammar: (json['grammar'] as List? ?? [])
          .map((item) => GrammarExplanation.fromJson(
          Map<String, dynamic>.from(item)))
          .toList(),
      additionalExamples: (json['additional_examples'] as List? ?? [])
          .map((item) => AdditionalExample.fromJson(
          Map<String, dynamic>.from(item)))
          .toList(),
    );
  }
}

class DifficultWordExplanation {
  final String word;
  final String translation;
  final String explanation;

  const DifficultWordExplanation({
    required this.word,
    required this.translation,
    required this.explanation,
  });

  factory DifficultWordExplanation.fromJson(Map<String, dynamic> json) {
    return DifficultWordExplanation(
      word: json['word']?.toString() ?? '',
      translation: json['translation']?.toString() ?? '',
      explanation: json['explanation']?.toString() ?? '',
    );
  }
}

class VerbAnalysis {
  final String verb;
  final String meaning;
  final String baseForm;
  final String present;
  final String past;
  final String pastParticiple;
  final String ingForm;
  final String tense;
  final String tenseExplanation;

  const VerbAnalysis({
    required this.verb,
    required this.meaning,
    required this.baseForm,
    required this.present,
    required this.past,
    required this.pastParticiple,
    required this.ingForm,
    required this.tense,
    required this.tenseExplanation,
  });

  factory VerbAnalysis.fromJson(Map<String, dynamic> json) {
    return VerbAnalysis(
      verb: json['verb']?.toString() ?? '',
      meaning: json['meaning']?.toString() ?? '',
      baseForm: json['base_form']?.toString() ?? '',
      present: json['present']?.toString() ?? '',
      past: json['past']?.toString() ?? '',
      pastParticiple: json['past_participle']?.toString() ?? '',
      ingForm: json['ing_form']?.toString() ?? '',
      tense: json['tense']?.toString() ?? '',
      tenseExplanation: json['tense_explanation']?.toString() ?? '',
    );
  }
}

class GrammarExplanation {
  final String rule;
  final String explanation;

  const GrammarExplanation({
    required this.rule,
    required this.explanation,
  });

  factory GrammarExplanation.fromJson(Map<String, dynamic> json) {
    return GrammarExplanation(
      rule: json['rule']?.toString() ?? '',
      explanation: json['explanation']?.toString() ?? '',
    );
  }
}

class AdditionalExample {
  final String english;
  final String french;

  const AdditionalExample({
    required this.english,
    required this.french,
  });

  factory AdditionalExample.fromJson(Map<String, dynamic> json) {
    return AdditionalExample(
      english: json['english']?.toString() ?? '',
      french: json['french']?.toString() ?? '',
    );
  }
}
