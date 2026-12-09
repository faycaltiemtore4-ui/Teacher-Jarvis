import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../data/curriculum_loader.dart';
import '../data/database_helper.dart';
import '../engine/srs_engine.dart';
import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/alarm_service.dart';
import '../services/native_engagement_service.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class SessionScreen extends StatefulWidget {
  final AppSettings settings;
  final int durationMinutes; // 5 (survival) or 25 (full)
  final bool isSurvivalFloor;
  final bool alarmTriggered;
  final ActiveSessionState? resumeState;
  final VoidCallback onCompleted;

  const SessionScreen({
    super.key,
    required this.settings,
    required this.durationMinutes,
    this.isSurvivalFloor = false,
    required this.alarmTriggered,
    this.resumeState,
    required this.onCompleted,
  });

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> with WidgetsBindingObserver {
  // Phases: physical_unlock | micro_wake | contract | active | paused | unplanned_exit
  late String _phase;
  late List<String> _plannedBlocks;
  int _blockIdx = 0;

  Map<String, dynamic>? _dayData;
  List<SrsCard> _dueCards = [];
  final Set<String> _requeuedCardIds = {};
  int _cardIdx = 0;
  bool _cardFlipped = false;

  // Block B oral shadowing state
  bool _modelListened = false;
  bool _shadowConfirmed = false;
  bool _shadowListening = false;
  String _shadowTranscript = '';
  int _shadowAttempts = 0;
  double? _shadowRate;

  // Block C exercise state
  int _exIdx = 0;
  String? _selectedOpt;
  final _textAnsCtrl = TextEditingController();
  final _retryCtrl = TextEditingController();
  String _retryInputText = '';
  List<String> _orderedWords = [];
  List<int> _orderedWordIndices = [];
  String _spokenTranscript = '';
  bool _listeningSpeech = false;
  String? _exFeedback;
  bool _exCorrect = false;
  bool _fastListened = false;
  int? _reflexRemainingSec;
  int _reflexElapsedSec = 0;
  String? _reflexStartedExId;
  int _errorsLogged = 0;
  int _cardsCorrect = 0;

  // Block D 3-turn dialogue state
  final _prodCtrl = TextEditingController();
  bool _submittingProd = false;
  bool _prodSpeechListening = false;
  bool _autoVoiceBlockD = true;
  bool _dialogueDone = false;
  int _sentencesProducedCount = 0;
  final List<Map<String, dynamic>> _dialogueTurns = [];
  bool _dialogueInitialized = false;

  // Engagement, alarm & timers
  bool _firstAnswerGiven = false;
  bool _physicalUnlocked = true;
  int _movementCount = 0;
  final _deskCodeCtrl = TextEditingController();
  int _focusSec = 0;
  int _pauseSecUsed = 0;
  int _pausesUsed = 0;
  int _alarmRestarts = 0;
  int _pauseCountdownSec = 0;
  int _enrolledWordsCount = 0;
  bool _finishing = false;

  // Fixed daily quota, anti-AFK, partial-exit threshold & adaptive fill cycles
  int _baseTodaySec = 0;
  int _sessionMinSliceSec = 300;
  int _extraCycle = 0;
  bool _afkPaused = false;
  bool _isForeground = true;
  bool _loadingExtra = false;
  bool _microWakeRevealed = false;
  final Set<String> _doneBlocksToday = {};

  DateTime _lastActivity = DateTime.now();
  Timer? _tickTimer;
  Timer? _motionPollTimer;
  Timer? _backgroundRestartTimer;

  int get _dailyTargetSec => widget.settings.dailyTargetSeconds;
  int get _totalTodaySec => _baseTodaySec + _focusSec;
  bool get _isDailyQuotaMet => _totalTodaySec >= _dailyTargetSec;
  bool get _canLeaveCleanly => _isDailyQuotaMet || _focusSec >= _sessionMinSliceSec;

  int get _remainingTodaySec =>
      (_dailyTargetSec - _totalTodaySec).clamp(0, _dailyTargetSec);

  void _markActive() {
    _lastActivity = DateTime.now();
    if (_afkPaused && mounted) {
      setState(() => _afkPaused = false);
    }
  }

  String _formatMinSec(int totalSec) {
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '${m.toString().padLeft(2, "0")}:${s.toString().padLeft(2, "0")}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final today = todayIso();
    final savedTodayFocus = widget.settings.effectiveTodayFocusSeconds(today);
    final resumedFocus = widget.resumeState?.focusSec ?? 0;
    _baseTodaySec = (savedTodayFocus - resumedFocus).clamp(0, _dailyTargetSec);
    _doneBlocksToday.addAll(widget.settings.effectiveTodayBlocksDone(today));
    final remAtStart = (_dailyTargetSec - _baseTodaySec).clamp(0, _dailyTargetSec);
    final rawSlice = widget.settings.minExitThresholdSeconds;
    _sessionMinSliceSec = remAtStart > 0 ? remAtStart.clamp(1, rawSlice) : 0;

    final r = widget.resumeState;
    _plannedBlocks = ['A', 'B', 'C', 'D', 'E'];

    if (r != null) {
      _blockIdx = r.blockIdx.clamp(0, _plannedBlocks.length - 1);
      _cardIdx = r.cardIdx;
      _exIdx = r.exIdx;
      _focusSec = r.focusSec;
      _pauseSecUsed = r.pauseSecUsed;
      _pausesUsed = r.pausesUsed;
      _alarmRestarts = r.alarmRestarts;
      _firstAnswerGiven = r.firstAnswerGiven;
      _physicalUnlocked = r.physicalUnlocked;
      final alreadyUnlocked = _focusSec >= _sessionMinSliceSec || _totalTodaySec >= _dailyTargetSec;
      _phase = (widget.settings.engagementMode && !alreadyUnlocked)
          ? 'unplanned_exit'
          : 'active';
    } else if (widget.alarmTriggered) {
      if (widget.settings.requirePhysicalUnlock) {
        _physicalUnlocked = false;
        _phase = 'physical_unlock';
        _startMotionMonitor();
      } else {
        _phase = 'micro_wake';
      }
    } else if (widget.settings.engagementMode) {
      _phase = 'contract';
    } else {
      _phase = 'active';
    }

    _initSession();
  }

  void _startMotionMonitor() {
    NativeEngagementService.startMotionDetector();
    _motionPollTimer?.cancel();
    _motionPollTimer = Timer.periodic(const Duration(milliseconds: 350), (_) async {
      final count = await NativeEngagementService.getMovementCount();
      if (!mounted) return;
      setState(() => _movementCount = count);
      if (count >= 15 && _phase == 'physical_unlock') {
        _motionPollTimer?.cancel();
        await NativeEngagementService.stopMotionDetector();
        if (!mounted) return;
        setState(() {
          _physicalUnlocked = true;
          _phase = 'micro_wake';
        });
      }
    });
  }

  Future<void> _initSession() async {
    final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;
    final diag = await DatabaseHelper.instance.getLatestDiagnostics();
    var day = await CurriculumLoader.loadDay(
      dayNum,
      goal: widget.settings.goal,
      weakTags: diag.weakTags,
      skillProfile: diag.skills,
      consolidation: widget.settings.consolidationDaysLeft > 0,
    );
    final due = await DatabaseHelper.instance.getDueCards(limit: 20);

    // If resuming later the same day after a clean partial exit, skip blocks already completed today
    var initialBlockIdx = _blockIdx;
    final alreadyValidatedToday = widget.settings.lastCompletedCalendarDate == todayIso();
    if (widget.resumeState == null && _doneBlocksToday.isNotEmpty) {
      final coreDone = ['A', 'B', 'C', 'D'].every(_doneBlocksToday.contains);
      if (coreDone) {
        if (_isDailyQuotaMet && !alreadyValidatedToday) {
          initialBlockIdx = 4; // Ready for final Block E validation
        } else {
          _extraCycle = 1;
          day = await CurriculumLoader.loadExtraPracticeBatch(
            dayNumber: dayNum,
            cycle: _extraCycle,
            goal: widget.settings.goal,
            weakTags: diag.weakTags,
          );
          initialBlockIdx = 2; // Jump into adaptive practice C -> D
        }
      } else {
        for (var i = 0; i < 4; i++) {
          if (!_doneBlocksToday.contains(_plannedBlocks[i])) {
            initialBlockIdx = i;
            break;
          }
        }
      }
    }

    await JarvisAlarmService.showPersistentSessionLockNotification(
      true,
      remainingMin: (_remainingTodaySec / 60).ceil(),
      targetLabel: widget.settings.formattedDailyTarget,
    );

    if (mounted) {
      setState(() {
        _dayData = day;
        _dueCards = due;
        _blockIdx = initialBlockIdx;
      });
    }

    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_phase == 'active' && _isForeground) {
        final idleSec = DateTime.now().difference(_lastActivity).inSeconds;
        // Anti-AFK: pause active timer silently after 90s idle so empty screen time never counts
        if (idleSec >= 90) {
          if (!_afkPaused) {
            setState(() => _afkPaused = true);
          }
          // "No pitié" before crossing minimum slice when launched by scheduled alarm
          if (widget.alarmTriggered && !_canLeaveCleanly) {
            final noPityLimit = widget.settings.strictnessLevel == 'max' ? 95 : 120;
            if (idleSec >= noPityLimit) {
              _alarmRestarts += 1;
              _lastActivity = DateTime.now();
              JarvisAlarmService.restartAlarmImmediately(widget.settings);
            }
          }
          return;
        }

        if (mounted) {
          setState(() {
            _afkPaused = false;
            _focusSec += 1;
          });
        } else {
          _focusSec += 1;
        }

        final currentBlk = _blockIdx < _plannedBlocks.length ? _plannedBlocks[_blockIdx] : '';
        if (currentBlk == 'C' && _dayData != null && _exFeedback == null) {
          final exercises = _dayData!['exercises'] as List<dynamic>;
          if (_exIdx < exercises.length) {
            final ex = Map<String, dynamic>.from(exercises[_exIdx] as Map);
            final limit = ex['timeLimitSec'] as int?;
            final exId = ex['id'] as String?;
            if (limit != null && _reflexStartedExId == exId) {
              setState(() {
                _reflexElapsedSec += 1;
                if ((_reflexRemainingSec ?? 0) > 0) {
                  _reflexRemainingSec = (_reflexRemainingSec ?? 1) - 1;
                }
              });
            }
          }
        }
        if (_focusSec % 10 == 0) {
          _persistActiveState();
        }
        if (_focusSec % 30 == 0) {
          _persistTodayProgressSnapshot();
        }
      } else if (_phase == 'paused') {
        _pauseSecUsed += 1;
        if (_pauseCountdownSec > 0) {
          setState(() => _pauseCountdownSec -= 1);
          if (_pauseCountdownSec == 0 && widget.alarmTriggered && !_canLeaveCleanly) {
            _alarmRestarts += 1;
            JarvisAlarmService.restartAlarmImmediately(widget.settings);
          }
        }
      } else if (_phase == 'micro_wake' || _phase == 'physical_unlock') {
        setState(() {});
      }
    });
  }

  Future<void> _persistTodayProgressSnapshot() async {
    final today = todayIso();
    final updated = widget.settings.copyWith(
      todayProgressDate: today,
      todayFocusSeconds: _totalTodaySec,
      todayBlocksDone: _doneBlocksToday.toList(),
    );
    await DatabaseHelper.instance.saveSettings(updated);
  }

  Future<void> _persistActiveState({String? pauseEndsAtIso}) async {
    await DatabaseHelper.instance.saveActiveSession(
      ActiveSessionState(
        dayNumber: widget.resumeState?.dayNumber ?? widget.settings.currentDay,
        durationMinutes: widget.settings.dailyTargetMinutes,
        isSurvivalFloor: false,
        alarmTriggered: widget.alarmTriggered,
        blockIdx: _blockIdx,
        cardIdx: _cardIdx,
        exIdx: _exIdx,
        focusSec: _focusSec,
        pauseSecUsed: _pauseSecUsed,
        pausesUsed: _pausesUsed,
        alarmRestarts: _alarmRestarts,
        firstAnswerGiven: _firstAnswerGiven,
        physicalUnlocked: _physicalUnlocked,
        pauseEndsAtIso: pauseEndsAtIso,
        updatedAtIso: DateTime.now().toIso8601String(),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickTimer?.cancel();
    _motionPollTimer?.cancel();
    _backgroundRestartTimer?.cancel();
    NativeEngagementService.stopMotionDetector();
    SpeechService.stop();
    _textAnsCtrl.dispose();
    _retryCtrl.dispose();
    _prodCtrl.dispose();
    _deskCodeCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _isForeground = false;
      if (_phase == 'active') {
        _persistTodayProgressSnapshot();
        if (!_canLeaveCleanly) {
          _persistActiveState();
          if (widget.alarmTriggered) {
            _backgroundRestartTimer?.cancel();
            _backgroundRestartTimer = Timer(const Duration(seconds: 10), () {
              _alarmRestarts += 1;
              JarvisAlarmService.restartAlarmImmediately(widget.settings);
            });
          }
        }
      }
    } else if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      _markActive();
      _backgroundRestartTimer?.cancel();
      if (_phase == 'active' && widget.settings.engagementMode && !_canLeaveCleanly) {
        setState(() => _phase = 'unplanned_exit');
      }
    }
  }

  Future<void> _onFirstAnswer() async {
    _markActive();
    if (!_firstAnswerGiven) {
      _firstAnswerGiven = true;
      await JarvisAlarmService.stopAlarm();
      if (widget.alarmTriggered) {
        await JarvisAlarmService.scheduleMorningAlarm(widget.settings);
      }
    }
  }

  Future<void> _startContract() async {
    _markActive();
    if (widget.settings.engagementMode && !_canLeaveCleanly) {
      await NativeEngagementService.startScreenPinning();
    }
    setState(() => _phase = 'active');
    await _persistActiveState();
  }

  String _normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9'\s]"), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  String _sentenceStarter(String tag) {
    switch (tag) {
      case 'present-be':
        return 'I am … . This … is … .';
      case 'articles':
        return 'I need a … and an … . The … is … .';
      case 'prepositions':
      case 'preposition-place':
        return 'The … is on / in / next to … .';
      case 'present-simple':
        return 'Every day, I … . It usually … .';
      case 'present-continuous':
        return 'Right now, I am …-ing while … .';
      case 'past-irregular':
        return 'Yesterday, I went … and … .';
      case 'comparatives':
        return '… is more … than … because … .';
      case 'modals':
        return 'We should … because … . You must … .';
      case 'conditional-1':
        return 'If … happens, I will … .';
      case 'relative-pronoun':
        return 'The person who … uses a … which … .';
      case 'present-perfect':
        return 'I have already … . Yesterday, I … .';
      case 'suggest-ing':
        return 'I suggest …-ing because … .';
      case 'indirect-question':
        return 'Could you tell me where / why …?';
      case 'b1-linking':
        return 'Although …, … . Therefore, … .';
      case 'passive-modal':
        return 'The … is … before it is … .';
      case 'conditional-2':
        return 'If I had …, I would … .';
      default:
        return 'In my opinion, … because … . For example, … .';
    }
  }

  ({int score, List<({String word, bool matched})> words}) _evaluateSpokenWords(
    String target,
    String spoken,
  ) {
    final rawTokens = target.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final spokenSet = _normalize(spoken).split(' ').where((w) => w.isNotEmpty).toSet();
    final words = <({String word, bool matched})>[];
    var total = 0;
    var hits = 0;
    for (final raw in rawTokens) {
      final norm = _normalize(raw);
      if (norm.isEmpty) {
        words.add((word: raw, matched: true));
        continue;
      }
      total += 1;
      final matched = spokenSet.any((sp) =>
          sp == norm ||
          (norm.length >= 4 &&
              sp.length >= 4 &&
              (sp.startsWith(norm.substring(0, (norm.length * 0.75).floor())) ||
                  norm.startsWith(sp.substring(0, (sp.length * 0.75).floor())))));
      if (matched) hits += 1;
      words.add((word: raw, matched: matched));
    }
    final score = total == 0 ? 100 : ((hits / total) * 100).round();
    return (score: score, words: words);
  }

  Future<void> _gradeSrsCard(SrsCard c, int q) async {
    await _onFirstAnswer();
    final updated = SrsEngine.gradeCard(c, q);
    final db = await DatabaseHelper.instance.database;
    await db.update('cards', updated.toMap(), where: 'id = ?', whereArgs: [c.id]);
    await db.insert('review_log', {'cardId': c.id, 'date': todayIso(), 'quality': q});
    if (q >= 3) _cardsCorrect += 1;
    if (!mounted) return;
    setState(() {
      if (q == 1 && !_requeuedCardIds.contains(c.id)) {
        _requeuedCardIds.add(c.id);
        _dueCards = [..._dueCards, updated];
      }
      _cardFlipped = false;
      _cardIdx += 1;
    });
    if (_cardIdx >= _dueCards.length) {
      await _advanceBlock('A');
    } else {
      await _persistActiveState();
    }
  }

  Future<void> _checkExercise(Map<String, dynamic> ex) async {
    await _onFirstAnswer();
    final type = ex['type'] as String;
    final expected = (ex['answer'] as String?) ?? '';
    final acceptedList = List<String>.from((ex['acceptedAnswers'] as List<dynamic>?) ?? const []);

    String userAns = '';
    bool ok = false;

    if (type == 'choice' || type == 'listen' || type == 'read') {
      userAns = _selectedOpt ?? '';
      ok = userAns == expected;
    } else if (type == 'fill' || type == 'dictation' || type == 'translate') {
      userAns = _textAnsCtrl.text.trim();
      final normUser = _normalize(userAns);
      ok = normUser == _normalize(expected) ||
          acceptedList.any((alt) => _normalize(alt) == normUser);
    } else if (type == 'order') {
      userAns = _orderedWords.join(' ');
      ok = _normalize(userAns) == _normalize(expected);
    } else if (type == 'speak') {
      userAns = _spokenTranscript.trim().isNotEmpty ? _spokenTranscript.trim() : expected;
      final spEval = _evaluateSpokenWords(expected, userAns);
      ok = spEval.score >= 60;
    }

    if (!ok && userAns.isNotEmpty) {
      _errorsLogged += 1;
      await DatabaseHelper.instance.addErrorAndCard(
        wrong: userAns,
        right: expected,
        ruleTag: (ex['tag'] as String?) ?? 'grammar',
        ruleFr: (ex['rule'] as String?) ?? '',
        topic: 'session',
      );
    }

    if (!mounted) return;
    setState(() {
      _exCorrect = ok;
      if (type == 'speak') {
        final spEval = _evaluateSpokenWords(expected, userAns);
        final limit = ex['timeLimitSec'] as int?;
        if (ok && limit != null) {
          _exFeedback = _reflexElapsedSec <= limit
              ? '✓ Réflexe rapide en ${_reflexElapsedSec}s (${spEval.score}%) ! ${ex['rule'] ?? ''}'
              : '✓ Validé en ${_reflexElapsedSec}s (${spEval.score}%) — vise < ${limit}s la prochaine fois.';
        } else {
          _exFeedback = ok
              ? '✓ Transcription reconnue (${spEval.score}% des mots cibles) ! ${ex['rule'] ?? ''}'
              : '✗ Correspondance de transcription : ${spEval.score}% · Phrase modèle : $expected';
        }
      } else {
        _exFeedback = ok
            ? '✓ Correct ! ${ex['rule'] ?? ''}'
            : '✗ Attendu : $expected · ${ex['rule'] ?? ''}';
      }
    });
  }

  void _nextExercise(List<dynamic> exercises) {
    final finishedAll = _exIdx + 1 >= exercises.length;
    setState(() {
      _exFeedback = null;
      _selectedOpt = null;
      _fastListened = false;
      _reflexRemainingSec = null;
      _reflexElapsedSec = 0;
      _reflexStartedExId = null;
      _textAnsCtrl.clear();
      _retryCtrl.clear();
      _retryInputText = '';
      _orderedWords = [];
      _orderedWordIndices = [];
      _spokenTranscript = '';
      if (!finishedAll) {
        _exIdx += 1;
      }
    });
    if (finishedAll) {
      _advanceBlock('C');
    } else {
      _persistActiveState();
    }
  }

  double _naturalRateForDay(int dayNum) {
    if (dayNum >= 61) return 1.15;
    if (dayNum >= 31) return 1.1;
    return widget.settings.speechRate;
  }

  void _ensureDialogueInitialized(Map<String, dynamic> day) {
    if (_dialogueInitialized) return;
    _dialogueInitialized = true;
    final prod = Map<String, dynamic>.from((day['production'] as Map?) ?? const {});
    final mustUse = List<String>.from((prod['mustUseWords'] as List<dynamic>?) ?? const []);
    final opener =
        'Hi ${widget.settings.userName}! Today we practice "${day['theme']}". ${mustUse.isNotEmpty ? 'Try to use: ${mustUse.join(", ")}. ' : ''}To begin: ${prod['promptFr']}';
    _dialogueTurns.add({'role': 'assistant', 'content': opener});
    if (_autoVoiceBlockD) {
      final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoVoiceBlockD) {
          SpeechService.speak(opener, rate: _naturalRateForDay(dayNum));
        }
      });
    }
  }

  Future<void> _submitDialogueTurn(Map<String, dynamic> day) async {
    final text = _prodCtrl.text.trim();
    if (text.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Réponds avec une courte phrase en anglais.')),
      );
      return;
    }
    if (_dialogueDone || _submittingProd) return;
    await _onFirstAnswer();
    setState(() => _submittingProd = true);

    final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;
    final prod = Map<String, dynamic>.from(day['production'] as Map);
    final mustUse = List<String>.from((prod['mustUseWords'] as List<dynamic>?) ?? const []);
    final targetTag = (prod['targetRuleTag'] as String?) ?? (day['targetRuleTag'] as String?);
    final userTurnCount = _dialogueTurns.where((t) => t['role'] == 'user').length;
    final nextTurnNumber = userTurnCount + 1;

    final apiHistory = [
      for (final t in _dialogueTurns)
        {'role': t['role'] as String, 'content': t['content'] as String},
      {'role': 'user', 'content': text},
    ];

    final db = await DatabaseHelper.instance.database;
    try {
      final res = await AiService.sessionDialogue(
        messages: apiHistory,
        turnNumber: nextTurnNumber,
        learnerLevel: widget.settings.currentLevel,
        goal: widget.settings.goal,
        userName: widget.settings.userName,
        dayNumber: dayNum,
        dailyTheme: (day['theme'] as String?) ?? '',
        targetWords: mustUse,
        targetRuleTag: targetTag ?? 'general communication',
      );

      for (final c in res.corrections) {
        _errorsLogged += 1;
        await DatabaseHelper.instance.addErrorAndCard(
          wrong: c.wrong,
          right: c.right,
          ruleTag: c.ruleTag,
          ruleFr: c.ruleFr,
          topic: 'production',
        );
      }

      if (res.usedTargetRule && res.corrections.isEmpty && targetTag != null) {
        await DatabaseHelper.instance.recordRuleProductionSuccess(
          ruleTag: targetTag,
          sampleText: text,
        );
      }

      await db.insert('production_log', {
        'date': todayIso(),
        'source': widget.isSurvivalFloor ? 'survival' : 'session',
        'prompt': (_dialogueTurns.last['content'] as String?) ?? '',
        'userText': text,
        'correctedText': res.recast,
        'ruleTagsJson': jsonEncode(res.corrections.map((c) => c.ruleTag).toList()),
      });

      if (mounted) {
        setState(() {
          _dialogueTurns.add({'role': 'user', 'content': text});
          _dialogueTurns.add({
            'role': 'assistant',
            'content': res.reply,
            'recast': res.recast,
            'praiseFr': res.praiseFr,
            'corrections': res.corrections,
          });
          _sentencesProducedCount += 1;
          _prodCtrl.clear();
          if (nextTurnNumber >= 3 || res.sessionComplete) {
            _dialogueDone = true;
          }
        });
        if (_autoVoiceBlockD) {
          SpeechService.speak(res.reply, rate: _naturalRateForDay(dayNum));
        }
      }
    } catch (_) {
      final isFinal = nextTurnNumber >= 3;
      final usedTarget = mustUse.any((w) => text.toLowerCase().contains(w.toLowerCase()));
      final followUp = isFinal
          ? 'Well done ${widget.settings.userName}! You completed all 3 speaking turns today.'
          : nextTurnNumber == 1
              ? 'Nice! Can you add one detail about why or when using "${mustUse.isNotEmpty ? mustUse.first : "always"}"?'
              : 'Great! Give one real example from your own week or project to conclude.';
      final praiseFr = usedTarget
          ? 'Tour $nextTurnNumber/3 enregistré (hors-ligne) : mot clé bien utilisé.'
          : 'Tour $nextTurnNumber/3 enregistré (hors-ligne). Essaie d’utiliser : ${mustUse.join(", ")}.';

      await db.insert('production_log', {
        'date': todayIso(),
        'source': widget.isSurvivalFloor ? 'survival' : 'session',
        'prompt': (_dialogueTurns.last['content'] as String?) ?? '',
        'userText': text,
        'correctedText': text,
        'ruleTagsJson': '[]',
      });

      if (mounted) {
        setState(() {
          _dialogueTurns.add({'role': 'user', 'content': text});
          _dialogueTurns.add({
            'role': 'assistant',
            'content': followUp,
            'recast': text,
            'praiseFr': praiseFr,
            'corrections': <JarvisCorrection>[],
          });
          _sentencesProducedCount += 1;
          _prodCtrl.clear();
          if (isFinal) _dialogueDone = true;
        });
        if (_autoVoiceBlockD) {
          SpeechService.speak(followUp, rate: _naturalRateForDay(dayNum));
        }
      }
    } finally {
      if (mounted) setState(() => _submittingProd = false);
    }
  }

  Future<void> _advanceBlock(String finishedCode) async {
    _markActive();
    _doneBlocksToday.add(finishedCode);
    await _persistTodayProgressSnapshot();

    // Check if we finished Block D (end of current pedagogical loop)
    if (finishedCode == 'D') {
      if (_isDailyQuotaMet) {
        if (mounted) setState(() => _blockIdx = 4); // Block E
        await _persistActiveState();
        return;
      }
      // Daily target not yet 100% -> load adaptive extra practice cycle seamlessly!
      if (mounted) setState(() => _loadingExtra = true);
      final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;
      final diag = await DatabaseHelper.instance.getLatestDiagnostics();
      _extraCycle += 1;
      final extra = await CurriculumLoader.loadExtraPracticeBatch(
        dayNumber: dayNum,
        cycle: _extraCycle,
        goal: widget.settings.goal,
        weakTags: diag.weakTags,
      );
      final extraWords = List<Map<String, dynamic>>.from(
        (extra['dayWords'] as List<dynamic>? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      if (extraWords.isNotEmpty) {
        await DatabaseHelper.instance.enrollDailyWords(extraWords);
      }
      if (!mounted) return;
      setState(() {
        _dayData = extra;
        _exIdx = 0;
        _exFeedback = null;
        _dialogueInitialized = false;
        _dialogueTurns.clear();
        _dialogueDone = false;
        _loadingExtra = false;
        _blockIdx = 2; // Cycle back to Practice C -> Dialogue D
      });
      await _persistActiveState();
      return;
    }

    if (mounted) {
      setState(() {
        _blockIdx = (_blockIdx + 1).clamp(0, _plannedBlocks.length - 1);
      });
    }
    await _persistActiveState();
  }

  Future<void> _exitCleanlyAndScheduleReminder() async {
    if (_finishing || !_canLeaveCleanly) return;
    _finishing = true;
    await SpeechService.stop();
    await NativeEngagementService.stopScreenPinning();
    await JarvisAlarmService.stopAlarm();

    final db = await DatabaseHelper.instance.database;
    final today = todayIso();
    final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;
    final sessionMins = (_focusSec / 60).ceil().clamp(1, 300);

    await db.insert('sessions', {
      'id': 'sess-${DateTime.now().millisecondsSinceEpoch}',
      'date': today,
      'dayNumber': dayNum,
      'plannedBlocks': _plannedBlocks.join(','),
      'doneBlocks': _doneBlocksToday.join(','),
      'focusMinutes': sessionMins,
      'pauseMinutes': (_pauseSecUsed / 60).floor(),
      'status': 'partial',
      'sentencesProduced': _sentencesProducedCount,
      'newWords': _enrolledWordsCount,
      'cardsReviewed': _dueCards.length,
      'cardsCorrect': _cardsCorrect,
      'errorsCorrected': _errorsLogged,
    });

    final updated = widget.settings.copyWith(
      todayProgressDate: today,
      todayFocusSeconds: _totalTodaySec,
      todayBlocksDone: _doneBlocksToday.toList(),
    );
    await DatabaseHelper.instance.saveSettings(updated);
    await DatabaseHelper.instance.clearActiveSession();
    await JarvisAlarmService.schedulePostPartialExitReminder(updated);

    widget.onCompleted();
  }

  Future<void> _finishSession() async {
    if (_finishing || !_isDailyQuotaMet) return;
    _finishing = true;
    await SpeechService.stop();
    await NativeEngagementService.stopScreenPinning();
    await JarvisAlarmService.showPersistentSessionLockNotification(false);
    await JarvisAlarmService.stopAlarm();
    await JarvisAlarmService.cancelDailyCatchupReminders();

    final dayWords = List<Map<String, dynamic>>.from(
      (_dayData?['dayWords'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map)),
    );
    if (dayWords.isNotEmpty) {
      _enrolledWordsCount = await DatabaseHelper.instance.enrollDailyWords(dayWords);
    }

    final db = await DatabaseHelper.instance.database;
    final today = todayIso();
    final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;

    await db.insert('sessions', {
      'id': 'sess-${DateTime.now().millisecondsSinceEpoch}',
      'date': today,
      'dayNumber': dayNum,
      'plannedBlocks': _plannedBlocks.join(','),
      'doneBlocks': 'A,B,C,D,E',
      'focusMinutes': (_focusSec / 60).ceil().clamp(1, 300),
      'pauseMinutes': (_pauseSecUsed / 60).floor(),
      'status': 'complete',
      'sentencesProduced': _sentencesProducedCount,
      'newWords': _enrolledWordsCount,
      'cardsReviewed': _dueCards.length,
      'cardsCorrect': _cardsCorrect,
      'errorsCorrected': _errorsLogged,
    });

    var updatedSettings = widget.settings.copyWith(
      todayProgressDate: today,
      todayFocusSeconds: _totalTodaySec,
      todayBlocksDone: const ['A', 'B', 'C', 'D', 'E'],
    );
    final canAdvance = widget.settings.lastCompletedCalendarDate != today;

    if (canAdvance) {
      await db.insert(
        'day_progress',
        {
          'day': dayNum,
          'blocksDone': 'A,B,C,D,E',
          'score': 100,
          'completedAt': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (updatedSettings.consolidationDaysLeft > 0) {
        updatedSettings = updatedSettings.copyWith(
          consolidationDaysLeft: (updatedSettings.consolidationDaysLeft - 1).clamp(0, 10),
          lastCompletedCalendarDate: today,
        );
      } else if (dayNum == 30) {
        updatedSettings = updatedSettings.copyWith(
          pendingMilestone: 'J30',
          lastCompletedCalendarDate: today,
        );
      } else if (dayNum == 60) {
        updatedSettings = updatedSettings.copyWith(
          pendingMilestone: 'J60',
          lastCompletedCalendarDate: today,
        );
      } else if (dayNum == 90) {
        updatedSettings = updatedSettings.copyWith(
          pendingMilestone: 'J90',
          lastCompletedCalendarDate: today,
        );
      } else if (dayNum < 90) {
        updatedSettings = updatedSettings.copyWith(
          currentDay: dayNum + 1,
          lastCompletedCalendarDate: today,
          consolidationDaysLeft: _errorsLogged >= 3 ? 1 : updatedSettings.consolidationDaysLeft,
        );
      }
    }
    await DatabaseHelper.instance.saveSettings(updatedSettings);

    if (widget.alarmTriggered) {
      await db.insert('wake_log', {
        'date': today,
        'status': 'honored',
        'completedAt': DateTime.now().toIso8601String(),
        'restarts': _alarmRestarts,
      });
    }

    await DatabaseHelper.instance.clearActiveSession();
    await JarvisAlarmService.scheduleMorningAlarm(updatedSettings, afterToday: true);

    widget.onCompleted();
  }

  Future<void> _openPauseDialog({bool unplanned = false}) async {
    String selectedReason = 'physiological';
    final reasonCtrl = TextEditingController();
    String? err;

    final maxAllowedMap = {
      'emergency': 0,
      'physiological': 5,
      'imposed': 15,
      'lookup': 5,
      'technical': 10,
    };

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(unplanned ? 'Sortie détectée sans pause' : 'Demander une pause'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Pauses utilisées : $_pausesUsed / ${widget.settings.maxPauses} · Budget : ${widget.settings.pauseBudgetMin} min',
                  style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(ctx)),
                ),
                const SizedBox(height: 8),
                for (final r in [
                  ('emergency', 'Urgence / appel important (sans limite)'),
                  ('physiological', 'Besoin physiologique (5 min)'),
                  ('imposed', 'Interruption imposée (15 min + motif)'),
                  ('lookup', 'Chercher un mot / point de cours (5 min)'),
                  ('technical', 'Problème technique (10 min)'),
                ])
                  RadioListTile<String>(
                    value: r.$1,
                    groupValue: selectedReason,
                    title: Text(r.$2, style: const TextStyle(fontSize: 13)),
                    onChanged: (v) => setModalState(() => selectedReason = v!),
                  ),
                if (selectedReason == 'imposed' ||
                    selectedReason == 'lookup' ||
                    selectedReason == 'technical')
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Explique en une phrase précise...',
                    ),
                  ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: TextStyle(color: AppTokens.errorText(ctx), fontSize: 12)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                if (selectedReason == 'imposed' ||
                    selectedReason == 'lookup' ||
                    selectedReason == 'technical') {
                  final ok = await AiService.validatePauseJustification(
                    reason: selectedReason,
                    text: reasonCtrl.text,
                  );
                  if (!ok) {
                    setModalState(() => err = 'Précise ta justification en une phrase claire.');
                    return;
                  }
                }
                final overBudget = selectedReason != 'emergency' &&
                    (_pausesUsed >= widget.settings.maxPauses ||
                        (_pauseSecUsed ~/ 60) >= widget.settings.pauseBudgetMin);

                final db = await DatabaseHelper.instance.database;
                await db.insert('exit_log', {
                  'id': 'exit-${DateTime.now().millisecondsSinceEpoch}',
                  'sessionId': 'active',
                  'date': todayIso(),
                  'time': DateTime.now().toIso8601String(),
                  'durationSec': 0,
                  'reason': selectedReason,
                  'text': reasonCtrl.text.trim(),
                  'declaredBeforeExit': unplanned ? 0 : 1,
                  'overBudget': overBudget ? 1 : 0,
                });

                if (selectedReason != 'emergency') {
                  _pausesUsed += 1;
                }
                final mins = maxAllowedMap[selectedReason] ?? 5;
                _pauseCountdownSec = mins * 60;
                if (ctx.mounted) Navigator.pop(ctx);
                await _persistActiveState();
                if (mounted) setState(() => _phase = unplanned ? 'active' : 'paused');
              },
              child: const Text('Valider'),
            ),
            if (!unplanned)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler'),
              ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
  }

  String _blockLabel(String code) {
    switch (code) {
      case 'A':
        return 'Révision SM-2';
      case 'B':
        return 'Oral & Shadowing';
      case 'C':
        return 'Entraînement';
      case 'D':
        return 'Dialogue Jarvis';
      case 'E':
        return 'Bilan';
      default:
        return code;
    }
  }

  String _exerciseTypeLabel(String type) {
    switch (type) {
      case 'choice':
        return 'Choix ciblé';
      case 'fill':
        return 'À compléter';
      case 'order':
        return 'Ordre des mots';
      case 'listen':
        return 'Compréhension orale';
      case 'read':
        return 'Compréhension écrite';
      case 'dictation':
        return 'Dictée active';
      case 'translate':
        return 'Traduction';
      case 'speak':
        return 'Production orale';
      default:
        return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    if (_phase == 'physical_unlock') {
      final now = DateTime.now();
      final clockStr = '${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: JarvisTag(
                        label: 'ALARME ACTIVE · MODE RÉVEIL',
                        icon: Icons.alarm_on,
                        bg: AppTokens.errorSoftBg(context),
                        fg: AppTokens.errorText(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      clockStr,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                    ),
                    const SizedBox(height: 12),
                    Icon(Icons.directions_walk, size: 48, color: primary),
                    const SizedBox(height: 12),
                    const Text(
                      'Lève-toi pour déverrouiller',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Fais $_movementCount / 15 pas ou mouvements avec le téléphone, OU saisis le code collé sur ton bureau.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTokens.textSecondary(context)),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (_movementCount / 15).clamp(0.0, 1.0),
                        minHeight: 10,
                        backgroundColor: AppTokens.subtleBg(context),
                      ),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _deskCodeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Code bureau (ex. JARVIS-42)',
                        prefixIcon: Icon(Icons.qr_code),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () async {
                        if (_deskCodeCtrl.text.trim().toUpperCase() ==
                            widget.settings.deskUnlockCode.trim().toUpperCase()) {
                          _motionPollTimer?.cancel();
                          await NativeEngagementService.stopMotionDetector();
                          if (!mounted) return;
                          setState(() {
                            _physicalUnlocked = true;
                            _phase = 'micro_wake';
                          });
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Code incorrect. Marche ou vérifie ton code bureau.')),
                          );
                        }
                      },
                      child: const Text('Valider le code bureau'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await JarvisAlarmService.emergencySnooze60Min(widget.settings);
                        widget.onCompleted();
                      },
                      child: const Text('Urgence · Reporter l’alarme de 60 min'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_phase == 'micro_wake') {
      final quickCard = _dueCards.isNotEmpty ? _dueCards.first : null;
      final now = DateTime.now();
      final clockStr = '${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
      final secStr = now.second.toString().padLeft(2, "0");
      final remMin = (_remainingTodaySec / 60).ceil();
      final minExitMin = (_sessionMinSliceSec / 60).ceil();

      return PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: JarvisTag(
                        label: 'ALARME TEACHER JARVIS · CRÉNEAU EN COURS',
                        icon: Icons.notifications_active,
                        bg: AppTokens.errorSoftBg(context),
                        fg: AppTokens.errorText(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          clockStr,
                          style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          secStr,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: AppTokens.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Objectif du jour : ${widget.settings.formattedDailyTarget} · Reste $remMin min · Palier sortie $minExitMin min',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTokens.textSecondary(context)),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '1re action pour couper la sonnerie',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          children: [
                            Text(
                              quickCard?.front ?? 'Yesterday I ___ (go) to the lab.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                            ),
                            if (_microWakeRevealed) ...[
                              const Divider(height: 24),
                              Text(
                                quickCard?.back ?? 'went (Passé irrégulier)',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppTokens.successText(context),
                                ),
                              ),
                            ] else ...[
                              const SizedBox(height: 10),
                              Text(
                                'Trouve la réponse mentalement puis révèle-la pour couper l’alarme.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (!_microWakeRevealed)
                      ElevatedButton.icon(
                        onPressed: () => setState(() => _microWakeRevealed = true),
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Révéler la réponse'),
                      )
                    else ...[
                      ElevatedButton.icon(
                        onPressed: () async {
                          await _onFirstAnswer();
                          if (quickCard != null) {
                            await _gradeSrsCard(quickCard, 4);
                          }
                          if (!mounted) return;
                          setState(() {
                            _phase = widget.settings.engagementMode ? 'contract' : 'active';
                          });
                        },
                        icon: const Icon(Icons.alarm_off),
                        label: const Text('Je sais · Couper le réveil et démarrer'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () async {
                          await _onFirstAnswer();
                          if (quickCard != null) {
                            await _gradeSrsCard(quickCard, 1);
                          }
                          if (!mounted) return;
                          setState(() {
                            _phase = widget.settings.engagementMode ? 'contract' : 'active';
                          });
                        },
                        child: const Text('À revoir · Couper le réveil et démarrer'),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        await JarvisAlarmService.emergencySnooze60Min(widget.settings);
                        widget.onCompleted();
                      },
                      child: const Text('Urgence · Reporter l’alarme de 60 min'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_phase == 'contract') {
      final minExitMin = (_sessionMinSliceSec / 60).ceil();
      final remMin = (_remainingTodaySec / 60).ceil();
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: JarvisAvatar(size: 62, happy: true)),
                  const SizedBox(height: 16),
                  const Text(
                    'Contrat de session',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: JarvisTag(
                      label: 'Reste $remMin min / ${widget.settings.formattedDailyTarget} · Seuil sortie $minExitMin min',
                      bg: AppTokens.primarySoftBg(context),
                      fg: primary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _ContractRule(
                            icon: Icons.lock_clock,
                            text: 'Avant $minExitMin min : aucune sortie libre autorisée.',
                          ),
                          const SizedBox(height: 10),
                          const _ContractRule(
                            icon: Icons.check_circle_outline,
                            text: 'Après ce palier : tu peux sortir librement, et Jarvis te rappelle pour boucler tes 100 % du jour.',
                          ),
                          const SizedBox(height: 10),
                          const _ContractRule(
                            icon: Icons.timer_outlined,
                            text: 'Chrono actif uniquement tant que tu interagis (anti-AFK 90 s).',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _startContract,
                    child: const Text('Je m’engage et je démarre'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_phase == 'unplanned_exit') {
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 54, color: AppTokens.warningText(context)),
                    const SizedBox(height: 12),
                    const Text(
                      'Sortie ou interruption détectée',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Justifie la sortie pour reprendre exactement où tu en étais.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTokens.textSecondary(context)),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () => _openPauseDialog(unplanned: true),
                      child: const Text('Justifier pour reprendre'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_phase == 'paused') {
      final mins = (_pauseCountdownSec ~/ 60).toString().padLeft(2, '0');
      final secs = (_pauseCountdownSec % 60).toString().padLeft(2, '0');
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.pause_circle_filled, size: 54, color: primary),
                    const SizedBox(height: 12),
                    const Text('Pause en cours', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    if (_pauseCountdownSec > 0)
                      Text(
                        '$mins:$secs',
                        style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: primary),
                      ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () => setState(() => _phase = 'active'),
                      child: const Text('Reprendre la session'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final currentBlock = _plannedBlocks[_blockIdx];
    final day = _dayData;
    final dailyPct = (_totalTodaySec / _dailyTargetSec.clamp(1, 999999)).clamp(0.0, 1.0);
    final remAfterMin = (_remainingTodaySec / 60).ceil();
    final secToUnlock = (_sessionMinSliceSec - _focusSec).clamp(0, _sessionMinSliceSec);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canLeaveCleanly && !_isDailyQuotaMet) {
          _showCleanPartialExitSheet();
        } else if (!didPop && !_canLeaveCleanly) {
          final remainingSeconds = (_sessionMinSliceSec - _focusSec).clamp(0, _sessionMinSliceSec);
          final remainingMinutes = (remainingSeconds / 60).ceil();
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text('Sortie verrouillée : encore $remainingMinutes min de séance.')));
        }
      },
      child: Listener(
        onPointerDown: (_) => _markActive(),
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(
              _extraCycle > 0 && currentBlock != 'E'
                  ? 'Cycle +$_extraCycle · ${_blockLabel(currentBlock)}'
                  : 'Bloc $currentBlock · ${_blockLabel(currentBlock)}',
            ),
            actions: [
              if (_canLeaveCleanly && !_isDailyQuotaMet)
                TextButton.icon(
                  onPressed: _showCleanPartialExitSheet,
                  icon: Icon(Icons.exit_to_app, size: 18, color: AppTokens.successText(context)),
                  label: Text(
                    'Sortir',
                    style: TextStyle(
                      color: AppTokens.successText(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else
                TextButton.icon(
                  onPressed: () => _openPauseDialog(unplanned: false),
                  icon: const Icon(Icons.pause_circle_outline, size: 18),
                  label: const Text('Pause'),
                ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(76),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_formatMinSec(_totalTodaySec)} / ${widget.settings.formattedDailyTarget}',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: primary),
                        ),
                        JarvisTag(
                          label: _isDailyQuotaMet
                              ? 'Quota 100 % ✓'
                              : _canLeaveCleanly
                                  ? 'Sortie libre ✓ (reste $remAfterMin min)'
                                  : 'Verrou : ${_formatMinSec(secToUnlock)}',
                          bg: _canLeaveCleanly
                              ? AppTokens.successSoftBg(context)
                              : AppTokens.warningSoftBg(context),
                          fg: _canLeaveCleanly
                              ? AppTokens.successText(context)
                              : AppTokens.warningText(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: dailyPct,
                        minHeight: 6,
                        backgroundColor: AppTokens.subtleBg(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (var i = 0; i < _plannedBlocks.length; i++)
                          Expanded(
                            child: Container(
                              margin: EdgeInsets.only(right: i == _plannedBlocks.length - 1 ? 0 : 6),
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: i < _blockIdx
                                    ? AppTokens.successSoftBg(context)
                                    : i == _blockIdx
                                        ? primary
                                        : AppTokens.subtleBg(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _plannedBlocks[i],
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: i < _blockIdx
                                      ? AppTokens.successText(context)
                                      : i == _blockIdx
                                          ? Theme.of(context).colorScheme.onPrimary
                                          : AppTokens.textSecondary(context),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          body: (day == null || _loadingExtra)
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    if (_afkPaused)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        color: AppTokens.warningSoftBg(context),
                        child: Text(
                          'Chrono en pause (inactif > 90 s) · Touche ou réponds pour relancer le temps.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTokens.warningText(context),
                          ),
                        ),
                      ),
                    if (_isDailyQuotaMet && currentBlock != 'E')
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        color: AppTokens.successSoftBg(context),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Objectif 100 % atteint (${widget.settings.formattedDailyTarget}) !',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppTokens.successText(context),
                                ),
                              ),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(110, 34),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () => setState(() => _blockIdx = 4),
                              child: const Text('Bilan final', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: _buildBlock(currentBlock, day),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _showCleanPartialExitSheet() async {
    final remMin = (_remainingTodaySec / 60).ceil();
    final nextSlot = JarvisAlarmService.nextSlotToday(widget.settings);
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Palier atteint · Sortie autorisée ✓',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTokens.successText(ctx),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tu as validé ${(_focusSec / 60).floor()} min sur cette séance (${(_totalTodaySec / 60).floor()} / ${widget.settings.dailyTargetMinutes} min aujourd’hui).',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 6),
            Text(
              nextSlot != null
                  ? 'Un rappel + l’alarme de ton créneau $nextSlot te relanceront pour terminer les $remMin min restantes.'
                  : 'Un rappel automatique dans ${(widget.settings.reminderDelayMinutes / 60).round()} h (et avant le coucher) te préviendra pour finir les $remMin min restantes.',
              style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(ctx)),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _exitCleanlyAndScheduleReminder();
              },
              child: Text('Sauvegarder et sortir (reste $remMin min)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Continuer maintenant'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBlock(String block, Map<String, dynamic> day) {
    final primary = Theme.of(context).colorScheme.primary;

    if (block == 'A') {
      if (_cardIdx >= _dueCards.length) {
        return Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline, size: 48, color: AppTokens.successText(context)),
                  const SizedBox(height: 12),
                  const Text(
                    'Aucune carte en attente',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () async {
                      await _onFirstAnswer();
                      await _advanceBlock('A');
                    },
                    child: const Text('Révisions terminées · Continuer'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      final c = _dueCards[_cardIdx];
      final isErrorCard = c.type == 'error';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              JarvisTag(
                label: isErrorCard ? 'Erreur suivie' : 'Vocabulaire',
                icon: isErrorCard ? Icons.build_outlined : Icons.menu_book_outlined,
                bg: isErrorCard ? AppTokens.warningSoftBg(context) : AppTokens.primarySoftBg(context),
                fg: isErrorCard ? AppTokens.warningText(context) : primary,
              ),
              Text(
                'Carte ${_cardIdx + 1} / ${_dueCards.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTokens.textSecondary(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () async {
                await _onFirstAnswer();
                setState(() => _cardFlipped = !_cardFlipped);
              },
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey('${c.id}-$_cardFlipped'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton.filledTonal(
                          icon: const Icon(Icons.volume_up),
                          onPressed: () => SpeechService.speak(
                            isErrorCard ? c.back : c.front,
                            rate: widget.settings.speechRate,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          c.front,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                        if (_cardFlipped) ...[
                          const Divider(height: 28),
                          Text(
                            c.back,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 19,
                              color: AppTokens.successText(context),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (c.example.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTokens.subtleBg(context),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                c.example,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppTokens.textSecondary(context),
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                          const SizedBox(height: 16),
                          Text(
                            'Touche la carte pour révéler la réponse',
                            style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_cardFlipped)
            Row(
              children: [
                for (final q in [
                  (q: 1, label: 'Encore', fg: AppTokens.errorText(context), bg: AppTokens.errorSoftBg(context)),
                  (q: 3, label: 'Diff.', fg: AppTokens.warningText(context), bg: AppTokens.warningSoftBg(context)),
                  (q: 4, label: 'Bien', fg: primary, bg: AppTokens.primarySoftBg(context)),
                  (q: 5, label: 'Facile', fg: AppTokens.successText(context), bg: AppTokens.successSoftBg(context)),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: q.bg,
                          foregroundColor: q.fg,
                          side: BorderSide(color: q.fg.withValues(alpha: 0.35)),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                        ),
                        onPressed: () => _gradeSrsCard(c, q.q),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(q.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            Text('${SrsEngine.previewIntervalDays(c, q.q)} j', style: const TextStyle(fontSize: 10)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            )
          else
            ElevatedButton(
              onPressed: () async {
                await _onFirstAnswer();
                setState(() => _cardFlipped = true);
              },
              child: const Text('Voir la réponse'),
            ),
        ],
      );
    }

    if (block == 'B') {
      final model = Map<String, dynamic>.from(day['model'] as Map);
      final dayWords = List<Map<String, dynamic>>.from(
        (day['dayWords'] as List<dynamic>? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final modelText = model['text'] as String;
      return ListView(
        children: [
          JarvisTag(
            label: 'Écoute active & shadowing',
            icon: Icons.record_voice_over_outlined,
            bg: AppTokens.primarySoftBg(context),
            fg: primary,
          ),
          const SizedBox(height: 8),
          Text(day['theme'] as String, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          if ((day['objectives'] as List<dynamic>? ?? const []).isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Objectif : ${(day['objectives'] as List<dynamic>).first}',
                style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context))),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(modelText, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sp in [
                        (rate: 0.78, label: 'Lent 0.8x', icon: Icons.slow_motion_video),
                        (rate: 0.95, label: 'Normal', icon: Icons.volume_up),
                        (rate: 1.08, label: 'Rapide', icon: Icons.speed),
                      ])
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: _shadowRate == sp.rate
                                ? AppTokens.primarySoftBg(context)
                                : null,
                            side: BorderSide(
                              color: _shadowRate == sp.rate ? primary : AppTokens.border(context),
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              _modelListened = true;
                              _shadowRate = sp.rate;
                            });
                            SpeechService.speak(modelText, rate: sp.rate);
                          },
                          icon: Icon(sp.icon, size: 17),
                          label: Text(sp.label),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTokens.subtleBg(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      (model['translationFr'] as String?) ?? '',
                      style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (dayWords.isNotEmpty) ...[
            const SizedBox(height: 14),
            const JarvisSectionHeader(title: 'Blocs oraux du jour'),
            for (final w in dayWords)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    title: Text('${w['chunk']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${w['word']} · ${w['translationFr']}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.volume_up),
                      onPressed: () => SpeechService.speak(
                        w['chunk'] as String,
                        rate: widget.settings.speechRate,
                      ),
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 8),
          if (_shadowTranscript.trim().isNotEmpty) ...[
            Builder(
              builder: (_) {
                final ev = _evaluateSpokenWords(modelText, _shadowTranscript);
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final w in ev.words)
                              Text(
                                w.word,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: w.matched
                                      ? AppTokens.successText(context)
                                      : AppTokens.errorText(context),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Mots repérés dans la transcription : ${ev.score}% · Entendu : "$_shadowTranscript"',
                          style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
          ElevatedButton.icon(
            onPressed: () async {
              if (_shadowListening) {
                await SpeechService.stopListening();
                if (mounted) setState(() => _shadowListening = false);
              } else {
                setState(() => _shadowListening = true);
                final started = await SpeechService.startListening(
                  onResult: (t) {
                    if (!mounted) return;
                    final attempts = _shadowAttempts + 1;
                    final ev = _evaluateSpokenWords(modelText, t);
                    setState(() {
                      _shadowTranscript = t;
                      _shadowAttempts = attempts;
                      _shadowListening = false;
                      if (ev.score >= 65 || (attempts >= 2 && ev.score >= 40)) {
                        _shadowConfirmed = true;
                      }
                    });
                  },
                  onStopped: () {
                    if (mounted && _shadowListening) setState(() => _shadowListening = false);
                  },
                );
                if (!started && mounted) {
                  setState(() => _shadowListening = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Micro indisponible. Utilise le bouton de validation manuelle ci-dessous.'),
                    ),
                  );
                }
              }
            },
            icon: Icon(_shadowListening ? Icons.mic_off : Icons.mic),
            label: Text(_shadowListening ? 'Écoute en cours… Appuyer pour stopper' : 'Répéter le modèle au micro'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _modelListened ? () => setState(() => _shadowConfirmed = true) : null,
            icon: Icon(_shadowConfirmed ? Icons.check_circle : Icons.record_voice_over),
            label: Text(_shadowConfirmed
                ? 'Répétition à voix haute validée'
                : 'Micro indisponible ? J’ai répété 2 fois à voix haute'),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _shadowConfirmed
                ? () async {
                    await _onFirstAnswer();
                    await _advanceBlock('B');
                  }
                : null,
            child: const Text('Passer à la pratique'),
          ),
        ],
      );
    }

    if (block == 'C') {
      final exercises = day['exercises'] as List<dynamic>;
      if (_exIdx >= exercises.length) {
        return Center(
          child: ElevatedButton(
            onPressed: () => _advanceBlock('C'),
            child: const Text('Pratique terminée · Passer au dialogue'),
          ),
        );
      }
      final ex = Map<String, dynamic>.from(exercises[_exIdx] as Map);
      final type = ex['type'] as String;
      final exId = (ex['id'] as String?) ?? 'ex-$_exIdx';
      final audioRate = (ex['audioRate'] as num?)?.toDouble();
      final timeLimitSec = ex['timeLimitSec'] as int?;
      if (timeLimitSec != null && _reflexStartedExId != exId) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _reflexStartedExId != exId) {
            setState(() {
              _reflexStartedExId = exId;
              _reflexRemainingSec = timeLimitSec;
              _reflexElapsedSec = 0;
            });
          }
        });
      }
      final opts = List<String>.from((ex['options'] as List<dynamic>?) ?? const []);
      final orderWordsPool = List<String>.from((ex['words'] as List<dynamic>?) ?? const []);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      JarvisTag(
                        label: _exerciseTypeLabel(type),
                        bg: AppTokens.primarySoftBg(context),
                        fg: primary,
                      ),
                      Text(
                        'Exercice ${_exIdx + 1} / ${exercises.length}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTokens.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ((_exIdx + 1) / exercises.length).clamp(0.0, 1.0),
                      minHeight: 5,
                      backgroundColor: AppTokens.subtleBg(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    (ex['promptFr'] as String?) ?? '',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTokens.textSecondary(context),
                    ),
                  ),
                  if (timeLimitSec != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: (_reflexRemainingSec ?? timeLimitSec) == 0
                            ? AppTokens.warningSoftBg(context)
                            : AppTokens.primarySoftBg(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              (_reflexRemainingSec ?? timeLimitSec) == 0
                                  ? 'Temps cible écoulé — parle pour valider !'
                                  : 'Sprint Réflexe (< ${timeLimitSec}s)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: (_reflexRemainingSec ?? timeLimitSec) == 0
                                    ? AppTokens.warningText(context)
                                    : primary,
                              ),
                            ),
                          ),
                          Text(
                            '${_reflexRemainingSec ?? timeLimitSec}s',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: (_reflexRemainingSec ?? timeLimitSec) == 0
                                  ? AppTokens.warningText(context)
                                  : primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (ex['audioText'] != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() => _fastListened = true);
                              SpeechService.speak(
                                ex['audioText'] as String,
                                rate: audioRate ?? widget.settings.speechRate,
                              );
                            },
                            icon: const Icon(Icons.volume_up),
                            label: Text(
                              audioRate != null && audioRate > 1.0
                                  ? 'Débit naturel (${audioRate}x)'
                                  : 'Écouter',
                            ),
                          ),
                          if (audioRate == null || audioRate <= 1.0 || _fastListened)
                            OutlinedButton.icon(
                              onPressed: () => SpeechService.speak(ex['audioText'] as String, rate: 0.78),
                              icon: const Icon(Icons.hearing),
                              label: const Text('Lent'),
                            ),
                        ],
                      ),
                    ),
                  if (type == 'read' && ex['readingText'] != null)
                    Card(
                      color: AppTokens.subtleBg(context),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(ex['readingText'] as String,
                            style: const TextStyle(fontSize: 16, height: 1.45)),
                      ),
                    ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        ex['q'] as String,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (type == 'choice' || type == 'listen' || type == 'read')
                    for (final o in opts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            backgroundColor: _selectedOpt == o
                                ? AppTokens.primarySoftBg(context)
                                : AppTokens.cardBg(context),
                            side: BorderSide(
                              color: _selectedOpt == o ? primary : AppTokens.border(context),
                              width: _selectedOpt == o ? 2 : 1,
                            ),
                          ),
                          onPressed: _exFeedback == null ? () => setState(() => _selectedOpt = o) : null,
                          child: Text(
                            o,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: _selectedOpt == o ? FontWeight.bold : FontWeight.w500,
                              color: AppTokens.textPrimary(context),
                            ),
                          ),
                        ),
                      ),
                  if (type == 'fill' || type == 'dictation' || type == 'translate')
                    TextField(
                      controller: _textAnsCtrl,
                      enabled: _exFeedback == null,
                      decoration: InputDecoration(
                        hintText: type == 'dictation'
                            ? 'Écris mot pour mot ce que tu entends...'
                            : 'Tape ta réponse en anglais...',
                      ),
                    ),
                  if (type == 'order') ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTokens.subtleBg(context),
                        border: Border.all(color: AppTokens.border(context)),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: _orderedWords.isEmpty
                          ? Text(
                              'Touche les mots dans l’ordre ci-dessous',
                              style: TextStyle(fontSize: 14, color: AppTokens.textSecondary(context)),
                            )
                          : Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (var pos = 0; pos < _orderedWords.length; pos++)
                                  InputChip(
                                    label: Text(_orderedWords[pos]),
                                    onDeleted: _exFeedback == null
                                        ? () => setState(() {
                                              _orderedWordIndices.removeAt(pos);
                                              _orderedWords = [
                                                for (final idx in _orderedWordIndices) orderWordsPool[idx],
                                              ];
                                            })
                                        : null,
                                  ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in orderWordsPool.asMap().entries)
                          ActionChip(
                            label: Text(entry.value),
                            onPressed: _exFeedback == null && !_orderedWordIndices.contains(entry.key)
                                ? () => setState(() {
                                      _orderedWordIndices = [..._orderedWordIndices, entry.key];
                                      _orderedWords = [
                                        for (final idx in _orderedWordIndices) orderWordsPool[idx],
                                      ];
                                    })
                                : null,
                          ),
                        if (_orderedWords.isNotEmpty && _exFeedback == null)
                          ActionChip(
                            label: const Text('Tout effacer'),
                            onPressed: () => setState(() {
                              _orderedWordIndices = [];
                              _orderedWords = [];
                            }),
                          ),
                      ],
                    ),
                  ],
                  if (type == 'speak') ...[
                    OutlinedButton.icon(
                      onPressed: () => SpeechService.speak(
                        ex['q'] as String,
                        rate: audioRate ?? 0.9,
                      ),
                      icon: const Icon(Icons.volume_up),
                      label: Text(
                        audioRate != null && audioRate > 1.0
                            ? 'Écouter (${audioRate}x)'
                            : 'Écouter d’abord',
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: () async {
                        if (_listeningSpeech) {
                          await SpeechService.stopListening();
                          if (mounted) setState(() => _listeningSpeech = false);
                        } else {
                          setState(() => _listeningSpeech = true);
                          final started = await SpeechService.startListening(
                            onResult: (t) {
                              if (!mounted) return;
                              setState(() {
                                _spokenTranscript = t;
                                _listeningSpeech = false;
                              });
                            },
                            onStopped: () {
                              if (mounted && _listeningSpeech) setState(() => _listeningSpeech = false);
                            },
                          );
                          if (!started && mounted) {
                            setState(() => _listeningSpeech = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Micro indisponible : prononce à voix haute puis valide.')),
                            );
                          }
                        }
                      },
                      icon: Icon(_listeningSpeech ? Icons.mic_off : Icons.mic),
                      label: Text(_listeningSpeech ? 'Arrêter l’écoute' : 'Parler dans le micro'),
                    ),
                    if (_spokenTranscript.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Builder(
                          builder: (_) {
                            final spEval = _evaluateSpokenWords((ex['answer'] as String?) ?? '', _spokenTranscript);
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        for (final w in spEval.words)
                                          Text(
                                            w.word,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: w.matched
                                                  ? AppTokens.successText(context)
                                                  : AppTokens.errorText(context),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Précision : ${spEval.score}% · Entendu : "$_spokenTranscript"',
                                      style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                  if (_exFeedback != null) ...[
                    Container(
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _exCorrect
                            ? AppTokens.successSoftBg(context)
                            : AppTokens.errorSoftBg(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _exCorrect
                              ? AppTokens.successText(context).withValues(alpha: 0.35)
                              : AppTokens.errorText(context).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _exFeedback!,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _exCorrect
                              ? AppTokens.successText(context)
                              : AppTokens.errorText(context),
                        ),
                      ),
                    ),
                    if (!_exCorrect) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _retryCtrl,
                        onChanged: (v) => setState(() => _retryInputText = v),
                        decoration: InputDecoration(
                          labelText: 'Recopie la bonne réponse : ${(ex['answer'] as String?) ?? ''}',
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: (_exFeedback != null &&
                    !_exCorrect &&
                    _normalize(_retryInputText) != _normalize((ex['answer'] as String?) ?? ''))
                ? null
                : () async {
                    if (_exFeedback == null) {
                      if (_listeningSpeech) {
                        await SpeechService.stopListening();
                        if (mounted) setState(() => _listeningSpeech = false);
                      }
                      await _checkExercise(ex);
                    } else {
                      _nextExercise(exercises);
                    }
                  },
            child: Text(_exFeedback == null ? 'Vérifier' : 'Continuer'),
          ),
        ],
      );
    }

    if (block == 'D') {
      _ensureDialogueInitialized(day);
      final prod = Map<String, dynamic>.from(day['production'] as Map);
      final mustUse = List<String>.from((prod['mustUseWords'] as List<dynamic>?) ?? const []);
      final targetRuleTag = (prod['targetRuleTag'] as String?) ?? (day['targetRuleTag'] as String?);
      final userTurns = _dialogueTurns.where((t) => t['role'] == 'user').length;
      final dayNum = widget.resumeState?.dayNumber ?? widget.settings.currentDay;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const JarvisAvatar(size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dialogue guidé · ${userTurns.clamp(0, 3)} / 3 tours',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: primary,
                      ),
                    ),
                    Text(
                      (day['theme'] as String?) ?? '',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(_autoVoiceBlockD ? Icons.volume_up : Icons.volume_off),
                onPressed: () => setState(() => _autoVoiceBlockD = !_autoVoiceBlockD),
                tooltip: 'Voix auto Jarvis',
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (userTurns / 3).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppTokens.subtleBg(context),
            ),
          ),
          if (mustUse.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final w in mustUse)
                  JarvisTag(
                    label: w,
                    bg: AppTokens.primarySoftBg(context),
                    fg: primary,
                  ),
              ],
            ),
          ],
          if (targetRuleTag != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTokens.subtleBg(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('Pour commencer : ${_sentenceStarter(targetRuleTag)}',
                  style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context))),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: _dialogueTurns.length + (_submittingProd ? 1 : 0),
              itemBuilder: (_, idx) {
                if (_submittingProd && idx == _dialogueTurns.length) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTokens.subtleBg(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTokens.border(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Jarvis rédige sa réponse…',
                            style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final t = _dialogueTurns[idx];
                final isUser = t['role'] == 'user';
                final corrections = (t['corrections'] as List<dynamic>?)?.cast<JarvisCorrection>() ?? const [];
                final praiseFr = t['praiseFr'] as String?;
                final recast = t['recast'] as String?;
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
                    decoration: BoxDecoration(
                      color: isUser ? primary : AppTokens.cardBg(context),
                      borderRadius: BorderRadius.circular(14),
                      border: isUser ? null : Border.all(color: AppTokens.border(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t['content'] as String,
                          style: TextStyle(
                            color: isUser
                                ? Theme.of(context).colorScheme.onPrimary
                                : AppTokens.textPrimary(context),
                            fontSize: 14,
                          ),
                        ),
                        if (!isUser)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 28),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => SpeechService.speak(
                              t['content'] as String,
                              rate: _naturalRateForDay(dayNum),
                            ),
                            icon: const Icon(Icons.volume_up, size: 16),
                            label: const Text('Réécouter', style: TextStyle(fontSize: 12)),
                          ),
                        if (praiseFr != null && praiseFr.isNotEmpty) ...[
                          const Divider(height: 12),
                          Text(
                            praiseFr,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTokens.successText(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (recast != null && recast.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'Naturel : $recast',
                              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                            ),
                          ),
                        for (final c in corrections) JarvisCorrectionCard(correction: c),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (!_dialogueDone) ...[
            TextField(
              controller: _prodCtrl,
              enabled: !_submittingProd,
              maxLines: 2,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _submitDialogueTurn(day),
              decoration: InputDecoration(
                hintText: 'Tour ${userTurns + 1}/3 · Réponds à Jarvis en anglais...',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _submittingProd
                      ? null
                      : () async {
                          if (_prodSpeechListening) {
                            await SpeechService.stopListening();
                            if (mounted) setState(() => _prodSpeechListening = false);
                          } else {
                            setState(() => _prodSpeechListening = true);
                            final started = await SpeechService.startListening(
                              onResult: (tr) {
                                if (!mounted) return;
                                setState(() {
                                  _prodCtrl.text = _prodCtrl.text.isEmpty ? tr : '${_prodCtrl.text} $tr';
                                  _prodSpeechListening = false;
                                });
                              },
                              onStopped: () {
                                if (mounted && _prodSpeechListening) {
                                  setState(() => _prodSpeechListening = false);
                                }
                              },
                            );
                            if (!started && mounted) {
                              setState(() => _prodSpeechListening = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Micro indisponible ou permission refusée.')),
                              );
                            }
                          }
                        },
                  icon: Icon(_prodSpeechListening ? Icons.mic_off : Icons.mic),
                  label: Text(_prodSpeechListening ? 'Stop' : 'Micro'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submittingProd ? null : () => _submitDialogueTurn(day),
                    child: Text(_submittingProd ? 'Jarvis répond...' : 'Envoyer (${userTurns + 1}/3)'),
                  ),
                ),
              ],
            ),
          ] else
            ElevatedButton(
              onPressed: () => _advanceBlock('D'),
              child: Text(
                _isDailyQuotaMet
                    ? '3/3 tours validés · Voir le bilan du jour'
                    : '3/3 tours validés · Poursuivre (${(_remainingTodaySec / 60).ceil()} min restantes)',
              ),
            ),
        ],
      );
    }

    // Block E Summary
    final focusMin = (_focusSec / 60).ceil().clamp(1, 300);
    final totalTodayMin = (_totalTodaySec / 60).ceil().clamp(1, 300);
    final accuracyPct = _dueCards.isEmpty ? 100 : ((_cardsCorrect / _dueCards.length) * 100).round();

    return Center(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    const JarvisAvatar(size: 64, happy: true),
                    const SizedBox(height: 12),
                    const Text(
                      'Objectif quotidien 100 % ✓',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tu as bouclé tes $totalTodayMin min sur ${widget.settings.formattedDailyTarget}. La journée est validée !',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryStatTile(
                            label: 'Total jour',
                            value: '$totalTodayMin / ${widget.settings.dailyTargetMinutes} m',
                            icon: Icons.timer_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryStatTile(
                            label: 'Cette séance',
                            value: '$focusMin min',
                            icon: Icons.bolt_outlined,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryStatTile(
                            label: 'Précision SM-2',
                            value: '$accuracyPct%',
                            icon: Icons.verified_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryStatTile(
                            label: 'Erreurs suivies',
                            value: '$_errorsLogged',
                            icon: Icons.track_changes_outlined,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _isDailyQuotaMet ? _finishSession : null,
              child: const Text('Valider le jour et terminer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractRule extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ContractRule({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    );
  }
}

class _SummaryStatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _SummaryStatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTokens.subtleBg(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          Text(label, style: TextStyle(fontSize: 11, color: AppTokens.textSecondary(context))),
        ],
      ),
    );
  }
}
