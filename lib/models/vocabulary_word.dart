
import 'vocabulary_sentence.dart';
import 'jarvis_explanation.dart';

class VocabularyWord {
  final int id;
  final String word;
  final String translation;
  final String pos;
  final String ipa;
  final String emoji;
  final String theme;

  final List<VocabularySentence> sentences;
  final JarvisExplanation jarvis;

  const VocabularyWord({
    required this.id,
    required this.word,
    required this.translation,
    required this.pos,
    required this.ipa,
    required this.emoji,
    required this.theme,
    required this.sentences,
    required this.jarvis,
  });

  /// Création d'un mot à partir du JSON.
  factory VocabularyWord.fromJson(
      Map<String, dynamic> json,
      ) {
    return VocabularyWord(
      id: json['id'] as int,
      word: json['word'] as String,
      translation: json['translation'] as String,
      pos: json['pos'] as String,
      ipa: json['ipa'] as String,
      emoji: json['emoji'] as String,
      theme: json['theme'] as String,

      sentences: (json['sentences'] as List)
          .map(
            (sentence) => VocabularySentence.fromJson(
          sentence as Map<String, dynamic>,
        ),
      )
          .toList(),

      jarvis: JarvisExplanation.fromJson(
        json['jarvis'] as Map<String, dynamic>,
      ),
    );
  }

  /// Conversion du mot en JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'word': word,
      'translation': translation,
      'pos': pos,
      'ipa': ipa,
      'emoji': emoji,
      'theme': theme,

      'sentences': sentences
          .map((sentence) => sentence.toJson())
          .toList(),

      'jarvis': jarvis.toJson(),
    };
  }
}
