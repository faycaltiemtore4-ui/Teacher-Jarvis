
import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/vocabulary_word.dart';

class VocabularyService {
  List<VocabularyWord> _words = [];

  bool _isLoaded = false;

  List<VocabularyWord> get words => List.unmodifiable(_words);

  bool get isLoaded => _isLoaded;

  int get totalWords => _words.length;

  // Extraire les mots depuis la structure JSON.
  List<dynamic> _extractWords(String jsonContent, String fileName) {
    final dynamic decoded = jsonDecode(jsonContent);

    // Accepter également une liste JSON directe.
    if (decoded is List) {
      return decoded;
    }

    // Structure normale : { "meta": {...}, "words": [...] }
    if (decoded is Map<String, dynamic>) {
      final dynamic wordsData = decoded['words'];

      if (wordsData is List) {
        return wordsData;
      }

      throw FormatException(
        'La propriété "words" est absente ou invalide dans $fileName.',
      );
    }

    throw FormatException(
      'Structure JSON invalide dans $fileName.',
    );
  }

  // Charger les deux fichiers JSON.
  Future<void> loadWords() async {
    if (_isLoaded) return;

    try {
      final part1 = await rootBundle.loadString(
        'assets/data/words_part1.json',
      );

      final part2 = await rootBundle.loadString(
        'assets/data/words_part2.json',
      );

      final data1 = _extractWords(part1, 'words_part1.json');
      final data2 = _extractWords(part2, 'words_part2.json');

      final combinedData = [...data1, ...data2];

      _words = combinedData.map((item) {
        if (item is! Map) {
          throw const FormatException(
            'Une entrée du vocabulaire n’est pas un objet JSON.',
          );
        }

        return VocabularyWord.fromJson(
          Map<String, dynamic>.from(item),
        );
      }).toList();

      // Classer les mots par identifiant.
      _words.sort((a, b) => a.id.compareTo(b.id));

      _isLoaded = true;

    } catch (e) {
      _words = [];
      _isLoaded = false;

      throw Exception(
        'Erreur lors du chargement du vocabulaire : $e',
      );
    }
  }

  // Récupérer un mot par son identifiant.
  VocabularyWord? getWordById(int id) {
    try {
      return _words.firstWhere((word) => word.id == id);
    } catch (_) {
      return null;
    }
  }

  // Rechercher un mot ou sa traduction.
  List<VocabularyWord> searchWords(String query) {
    if (query.trim().isEmpty) {
      return words;
    }

    final search = query.toLowerCase().trim();

    return _words.where((word) {
      return word.word.toLowerCase().contains(search) ||
          word.translation.toLowerCase().contains(search);
    }).toList();
  }

  // Récupérer les mots d'un thème.
  List<VocabularyWord> getWordsByTheme(String theme) {
    return _words.where(
          (word) => word.theme.toLowerCase() == theme.toLowerCase(),
    ).toList();
  }

  // Récupérer tous les thèmes disponibles.
  List<String> getAllThemes() {
    return _words.map((word) => word.theme).toSet().toList()..sort();
  }

  // Récupérer les mots d'une catégorie grammaticale.
  List<VocabularyWord> getWordsByPartOfSpeech(String pos) {
    return _words.where(
          (word) => word.pos.toLowerCase() == pos.toLowerCase(),
    ).toList();
  }

  // Réinitialiser les données en mémoire.
  void clear() {
    _words = [];
    _isLoaded = false;
  }
}
