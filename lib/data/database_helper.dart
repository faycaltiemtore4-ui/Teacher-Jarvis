import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../engine/srs_engine.dart';
import '../models/models.dart';

String todayIso([DateTime? dt]) {
  final now = dt ?? DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

const List<Map<String, String>> kPriorityB1Rules = [
  {'tag': 'past-irregular', 'label': 'Passé irrégulier (went, took, saw)'},
  {'tag': 'conditional-1', 'label': 'Conditionnel 1 (If + présent, will)'},
  {'tag': 'indirect-question', 'label': 'Questions indirectes (Could you tell me...)'},
  {'tag': 'relative-pronoun', 'label': 'Pronoms relatifs (which, who, where)'},
  {'tag': 'present-perfect', 'label': 'Present perfect & expériences'},
  {'tag': 'b1-linking', 'label': 'Connecteurs logiques (although, therefore)'},
  {'tag': 'suggest-ing', 'label': 'Suggest + -ing'},
];

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  DatabaseHelper._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = join(dbPath, 'teacher_jarvis.db');
    _db = await openDatabase(
      fullPath,
      version: 5,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE settings(
        id TEXT PRIMARY KEY,
        userName TEXT,
        goal TEXT,
        wakeTime TEXT,
        bedtime TEXT,
        alarmEnabled INTEGER,
        alarmStyle TEXT,
        strictnessLevel TEXT,
        restDayWeekday INTEGER,
        jokersLeftThisMonth INTEGER,
        jokerMonthKey TEXT,
        ringtoneFiles TEXT,
        ringtoneRotation INTEGER,
        settingsFreezeUntil TEXT,
        pendingRelaxJson TEXT,
        engagementMode INTEGER,
        pauseBudgetMin INTEGER,
        maxPauses INTEGER,
        themeMode TEXT,
        largeText INTEGER,
        speechRate REAL,
        currentLevel TEXT,
        placementDone INTEGER,
        entryPoint INTEGER,
        currentDay INTEGER,
        startDate TEXT,
        requirePhysicalUnlock INTEGER DEFAULT 0,
        deskUnlockCode TEXT DEFAULT 'JARVIS-42',
        lastCompletedCalendarDate TEXT,
        pendingMilestone TEXT,
        consolidationDaysLeft INTEGER DEFAULT 0,
        dailyTargetMinutes INTEGER DEFAULT 60,
        scheduledTimes TEXT DEFAULT '["07:00","19:00"]',
        minExitPct INTEGER DEFAULT 25,
        reminderDelayMinutes INTEGER DEFAULT 120,
        eveningCatchupAlarm INTEGER DEFAULT 1,
        todayProgressDate TEXT,
        todayFocusSeconds INTEGER DEFAULT 0,
        todayBlocksDone TEXT DEFAULT '[]'
      )
    ''');

    await db.execute('''
      CREATE TABLE day_progress(
        day INTEGER PRIMARY KEY,
        blocksDone TEXT,
        score INTEGER,
        completedAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE cards(
        id TEXT PRIMARY KEY,
        type TEXT,
        front TEXT,
        back TEXT,
        example TEXT,
        topic TEXT,
        ruleTag TEXT,
        ease REAL,
        interval INTEGER,
        reps INTEGER,
        lapses INTEGER,
        due TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE review_log(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cardId TEXT,
        date TEXT,
        quality INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE error_log(
        id TEXT PRIMARY KEY,
        date TEXT,
        wrong TEXT,
        right TEXT,
        ruleTag TEXT,
        ruleText TEXT,
        cardId TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE level_tests(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        kind TEXT,
        answersJson TEXT,
        scorePerLevelJson TEXT,
        skillProfileJson TEXT,
        estimatedLevel TEXT,
        weakTagsJson TEXT,
        writingText TEXT,
        writingFeedbackFr TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE chat_sessions(
        id TEXT PRIMARY KEY,
        date TEXT,
        messagesJson TEXT,
        correctionsCount INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE sessions(
        id TEXT PRIMARY KEY,
        date TEXT,
        dayNumber INTEGER,
        plannedBlocks TEXT,
        doneBlocks TEXT,
        focusMinutes INTEGER,
        pauseMinutes INTEGER,
        status TEXT,
        sentencesProduced INTEGER,
        newWords INTEGER,
        cardsReviewed INTEGER,
        cardsCorrect INTEGER,
        errorsCorrected INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE exit_log(
        id TEXT PRIMARY KEY,
        sessionId TEXT,
        date TEXT,
        time TEXT,
        durationSec INTEGER,
        reason TEXT,
        text TEXT,
        declaredBeforeExit INTEGER,
        overBudget INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE wake_log(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        status TEXT,
        alarmStartedAt TEXT,
        firstAnswerAt TEXT,
        completedAt TEXT,
        restarts INTEGER,
        note TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE production_log(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        source TEXT,
        prompt TEXT,
        userText TEXT,
        correctedText TEXT,
        ruleTagsJson TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE health_check_log(
        date TEXT PRIMARY KEY,
        alarmArmed INTEGER,
        permissionsOk INTEGER,
        volumeOk INTEGER,
        soundFileOk INTEGER,
        batteryOk INTEGER,
        bedtimeConfirmedAt TEXT
      )
    ''');

    await _createV2Tables(db);
  }

  Future<void> _createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS active_session_state(
        id TEXT PRIMARY KEY,
        dayNumber INTEGER,
        durationMinutes INTEGER,
        isSurvivalFloor INTEGER,
        alarmTriggered INTEGER,
        blockIdx INTEGER,
        cardIdx INTEGER,
        exIdx INTEGER,
        focusSec INTEGER,
        pauseSecUsed INTEGER,
        pausesUsed INTEGER,
        alarmRestarts INTEGER,
        firstAnswerGiven INTEGER,
        physicalUnlocked INTEGER,
        pauseEndsAtIso TEXT,
        updatedAtIso TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS rule_mastery_log(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ruleTag TEXT,
        date TEXT,
        sampleText TEXT,
        UNIQUE(ruleTag, date)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS voice_recordings(
        id TEXT PRIMARY KEY,
        date TEXT,
        milestone TEXT,
        prompt TEXT,
        filePath TEXT,
        durationSec INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS weekly_goals(
        weekKey TEXT PRIMARY KEY,
        goalText TEXT,
        completed INTEGER,
        chosenAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS kv_store(
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      for (final col in [
        'ALTER TABLE settings ADD COLUMN requirePhysicalUnlock INTEGER DEFAULT 0',
        "ALTER TABLE settings ADD COLUMN deskUnlockCode TEXT DEFAULT 'JARVIS-42'",
        'ALTER TABLE settings ADD COLUMN lastCompletedCalendarDate TEXT',
      ]) {
        try {
          await db.execute(col);
        } catch (_) {}
      }
      await _createV2Tables(db);
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS kv_store(
          key TEXT PRIMARY KEY,
          value TEXT
        )
      ''');
    }
    if (oldVersion < 4) {
      for (final col in [
        'ALTER TABLE settings ADD COLUMN pendingMilestone TEXT',
        'ALTER TABLE settings ADD COLUMN consolidationDaysLeft INTEGER DEFAULT 0',
      ]) {
        try {
          await db.execute(col);
        } catch (_) {}
      }
    }
    if (oldVersion < 5) {
      for (final col in [
        'ALTER TABLE settings ADD COLUMN dailyTargetMinutes INTEGER DEFAULT 60',
        'ALTER TABLE settings ADD COLUMN scheduledTimes TEXT DEFAULT \'["07:00","19:00"]\'',
        'ALTER TABLE settings ADD COLUMN minExitPct INTEGER DEFAULT 25',
        'ALTER TABLE settings ADD COLUMN reminderDelayMinutes INTEGER DEFAULT 120',
        'ALTER TABLE settings ADD COLUMN eveningCatchupAlarm INTEGER DEFAULT 1',
        'ALTER TABLE settings ADD COLUMN todayProgressDate TEXT',
        'ALTER TABLE settings ADD COLUMN todayFocusSeconds INTEGER DEFAULT 0',
        'ALTER TABLE settings ADD COLUMN todayBlocksDone TEXT DEFAULT \'[]\'',
      ]) {
        try {
          await db.execute(col);
        } catch (_) {}
      }
    }
  }

  Future<AppSettings> getSettings() async {
    final db = await database;
    final rows = await db.query('settings', where: 'id = ?', whereArgs: ['default']);
    final today = todayIso();
    if (rows.isEmpty) {
      final def = AppSettings.defaults(today);
      await db.insert('settings', def.toMap());
      return def;
    }

    var current = AppSettings.fromMap(rows.first);
    var dirty = false;

    // Reset daily cumulative counters cleanly on new calendar day
    if (current.todayProgressDate != today) {
      current = current.copyWith(
        todayProgressDate: today,
        todayFocusSeconds: 0,
        todayBlocksDone: const [],
      );
      dirty = true;
    }

    // Reset monthly joker quota automatically on new month
    final monthKey = today.substring(0, 7);
    if (current.jokerMonthKey != monthKey) {
      final monthlyDefault = current.strictnessLevel == 'standard'
          ? 2
          : current.strictnessLevel == 'strict'
              ? 1
              : 0;
      current = current.copyWith(
        jokerMonthKey: monthKey,
        jokersLeftThisMonth: monthlyDefault,
      );
      dirty = true;
    }

    // Apply 7-day freeze relaxation if deadline passed
    if (current.settingsFreezeUntil != null && current.pendingRelaxJson != null) {
      final deadline = DateTime.tryParse(current.settingsFreezeUntil!);
      if (deadline != null && DateTime.now().isAfter(deadline)) {
        final patch = jsonDecode(current.pendingRelaxJson!) as Map<String, dynamic>;
        current = current.copyWith(
          strictnessLevel: (patch['strictnessLevel'] as String?) ?? current.strictnessLevel,
          engagementMode: (patch['engagementMode'] as bool?) ?? current.engagementMode,
          wakeTime: (patch['wakeTime'] as String?) ?? current.wakeTime,
          maxPauses: (patch['maxPauses'] as int?) ?? current.maxPauses,
          pauseBudgetMin: (patch['pauseBudgetMin'] as int?) ?? current.pauseBudgetMin,
          dailyTargetMinutes: (patch['dailyTargetMinutes'] as int?) ?? current.dailyTargetMinutes,
          minExitPct: (patch['minExitPct'] as int?) ?? current.minExitPct,
          alarmEnabled: (patch['alarmEnabled'] as bool?) ?? current.alarmEnabled,
          clearFreeze: true,
        );
        dirty = true;
      }
    }

    if (dirty) {
      await saveSettings(current);
    }
    return current;
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    await db.insert(
      'settings',
      settings.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> addErrorAndCard({
    required String wrong,
    required String right,
    required String ruleTag,
    required String ruleFr,
    String topic = 'grammar',
  }) async {
    final db = await database;
    final today = todayIso();
    final nowMs = DateTime.now().microsecondsSinceEpoch;
    final cardId = 'err-$nowMs';
    final errId = 'log-$nowMs';

    final card = SrsCard(
      id: cardId,
      type: 'error',
      front: wrong.trim(),
      back: right.trim(),
      example: ruleFr,
      topic: topic,
      ruleTag: ruleTag,
      ease: 2.5,
      interval: 0,
      reps: 0,
      lapses: 0,
      due: today,
    );

    await db.transaction((txn) async {
      await txn.insert('cards', card.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert('error_log', {
        'id': errId,
        'date': today,
        'wrong': wrong.trim(),
        'right': right.trim(),
        'ruleTag': ruleTag,
        'ruleText': ruleFr,
        'cardId': cardId,
      });
    });
  }

  Future<int> seedWeakTagCards(
    List<String> tags, {
    List<PlacementQuestion> missedQuestions = const [],
  }) async {
    final db = await database;
    final existingRows = await db.query('cards', columns: ['ruleTag']);
    final existingTags = existingRows
        .map((r) => r['ruleTag'] as String?)
        .whereType<String>()
        .toSet();
    var seeded = 0;

    for (final mq in missedQuestions) {
      if (existingTags.contains(mq.ruleTag)) continue;
      existingTags.add(mq.ruleTag);
      await addErrorAndCard(
        wrong: mq.question,
        right: mq.answer,
        ruleTag: mq.ruleTag,
        ruleFr: mq.ruleFr,
        topic: 'placement',
      );
      seeded += 1;
    }

    final samples = <String, (String, String, String)>{
      'present-be': ('My brother are an engineering student.', 'My brother is an engineering student.', "Avec he/she/it, on utilise 'is' au présent."),
      'basic-vocab': ('I check the sensor values on the chair.', 'I check the sensor values on the screen.', "'Screen' = écran."),
      'numbers-time': ('Half past seven = 07:00', 'Half past seven = 07:30', "'Half past X' signifie X heures trente."),
      'preposition-place': ('The multimeter is between the desk.', 'The multimeter is on the desk.', "'on' = posé sur ; 'in' = dedans."),
      'present-simple': ('She study Python every afternoon.', 'She studies Python every afternoon.', 'À la 3e personne du singulier, le verbe prend -s/-ies.'),
      'basic-adjectives': ('It costs 3 euros, it is very hungry.', 'It costs 3 euros, it is very cheap.', "'Cheap' = bon marché."),
      'past-irregular': ('I go to the lab yesterday.', 'I went to the lab yesterday.', 'Au passé, go devient went.'),
      'tech-vocab': ('We use a thermometer to borrow the temperature.', 'We use a thermometer to measure the temperature.', "'Measure' = mesurer une grandeur physique."),
      'past-questions': ('Did you checked the battery voltage?', 'Did you check the battery voltage?', "Après 'Did', le verbe reste à la base verbale."),
      'comparatives': ('Fiber is more fast than copper.', 'Fiber is faster than copper.', 'Adjectif court → -er + than.'),
      'frequency-adverbs': ('I check always my logs in the morning.', 'I always check my logs in the morning.', "L'adverbe de fréquence se place avant le verbe principal."),
      'preposition-time': ('The node transmitted data since four hours.', 'The node transmitted data for four hours.', "'for' + durée ; 'since' + point de départ."),
      'conditional-1': ('If it will rain, I stay.', 'If it rains, I will stay.', 'Pas de will après if.'),
      'indirect-question': ('Do you know where is the lab?', 'Do you know where the lab is?', 'Ordre sujet + verbe dans les questions indirectes.'),
      'relative-pronoun': ('The sensor who measures heat', 'The sensor which measures heat', 'Pour une chose, utilise which ou that.'),
      'suggest-ing': ('I suggest to check it.', 'I suggest checking it.', 'suggest + verbe en -ing.'),
      'conditional-2': ('If I would have an oscilloscope, I debugged it.', 'If I had an oscilloscope, I would debug it.', 'Conditionnel 2 : If + prétérit, would + base.'),
      'present-perfect': ('Our team worked on this prototype since January.', 'Our team has worked on this prototype since January.', "'Since' + action en cours appelle le present perfect."),
      'b1-linking': ('Because the latency was low, several packets were dropped.', 'Although the latency was low, several packets were dropped.', "'Although' = bien que (opposition) ; 'Therefore' = donc."),
      'i-wish': ('I wish I have more time.', 'I wish I had more time.', 'I wish + prétérit pour un souhait présent.'),
      'past-perfect': ('When I arrived, he left.', 'When I arrived, he had already left.', 'had + participe pour une action antérieure.'),
      'b2-collocations': ('We need to speak the packet-loss issue.', 'We need to address the packet-loss issue.', "'Address an issue' = traiter un problème."),
      'passive-modal': ('Every sensor must calibrated indoors.', 'Every sensor must be calibrated indoors.', 'Passif avec modal : modal + be + participe passé.'),
      'conditional-3': ('If we had checked earlier, we avoided burning it.', 'If we had checked earlier, we would have avoided burning it.', 'Conditionnel 3 : If + had + pp, would have + pp.'),
      'reported-speech': ('He said the firmware will be ready Friday.', 'He said the firmware would be ready Friday.', "Au discours rapporté au passé, 'will' devient 'would'."),
      'pronunciation': ('Lecture rapide sans respecter les groupes de souffle.', 'Shadowing posé sur les blocs oraux essentiels.', 'Répète chaque groupe de mots clairement à 0.9x puis 1.0x.'),
    };

    for (final tag in tags) {
      if (existingTags.contains(tag)) continue;
      final s = samples[tag];
      if (s == null) continue;
      existingTags.add(tag);
      await addErrorAndCard(
        wrong: s.$1,
        right: s.$2,
        ruleTag: tag,
        ruleFr: s.$3,
        topic: 'placement',
      );
      seeded += 1;
    }
    return seeded;
  }

  Future<({List<String> weakTags, Map<String, int> skills})> getLatestDiagnostics() async {
    final db = await database;
    final rows = await db.query('level_tests', orderBy: 'id DESC', limit: 1);
    if (rows.isEmpty) {
      return (weakTags: <String>[], skills: <String, int>{});
    }
    final latest = rows.first;
    final weakTags = <String>[];
    final skills = <String, int>{};
    try {
      final rawTags = latest['weakTagsJson'] as String?;
      if (rawTags != null && rawTags.isNotEmpty) {
        weakTags.addAll(List<String>.from(jsonDecode(rawTags) as List));
      }
    } catch (_) {}
    try {
      final rawSkills = latest['skillProfileJson'] as String?;
      if (rawSkills != null && rawSkills.isNotEmpty) {
        final decoded = jsonDecode(rawSkills) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          if (entry.value is num) {
            skills[entry.key] = (entry.value as num).round();
          }
        }
      }
    } catch (_) {}
    return (weakTags: weakTags, skills: skills);
  }

  Future<void> savePlacementDraft(String draftJson) async {
    final db = await database;
    await db.insert(
      'kv_store',
      {'key': 'placement_draft', 'value': draftJson},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getPlacementDraft() async {
    final db = await database;
    final rows = await db.query('kv_store', where: 'key = ?', whereArgs: ['placement_draft']);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> clearPlacementDraft() async {
    final db = await database;
    await db.delete('kv_store', where: 'key = ?', whereArgs: ['placement_draft']);
  }

  Future<int> enrollDailyWords(List<Map<String, dynamic>> dayWords) async {
    final db = await database;
    final today = todayIso();
    var added = 0;
    for (final w in dayWords) {
      final id = 'word-${w['id']}';
      final existing = await db.query('cards', where: 'id = ?', whereArgs: [id]);
      if (existing.isEmpty) {
        await db.insert('cards', {
          'id': id,
          'type': 'word',
          'front': (w['chunk'] as String?) ?? (w['word'] as String),
          'back': '${w['word']} = ${w['translationFr']}',
          'example': (w['example'] as String?) ?? '',
          'topic': (w['category'] as String?) ?? 'general',
          'ruleTag': 'vocab',
          'ease': 2.5,
          'interval': 0,
          'reps': 0,
          'lapses': 0,
          'due': today,
        });
        added += 1;
      }
    }
    return added;
  }

  /// Anti-avalanche SM-2 backlog smoother: caps active queue at 20 cards and spreads excess across +1..+4 days
  Future<void> smoothBacklogIfOverloaded() async {
    final db = await database;
    final today = todayIso();
    final rows = await db.query(
      'cards',
      where: 'due <= ?',
      whereArgs: [today],
      orderBy: "CASE WHEN type = 'error' THEN 0 ELSE 1 END, lapses DESC, due ASC",
    );
    if (rows.length <= 25) return;

    final overflow = rows.sublist(20);
    await db.transaction((txn) async {
      for (var i = 0; i < overflow.length; i++) {
        final offsetDays = (i % 4) + 1;
        final nextDue = SrsEngine.addDays(today, offsetDays);
        await txn.update(
          'cards',
          {'due': nextDue},
          where: 'id = ?',
          whereArgs: [overflow[i]['id']],
        );
      }
    });
  }

  Future<List<SrsCard>> getDueCards({int limit = 20}) async {
    await smoothBacklogIfOverloaded();
    final db = await database;
    final today = todayIso();
    final rows = await db.query(
      'cards',
      where: 'due <= ?',
      whereArgs: [today],
      orderBy: "CASE WHEN type = 'error' THEN 0 ELSE 1 END, lapses DESC, due ASC, interval ASC",
      limit: limit,
    );
    return rows.map(SrsCard.fromMap).toList();
  }

  Future<void> recordRuleProductionSuccess({
    required String ruleTag,
    required String sampleText,
  }) async {
    final db = await database;
    await db.insert(
      'rule_mastery_log',
      {
        'ruleTag': ruleTag,
        'date': todayIso(),
        'sampleText': sampleText.trim(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<Map<String, int>> getB1RulesMastery() async {
    final db = await database;
    final rows = await db.query('rule_mastery_log');
    final map = <String, int>{};
    for (final r in kPriorityB1Rules) {
      map[r['tag']!] = 0;
    }
    for (final row in rows) {
      final tag = row['ruleTag'] as String;
      map[tag] = (map[tag] ?? 0) + 1;
    }
    return map;
  }

  Future<List<bool>> getLast7DaysActivity() async {
    final db = await database;
    final rows = await db.query(
      'sessions',
      where: 'status IN (?, ?)',
      whereArgs: ['complete', 'survival'],
    );
    final activeDates = rows.map((r) => r['date'] as String).toSet();
    final now = DateTime.now();
    return List.generate(7, (idx) {
      final d = now.subtract(Duration(days: 6 - idx));
      return activeDates.contains(todayIso(d));
    });
  }

  Future<int> countSurvivalDaysLast7Days() async {
    final db = await database;
    final weekAgo = todayIso(DateTime.now().subtract(const Duration(days: 6)));
    final rows = await db.query(
      'sessions',
      where: 'status = ? AND date >= ?',
      whereArgs: ['survival', weekAgo],
    );
    return rows.length;
  }

  Future<Map<String, dynamic>> getWeeklySummary() async {
    final db = await database;
    final weekAgo = todayIso(DateTime.now().subtract(const Duration(days: 6)));
    final sessions = await db.query('sessions', where: 'date >= ?', whereArgs: [weekAgo]);
    final errors = await db.query('error_log', where: 'date >= ?', whereArgs: [weekAgo]);
    final exits = await db.query('exit_log', where: 'date >= ?', whereArgs: [weekAgo]);
    final wakes = await db.query('wake_log', where: 'date >= ?', whereArgs: [weekAgo]);

    var focusMin = 0;
    var sentences = 0;
    var completeCount = 0;
    for (final s in sessions) {
      focusMin += (s['focusMinutes'] as int? ?? 0);
      sentences += (s['sentencesProduced'] as int? ?? 0);
      if (s['status'] == 'complete') completeCount += 1;
    }

    final tagCounts = <String, int>{};
    for (final e in errors) {
      final tag = (e['ruleTag'] as String?) ?? 'grammar';
      tagCounts[tag] = (tagCounts[tag] ?? 0) + 1;
    }
    final topTags = tagCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final honoredWakes = wakes.where((w) => w['status'] == 'honored').length;
    return {
      'completeCount': completeCount,
      'focusMin': focusMin,
      'sentences': sentences,
      'exitsCount': exits.length,
      'topErrors': topTags.take(3).map((e) => '${e.key} (${e.value})').toList(),
      'honoredWakes': honoredWakes,
      'totalWakes': wakes.length,
    };
  }

  Future<void> saveActiveSession(ActiveSessionState state) async {
    final db = await database;
    await db.insert(
      'active_session_state',
      state.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<ActiveSessionState?> getActiveSession() async {
    final db = await database;
    final rows = await db.query('active_session_state', where: 'id = ?', whereArgs: ['active']);
    if (rows.isEmpty) return null;
    return ActiveSessionState.fromMap(rows.first);
  }

  Future<void> clearActiveSession() async {
    final db = await database;
    await db.delete('active_session_state', where: 'id = ?', whereArgs: ['active']);
  }

  Future<String> exportAllJson() async {
    final db = await database;
    final tables = [
      'settings',
      'day_progress',
      'cards',
      'review_log',
      'error_log',
      'level_tests',
      'chat_sessions',
      'sessions',
      'exit_log',
      'wake_log',
      'production_log',
      'health_check_log',
      'rule_mastery_log',
      'voice_recordings',
      'weekly_goals',
    ];
    final payload = <String, dynamic>{};
    for (final t in tables) {
      payload[t] = await db.query(t);
    }
    return jsonEncode({
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'data': payload,
    });
  }

  Future<void> importAllJson(String rawJson) async {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final data = decoded['data'] as Map<String, dynamic>;
    final db = await database;
    final allowedTables = {
      'settings',
      'day_progress',
      'cards',
      'review_log',
      'error_log',
      'level_tests',
      'chat_sessions',
      'sessions',
      'exit_log',
      'wake_log',
      'production_log',
      'health_check_log',
      'rule_mastery_log',
      'voice_recordings',
      'weekly_goals',
    };
    await db.transaction((txn) async {
      for (final entry in data.entries) {
        final table = entry.key;
        if (!allowedTables.contains(table)) continue;
        final rows = entry.value as List<dynamic>;
        await txn.delete(table);
        for (final r in rows) {
          await txn.insert(table, Map<String, dynamic>.from(r as Map));
        }
      }
    });
  }
}
