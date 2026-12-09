import 'dart:convert';

class AppSettings {
  final String userName;
  final String goal; // general | telecom | both
  final String wakeTime;
  final String bedtime;
  final bool alarmEnabled;
  final String alarmStyle; // brutal | ramp10
  final String strictnessLevel; // standard | strict | max
  final int? restDayWeekday;
  final int jokersLeftThisMonth;
  final String jokerMonthKey;
  final List<String> ringtoneFiles;
  final bool ringtoneRotation;
  final String? settingsFreezeUntil;
  final String? pendingRelaxJson;
  final bool engagementMode;
  final int pauseBudgetMin;
  final int maxPauses;
  final String themeMode; // light | dark
  final bool largeText;
  final double speechRate;
  final String currentLevel; // A1 | A2 | A2+ | B1 | B1+
  final bool placementDone;
  final int entryPoint;
  final int currentDay;
  final String startDate;
  // Anti-procrastination & B1 mastery extensions
  final bool requirePhysicalUnlock;
  final String deskUnlockCode;
  final String? lastCompletedCalendarDate;
  final String? pendingMilestone;
  final int consolidationDaysLeft;
  // Fixed daily commitment & custom Android session scheduling
  final int dailyTargetMinutes;
  final List<String> scheduledTimes;
  final int minExitPct;
  final int reminderDelayMinutes;
  final bool eveningCatchupAlarm;
  final String todayProgressDate;
  final int todayFocusSeconds;
  final List<String> todayBlocksDone;

  AppSettings({
    required this.userName,
    required this.goal,
    required this.wakeTime,
    required this.bedtime,
    required this.alarmEnabled,
    required this.alarmStyle,
    required this.strictnessLevel,
    required this.restDayWeekday,
    required this.jokersLeftThisMonth,
    required this.jokerMonthKey,
    required this.ringtoneFiles,
    required this.ringtoneRotation,
    required this.settingsFreezeUntil,
    required this.pendingRelaxJson,
    required this.engagementMode,
    required this.pauseBudgetMin,
    required this.maxPauses,
    required this.themeMode,
    required this.largeText,
    required this.speechRate,
    required this.currentLevel,
    required this.placementDone,
    required this.entryPoint,
    required this.currentDay,
    required this.startDate,
    required this.requirePhysicalUnlock,
    required this.deskUnlockCode,
    required this.lastCompletedCalendarDate,
    this.pendingMilestone,
    this.consolidationDaysLeft = 0,
    this.dailyTargetMinutes = 30,
    this.scheduledTimes = const ['07:00', '19:00'],
    this.minExitPct = 25,
    this.reminderDelayMinutes = 120,
    this.eveningCatchupAlarm = true,
    this.todayProgressDate = '',
    this.todayFocusSeconds = 0,
    this.todayBlocksDone = const [],
  });

  int get dailyTargetSeconds => dailyTargetMinutes * 60;

  int get minExitThresholdSeconds =>
      (dailyTargetSeconds * minExitPct / 100).round().clamp(300, dailyTargetSeconds);

  int effectiveTodayFocusSeconds(String today) =>
      todayProgressDate == today ? todayFocusSeconds : 0;

  List<String> effectiveTodayBlocksDone(String today) =>
      todayProgressDate == today ? todayBlocksDone : const [];

  String get formattedDailyTarget {
    final h = dailyTargetMinutes ~/ 60;
    final m = dailyTargetMinutes % 60;
    if (h == 0) return '$m min';
    if (m == 0) return '${h}h';
    return '${h}h${m.toString().padLeft(2, "0")}';
  }

  factory AppSettings.defaults(String todayIso) => AppSettings(
        userName: 'Apprenant',
        goal: 'both',
        wakeTime: '07:00',
        bedtime: '22:30',
        alarmEnabled: true,
        alarmStyle: 'ramp10',
        strictnessLevel: 'strict',
        restDayWeekday: 7,
        jokersLeftThisMonth: 1,
        jokerMonthKey: todayIso.substring(0, 7),
        ringtoneFiles: const [],
        ringtoneRotation: true,
        settingsFreezeUntil: null,
        pendingRelaxJson: null,
        engagementMode: true,
        pauseBudgetMin: 10,
        maxPauses: 1,
        themeMode: 'light',
        largeText: false,
        speechRate: 0.95,
        currentLevel: 'A2',
        placementDone: false,
        entryPoint: 1,
        currentDay: 1,
        startDate: todayIso,
        requirePhysicalUnlock: false,
        deskUnlockCode: 'JARVIS-42',
        lastCompletedCalendarDate: null,
        pendingMilestone: null,
        consolidationDaysLeft: 0,
        dailyTargetMinutes: 30,
        scheduledTimes: const ['07:00', '19:00'],
        minExitPct: 25,
        reminderDelayMinutes: 120,
        eveningCatchupAlarm: true,
        todayProgressDate: todayIso,
        todayFocusSeconds: 0,
        todayBlocksDone: const [],
      );

