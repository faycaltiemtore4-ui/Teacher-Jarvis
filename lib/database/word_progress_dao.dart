
import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';
import 'database_tables.dart';
import '../models/word_progress.dart';

class WordProgressDao {
  Future<Database> get _database async {
    return DatabaseHelper.instance.database;
  }

  // Enregistrer ou mettre à jour la progression d'un mot.
  Future<void> saveProgress(WordProgress progress) async {
    final db = await _database;

    await db.insert(
      DatabaseTables.wordProgress,
      progress.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    await db.update(
      DatabaseTables.wordProgress,
      progress.toMap(),
      where: 'word_id = ?',
      whereArgs: [progress.wordId],
    );
  }

  // Récupérer la progression d'un mot.
  Future<WordProgress?> getProgressByWordId(int wordId) async {
    final db = await _database;

    final results = await db.query(
      DatabaseTables.wordProgress,
      where: 'word_id = ?',
      whereArgs: [wordId],
      limit: 1,
    );

    if (results.isEmpty) return null;

    return WordProgress.fromMap(results.first);
  }

  // Récupérer toutes les progressions.
  Future<List<WordProgress>> getAllProgress() async {
    final db = await _database;

    final results = await db.query(
      DatabaseTables.wordProgress,
      orderBy: 'first_learned_at DESC',
    );

    return results.map(WordProgress.fromMap).toList();
  }

  // Récupérer les mots dont la révision est arrivée à échéance.
  Future<List<WordProgress>> getDueProgress({
    DateTime? referenceDate,
  }) async {
    final db = await _database;

    final date = referenceDate ?? DateTime.now();

    final endOfDay = DateTime(
      date.year,
      date.month,
      date.day,
      23,
      59,
      59,
      999,
    );

    final results = await db.query(
      DatabaseTables.wordProgress,
      where: 'next_review_at <= ?',
      whereArgs: [endOfDay.toIso8601String()],
      orderBy: 'next_review_at ASC',
    );

    return results.map(WordProgress.fromMap).toList();
  }

  // Récupérer les mots d'une boîte Leitner.
  Future<List<WordProgress>> getProgressByBox(int box) async {
    final db = await _database;

    final results = await db.query(
      DatabaseTables.wordProgress,
      where: 'box = ?',
      whereArgs: [box],
      orderBy: 'next_review_at ASC',
    );

    return results.map(WordProgress.fromMap).toList();
  }

  // Compter les mots dans une boîte.
  Future<int> countWordsInBox(int box) async {
    final db = await _database;

    final result = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM ${DatabaseTables.wordProgress} WHERE box = ?',
      [box],
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  // Compter tous les mots appris.
  Future<int> countAllProgress() async {
    final db = await _database;

    final result = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM ${DatabaseTables.wordProgress}',
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  // Supprimer la progression d'un mot.
  Future<void> deleteProgress(int wordId) async {
    final db = await _database;

    await db.delete(
      DatabaseTables.wordProgress,
      where: 'word_id = ?',
      whereArgs: [wordId],
    );
  }

  // Supprimer toutes les progressions.
  Future<void> deleteAllProgress() async {
    final db = await _database;

    await db.delete(DatabaseTables.wordProgress);
  }
}
