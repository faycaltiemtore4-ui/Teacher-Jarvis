
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

import '../core/constants/app_constants.dart';
import 'database_tables.dart';

class DatabaseHelper {
  // Instance unique de notre gestionnaire
  DatabaseHelper._privateConstructor();

  static final DatabaseHelper instance =
  DatabaseHelper._privateConstructor();

  // Référence vers la base de données
  Database? _database;

  /// Accès à la base de données.
  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    _database = await _initDatabase();
    return _database!;
  }

  /// Initialise et ouvre la base de données.
  Future<Database> _initDatabase() async {
    final databaseDirectory = await getDatabasesPath();

    final databasePath = join(
      databaseDirectory,
      AppConstants.databaseName,
    );

    return await openDatabase(
      databasePath,
      version: AppConstants.databaseVersion,

      // Activation des clés étrangères
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },

      // Création des tables
      onCreate: (db, version) async {
        await db.execute(
          DatabaseTables.createWordProgress,
        );

        await db.execute(
          DatabaseTables.createLearningSessions,
        );

        await db.execute(
          DatabaseTables.createReviewHistory,
        );
      },
    );
  }

  /// Ferme la connexion à la base de données.
  Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