  Map<String, dynamic> toMap() => {
        'id': 'default',
        'userName': userName,
        'goal': goal,
        'wakeTime': scheduledTimes.isNotEmpty ? scheduledTimes.first : wakeTime,
        'bedtime': bedtime,
        'alarmEnabled': alarmEnabled ? 1 : 0,
        'alarmStyle': alarmStyle,
        'strictnessLevel': strictnessLevel,
        'restDayWeekday': restDayWeekday,
        'jokersLeftThisMonth': jokersLeftThisMonth,
        'jokerMonthKey': jokerMonthKey,
        'ringtoneFiles': jsonEncode(ringtoneFiles),
        'ringtoneRotation': ringtoneRotation ? 1 : 0,
        'settingsFreezeUntil': settingsFreezeUntil,
        'pendingRelaxJson': pendingRelaxJson,
        'engagementMode': engagementMode ? 1 : 0,
        'pauseBudgetMin': pauseBudgetMin,
        'maxPauses': maxPauses,
        'themeMode': themeMode,
        'largeText': largeText ? 1 : 0,
        'speechRate': speechRate,
        'currentLevel': currentLevel,
        'placementDone': placementDone ? 1 : 0,
        'entryPoint': entryPoint,
        'currentDay': currentDay,
        'startDate': startDate,
        'requirePhysicalUnlock': requirePhysicalUnlock ? 1 : 0,
        'deskUnlockCode': deskUnlockCode,
        'lastCompletedCalendarDate': lastCompletedCalendarDate,
        'pendingMilestone': pendingMilestone,
        'consolidationDaysLeft': consolidationDaysLeft,
        'dailyTargetMinutes': dailyTargetMinutes,
        'scheduledTimes': jsonEncode(scheduledTimes),
        'minExitPct': minExitPct,
        'reminderDelayMinutes': reminderDelayMinutes,
        'eveningCatchupAlarm': eveningCatchupAlarm ? 1 : 0,
        'todayProgressDate': todayProgressDate,
        'todayFocusSeconds': todayFocusSeconds,
        'todayBlocksDone': jsonEncode(todayBlocksDone),
      };

