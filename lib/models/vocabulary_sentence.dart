
class VocabularySentence {
  final String en;
  final String fr;
  final String blank;
  final String answer;

  const VocabularySentence({
    required this.en,
    required this.fr,
    required this.blank,
    required this.answer,
  });

  /// Convertit une phrase JSON en objet Dart.
  factory VocabularySentence.fromJson(
      Map<String, dynamic> json,
      ) {
    return VocabularySentence(
      en: json['en'] as String,
      fr: json['fr'] as String,
      blank: json['blank'] as String,
      answer: json['answer'] as String,
    );
  }

  /// Convertit l'objet Dart en JSON.
  Map<String, dynamic> toJson() {
    return {
      'en': en,
      'fr': fr,
      'blank': blank,
      'answer': answer,
    };
  }
}
