
import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/vocabulary_word.dart';

class VocabularyService {
  List<VocabularyWord> _words = [];

  bool _isLoaded = false;

  List<VocabularyWord> get words => List.unmodifiable(_words);

  bool get isLoaded => _isLoaded;

  int get totalWords => _words.length;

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

      final List<dynamic> data1 = jsonDecode(part1);
      final List<dynamic> data2 = jsonDecode(part2);

      final combinedData = [...data1, ...data2];

      _words = combinedData
          .map(
            (item) => VocabularyWord.fromJson(
          item as Map<String, dynamic>,
        ),
      )
          .toList();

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
    return _words
        .where(
          (word) => word.theme.toLowerCase() == theme.toLowerCase(),
    )
        .toList();
  }

  // Récupérer tous les thèmes disponibles.
  List<String> getAllThemes() {
    return _words
        .map((word) => word.theme)
        .toSet()
        .toList()
      ..sort();
  }

  // Récupérer les mots d'une catégorie grammaticale.
  List<VocabularyWord> getWordsByPartOfSpeech(String pos) {
    return _words
        .where(
          (word) => word.pos.toLowerCase() == pos.toLowerCase(),
    )
        .toList();
  }

  // Réinitialiser les données en mémoire.
  void clear() {
    _words = [];
    _isLoaded = false;
  }
}