  factory AppSettings.fromMap(Map<String, dynamic> m) {
    final fallbackWake = (m['wakeTime'] as String?) ?? '07:00';
    List<String> parsedTimes = [fallbackWake];
    if (m['scheduledTimes'] != null && (m['scheduledTimes'] as String).isNotEmpty) {
      try {
        final decoded = List<String>.from(jsonDecode(m['scheduledTimes'] as String) as List);
        if (decoded.isNotEmpty) {
          decoded.sort();
          parsedTimes = decoded;
        }
      } catch (_) {}
    }

    List<String> parsedBlocks = const [];
    if (m['todayBlocksDone'] != null && (m['todayBlocksDone'] as String).isNotEmpty) {
      try {
        parsedBlocks = List<String>.from(jsonDecode(m['todayBlocksDone'] as String) as List);
      } catch (_) {}
    }

    return AppSettings(
      userName: (m['userName'] as String?) ?? 'Apprenant',
      goal: (m['goal'] as String?) ?? 'both',
      wakeTime: parsedTimes.first,
      bedtime: (m['bedtime'] as String?) ?? '22:30',
      alarmEnabled: (m['alarmEnabled'] as int? ?? 1) == 1,
      alarmStyle: (m['alarmStyle'] as String?) ?? 'ramp10',
      strictnessLevel: (m['strictnessLevel'] as String?) ?? 'strict',
      restDayWeekday: m['restDayWeekday'] as int?,
      jokersLeftThisMonth: (m['jokersLeftThisMonth'] as int?) ?? 1,
      jokerMonthKey: (m['jokerMonthKey'] as String?) ?? '',
      ringtoneFiles: m['ringtoneFiles'] != null
          ? List<String>.from(jsonDecode(m['ringtoneFiles'] as String) as List)
          : const [],
      ringtoneRotation: (m['ringtoneRotation'] as int? ?? 1) == 1,
      settingsFreezeUntil: m['settingsFreezeUntil'] as String?,
      pendingRelaxJson: m['pendingRelaxJson'] as String?,
      engagementMode: (m['engagementMode'] as int? ?? 1) == 1,
      pauseBudgetMin: (m['pauseBudgetMin'] as int?) ?? 10,
      maxPauses: (m['maxPauses'] as int?) ?? 1,
      themeMode: (m['themeMode'] as String?) ?? 'light',
      largeText: (m['largeText'] as int? ?? 0) == 1,
      speechRate: (m['speechRate'] as num?)?.toDouble() ?? 0.95,
      currentLevel: (m['currentLevel'] as String?) ?? 'A2',
      placementDone: (m['placementDone'] as int? ?? 0) == 1,
      entryPoint: (m['entryPoint'] as int?) ?? 1,
      currentDay: (m['currentDay'] as int?) ?? 1,
      startDate: (m['startDate'] as String?) ?? '',
      requirePhysicalUnlock: (m['requirePhysicalUnlock'] as int? ?? 0) == 1,
      deskUnlockCode: (m['deskUnlockCode'] as String?) ?? 'JARVIS-42',
      lastCompletedCalendarDate: m['lastCompletedCalendarDate'] as String?,
      pendingMilestone: m['pendingMilestone'] as String?,
      consolidationDaysLeft: (m['consolidationDaysLeft'] as int?) ?? 0,
      dailyTargetMinutes: (m['dailyTargetMinutes'] as int?) ?? 30,
      scheduledTimes: parsedTimes,
      minExitPct: (m['minExitPct'] as int?) ?? 25,
      reminderDelayMinutes: (m['reminderDelayMinutes'] as int?) ?? 120,
      eveningCatchupAlarm: (m['eveningCatchupAlarm'] as int? ?? 1) == 1,
      todayProgressDate: (m['todayProgressDate'] as String?) ?? '',
      todayFocusSeconds: (m['todayFocusSeconds'] as int?) ?? 0,
      todayBlocksDone: parsedBlocks,
    );
  }

  AppSettings copyWith({
    String? userName,
    String? goal,
    String? wakeTime,
    String? bedtime,
    bool? alarmEnabled,
    String? alarmStyle,
    String? strictnessLevel,
    int? restDayWeekday,
    bool clearRestDay = false,
    int? jokersLeftThisMonth,
    String? jokerMonthKey,
    List<String>? ringtoneFiles,
    bool? ringtoneRotation,
    String? settingsFreezeUntil,
    bool clearFreeze = false,
    String? pendingRelaxJson,
    bool? engagementMode,
    int? pauseBudgetMin,
    int? maxPauses,
    String? themeMode,
    bool? largeText,
    double? speechRate,
    String? currentLevel,
    bool? placementDone,
    int? entryPoint,
    int? currentDay,
    String? startDate,
    bool? requirePhysicalUnlock,
    String? deskUnlockCode,
    String? lastCompletedCalendarDate,
    String? pendingMilestone,
    bool clearPendingMilestone = false,
    int? consolidationDaysLeft,
    int? dailyTargetMinutes,
    List<String>? scheduledTimes,
    int? minExitPct,
    int? reminderDelayMinutes,
    bool? eveningCatchupAlarm,
    String? todayProgressDate,
    int? todayFocusSeconds,
    List<String>? todayBlocksDone,
  }) {
    final nextTimes = scheduledTimes ?? this.scheduledTimes;
    final sortedTimes = [...nextTimes]..sort();
    return AppSettings(
      userName: userName ?? this.userName,
      goal: goal ?? this.goal,
      wakeTime: sortedTimes.isNotEmpty ? sortedTimes.first : (wakeTime ?? this.wakeTime),
      bedtime: bedtime ?? this.bedtime,
      alarmEnabled: alarmEnabled ?? this.alarmEnabled,
      alarmStyle: alarmStyle ?? this.alarmStyle,
      strictnessLevel: strictnessLevel ?? this.strictnessLevel,
      restDayWeekday: clearRestDay ? null : (restDayWeekday ?? this.restDayWeekday),
      jokersLeftThisMonth: jokersLeftThisMonth ?? this.jokersLeftThisMonth,
      jokerMonthKey: jokerMonthKey ?? this.jokerMonthKey,
      ringtoneFiles: ringtoneFiles ?? this.ringtoneFiles,
      ringtoneRotation: ringtoneRotation ?? this.ringtoneRotation,
      settingsFreezeUntil: clearFreeze ? null : (settingsFreezeUntil ?? this.settingsFreezeUntil),
      pendingRelaxJson: clearFreeze ? null : (pendingRelaxJson ?? this.pendingRelaxJson),
      engagementMode: engagementMode ?? this.engagementMode,
      pauseBudgetMin: pauseBudgetMin ?? this.pauseBudgetMin,
      maxPauses: maxPauses ?? this.maxPauses,
      themeMode: themeMode ?? this.themeMode,
      largeText: largeText ?? this.largeText,
      speechRate: speechRate ?? this.speechRate,
      currentLevel: currentLevel ?? this.currentLevel,
      placementDone: placementDone ?? this.placementDone,
      entryPoint: entryPoint ?? this.entryPoint,
      currentDay: currentDay ?? this.currentDay,
      startDate: startDate ?? this.startDate,
      requirePhysicalUnlock: requirePhysicalUnlock ?? this.requirePhysicalUnlock,
      deskUnlockCode: deskUnlockCode ?? this.deskUnlockCode,
      lastCompletedCalendarDate: lastCompletedCalendarDate ?? this.lastCompletedCalendarDate,
      pendingMilestone: clearPendingMilestone ? null : (pendingMilestone ?? this.pendingMilestone),
      consolidationDaysLeft: consolidationDaysLeft ?? this.consolidationDaysLeft,
      dailyTargetMinutes: dailyTargetMinutes ?? this.dailyTargetMinutes,
      scheduledTimes: sortedTimes,
      minExitPct: minExitPct ?? this.minExitPct,
      reminderDelayMinutes: reminderDelayMinutes ?? this.reminderDelayMinutes,
      eveningCatchupAlarm: eveningCatchupAlarm ?? this.eveningCatchupAlarm,
      todayProgressDate: todayProgressDate ?? this.todayProgressDate,
      todayFocusSeconds: todayFocusSeconds ?? this.todayFocusSeconds,
      todayBlocksDone: todayBlocksDone ?? this.todayBlocksDone,
    );
  }
}

class SrsCard {
  final String id;
  final String type; // word | error
  final String front;
  final String back;
  final String example;
  final String topic;
  final String? ruleTag;
  final double ease;
  final int interval;
  final int reps;
  final int lapses;
  final String due; // YYYY-MM-DD

  SrsCard({
    required this.id,
    required this.type,
    required this.front,
    required this.back,
    required this.example,
    required this.topic,
    this.ruleTag,
    required this.ease,
    required this.interval,
    required this.reps,
    required this.lapses,
    required this.due,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type,
        'front': front,
        'back': back,
        'example': example,
        'topic': topic,
        'ruleTag': ruleTag,
        'ease': ease,
        'interval': interval,
        'reps': reps,
        'lapses': lapses,
        'due': due,
      };

  factory SrsCard.fromMap(Map<String, dynamic> m) => SrsCard(
        id: m['id'] as String,
        type: m['type'] as String,
        front: m['front'] as String,
        back: m['back'] as String,
        example: (m['example'] as String?) ?? '',
        topic: (m['topic'] as String?) ?? 'general',
        ruleTag: m['ruleTag'] as String?,
        ease: (m['ease'] as num).toDouble(),
        interval: m['interval'] as int,
        reps: m['reps'] as int,
        lapses: m['lapses'] as int,
        due: m['due'] as String,
      );
}

class JarvisCorrection {
  final String wrong;
  final String right;
  final String ruleTag;
  final String ruleFr;

  JarvisCorrection({
    required this.wrong,
    required this.right,
    required this.ruleTag,
    required this.ruleFr,
  });

  factory JarvisCorrection.fromJson(Map<String, dynamic> j) => JarvisCorrection(
        wrong: (j['wrong'] as String?) ?? '',
        right: (j['right'] as String?) ?? '',
        ruleTag: (j['ruleTag'] as String?) ?? 'grammar',
        ruleFr: (j['ruleFr'] as String?) ?? '',
      );
}

class PlacementQuestion {
  final String id;
  final String level;
  final String skill;
  final String ruleTag;
  final String ruleFr;
  final String promptFr;
  final String question;
  final String? audioText;
  final List<String> options;
  final String answer;

  PlacementQuestion({
    required this.id,
    required this.level,
    required this.skill,
    required this.ruleTag,
    required this.ruleFr,
    required this.promptFr,
    required this.question,
    this.audioText,
    required this.options,
    required this.answer,
  });

  factory PlacementQuestion.fromJson(Map<String, dynamic> j) => PlacementQuestion(
        id: j['id'] as String,
        level: j['level'] as String,
        skill: j['skill'] as String,
        ruleTag: j['ruleTag'] as String,
        ruleFr: j['ruleFr'] as String,
        promptFr: j['promptFr'] as String,
        question: j['question'] as String,
        audioText: j['audioText'] as String?,
        options: List<String>.from(j['options'] as List),
        answer: j['answer'] as String,
      );
}

class WordItem {
  final String id;
  final String word;
  final String chunk;
  final String translationFr;
  final String phonetic;
  final String category;
  final String level;
  final List<String> examples;

  WordItem({
    required this.id,
    required this.word,
    required this.chunk,
    required this.translationFr,
    required this.phonetic,
    required this.category,
    required this.level,
    required this.examples,
  });

  factory WordItem.fromJson(Map<String, dynamic> j) => WordItem(
        id: j['id'] as String,
        word: j['word'] as String,
        chunk: (j['chunk'] as String?) ?? (j['word'] as String),
        translationFr: j['translationFr'] as String,
        phonetic: j['phonetic'] as String,
        category: j['category'] as String,
        level: j['level'] as String,
        examples: List<String>.from(j['examples'] as List),
      );
}

class ActiveSessionState {
  final int dayNumber;
  final int durationMinutes;
  final bool isSurvivalFloor;
  final bool alarmTriggered;
  final int blockIdx;
  final int cardIdx;
  final int exIdx;
  final int focusSec;
  final int pauseSecUsed;
  final int pausesUsed;
  final int alarmRestarts;
  final bool firstAnswerGiven;
  final bool physicalUnlocked;
  final String? pauseEndsAtIso;
  final String updatedAtIso;

  ActiveSessionState({
    required this.dayNumber,
    required this.durationMinutes,
    required this.isSurvivalFloor,
    required this.alarmTriggered,
    required this.blockIdx,
    required this.cardIdx,
    required this.exIdx,
    required this.focusSec,
    required this.pauseSecUsed,
    required this.pausesUsed,
    required this.alarmRestarts,
    required this.firstAnswerGiven,
    required this.physicalUnlocked,
    required this.pauseEndsAtIso,
    required this.updatedAtIso,
  });

  Map<String, dynamic> toMap() => {
        'id': 'active',
        'dayNumber': dayNumber,
        'durationMinutes': durationMinutes,
        'isSurvivalFloor': isSurvivalFloor ? 1 : 0,
        'alarmTriggered': alarmTriggered ? 1 : 0,
        'blockIdx': blockIdx,
        'cardIdx': cardIdx,
        'exIdx': exIdx,
        'focusSec': focusSec,
        'pauseSecUsed': pauseSecUsed,
        'pausesUsed': pausesUsed,
        'alarmRestarts': alarmRestarts,
        'firstAnswerGiven': firstAnswerGiven ? 1 : 0,
        'physicalUnlocked': physicalUnlocked ? 1 : 0,
        'pauseEndsAtIso': pauseEndsAtIso,
        'updatedAtIso': updatedAtIso,
      };

  factory ActiveSessionState.fromMap(Map<String, dynamic> m) => ActiveSessionState(
        dayNumber: m['dayNumber'] as int,
        durationMinutes: m['durationMinutes'] as int,
        isSurvivalFloor: (m['isSurvivalFloor'] as int? ?? 0) == 1,
        alarmTriggered: (m['alarmTriggered'] as int? ?? 0) == 1,
        blockIdx: m['blockIdx'] as int,
        cardIdx: m['cardIdx'] as int,
        exIdx: m['exIdx'] as int,
        focusSec: m['focusSec'] as int,
        pauseSecUsed: m['pauseSecUsed'] as int,
        pausesUsed: m['pausesUsed'] as int,
        alarmRestarts: m['alarmRestarts'] as int,
        firstAnswerGiven: (m['firstAnswerGiven'] as int? ?? 0) == 1,
        physicalUnlocked: (m['physicalUnlocked'] as int? ?? 0) == 1,
        pauseEndsAtIso: m['pauseEndsAtIso'] as String?,
        updatedAtIso: m['updatedAtIso'] as String,
      );
}
