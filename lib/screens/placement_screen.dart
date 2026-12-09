import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/curriculum_loader.dart';
import '../data/database_helper.dart';
import '../engine/level_test_engine.dart';
import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/alarm_service.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class PlacementScreen extends StatefulWidget {
  final AppSettings settings;
  final String mode; // placement | J30 | J60 | J90
  final VoidCallback onCompleted;
  final VoidCallback? onCancel;

  const PlacementScreen({
    super.key,
    required this.settings,
    this.mode = 'placement',
    required this.onCompleted,
    this.onCancel,
  });

  @override
  State<PlacementScreen> createState() => _PlacementScreenState();
}

class _PlacementScreenState extends State<PlacementScreen> {
  final LevelTestEngine _engine = LevelTestEngine();
  List<PlacementQuestion> _bank = [];
  late String _step; // welcome | goal | commitment | adaptive | speaking | writing | result
  late String _goal;
  late int _dailyTargetMinutes;
  late List<String> _scheduledTimes;
  late int _minExitPct;
  late bool _alarmEnabled;
  String? _selectedOpt;
  int _speakingScore = 65;
  String _speakingTranscript = '';
  bool _listeningSpeech = false;
  final _writingCtrl = TextEditingController();
  late final TextEditingController _nameCtrl;
  bool _submitting = false;
  String? _error;
  String _finalLevel = 'A2';
  String _feedbackFr = '';
  Map<String, int> _skillProfile = {};
  List<String> _weakTags = [];
  int _seededCardsCount = 0;
  bool _consolidationTriggered = false;

  @override
  void initState() {
    super.initState();
    _goal = widget.settings.goal;
    _dailyTargetMinutes = widget.settings.dailyTargetMinutes;
    _scheduledTimes = List<String>.from(widget.settings.scheduledTimes);
    _minExitPct = widget.settings.minExitPct;
    _alarmEnabled = widget.settings.alarmEnabled;
    _step = widget.mode == 'placement' ? 'welcome' : 'adaptive';
    _nameCtrl = TextEditingController(
      text: widget.settings.userName == 'Apprenant' ? '' : widget.settings.userName,
    );
    _initData();
  }

  @override
  void dispose() {
    SpeechService.stopListening();
    _writingCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    final questions = await CurriculumLoader.loadPlacementQuestions();
    if (widget.mode == 'placement') {
      final rawDraft = await DatabaseHelper.instance.getPlacementDraft();
      if (rawDraft != null) {
        try {
          final d = jsonDecode(rawDraft) as Map<String, dynamic>;
          final savedStep = d['step'] as String?;
          if (savedStep != null && savedStep != 'result') {
            _step = savedStep;
            _goal = (d['goal'] as String?) ?? _goal;
            _dailyTargetMinutes = (d['dailyTargetMinutes'] as int?) ?? _dailyTargetMinutes;
            if (d['scheduledTimes'] is List) {
              final list = List<String>.from(d['scheduledTimes'] as List);
              if (list.isNotEmpty) _scheduledTimes = list;
            }
            _minExitPct = (d['minExitPct'] as int?) ?? _minExitPct;
            _alarmEnabled = (d['alarmEnabled'] as bool?) ?? _alarmEnabled;
            _speakingScore = (d['speakingScore'] as int?) ?? 65;
            _speakingTranscript = (d['speakingTranscript'] as String?) ?? '';
            _writingCtrl.text = (d['writingText'] as String?) ?? '';
            if (d['engine'] is Map) {
              _engine.restoreFromJson(Map<String, dynamic>.from(d['engine'] as Map));
            }
          }
        } catch (_) {}
      }
    }
    if (mounted) setState(() => _bank = questions);
  }

  Future<void> _persistDraft() async {
    if (widget.mode != 'placement' || _step == 'result') return;
    await DatabaseHelper.instance.savePlacementDraft(jsonEncode({
      'step': _step,
      'goal': _goal,
      'dailyTargetMinutes': _dailyTargetMinutes,
      'scheduledTimes': _scheduledTimes,
      'minExitPct': _minExitPct,
      'alarmEnabled': _alarmEnabled,
      'speakingScore': _speakingScore,
      'speakingTranscript': _speakingTranscript,
      'writingText': _writingCtrl.text,
      'engine': _engine.toJson(),
    }));
  }

  String _formatDuration(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '$m min';
    if (m == 0) return '${h}h';
    return '${h}h${m.toString().padLeft(2, "0")}';
  }

  Future<void> _addScheduleSlot() async {
    if (_scheduledTimes.length >= 4) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
    );
    if (picked == null) return;
    final label = '${picked.hour.toString().padLeft(2, "0")}:${picked.minute.toString().padLeft(2, "0")}';
    if (!_scheduledTimes.contains(label)) {
      setState(() {
        _scheduledTimes = [..._scheduledTimes, label]..sort();
      });
      _persistDraft();
    }
  }

  String _speakingPromptSentence() {
    final base = _engine.computeBaseLevel();
    if (base == 'A1') return 'Every morning I open my laptop and check the battery.';
    if (base == 'B1' || base == 'B1+') {
      return 'Although the signal dropped yesterday, I suggest testing the gateway indoors.';
    }
    return 'Yesterday I went to the lab and tested a new sensor.';
  }

  int _scoreSpoken(String target, String spoken) {
    List<String> words(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 2)
        .toList();
    final tWords = words(target).toSet();
    final sWords = words(spoken).toSet();
    if (tWords.isEmpty) return 65;
    final hits = tWords.where(sWords.contains).length;
    return ((hits / tWords.length) * 100).round().clamp(35, 95);
  }

  Future<void> _submitWriting() async {
    if (_writingCtrl.text.trim().length < 8) {
      setState(() => _error = 'Écris au moins deux courtes phrases en anglais.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    final base = _engine.computeBaseLevel();
    int skillPct(String s) {
      final list = _engine.answers.where((a) => a.skill == s).toList();
      if (list.isEmpty) return 60;
      return ((list.where((a) => a.correct).length / list.length) * 100).round();
    }

    try {
      String feedbackFr;
      double levelShift;
      int acc;
      int vocab;
      int clarity;
      List<JarvisCorrection> corrections;

      final cleanName = _nameCtrl.text.trim().isEmpty
          ? (widget.settings.userName.isEmpty ? 'Apprenant' : widget.settings.userName)
          : _nameCtrl.text.trim();
      try {
        final eval = await AiService.evaluatePlacement(
          writing: _writingCtrl.text.trim(),
          adaptiveLevel: base,
          goal: _goal,
          userName: cleanName,
        );
        feedbackFr = eval.feedbackFr;
        levelShift = eval.levelShift;
        acc = eval.scoreAccuracy;
        vocab = eval.scoreVocab;
        clarity = eval.scoreClarity;
        corrections = eval.corrections;
      } catch (_) {
        // Offline / missing API key fallback: never block entry into the 90-day program
        final local = LevelTestEngine.evaluateWritingLocally(_writingCtrl.text.trim(), base);
        feedbackFr = local.feedbackFr;
        levelShift = local.levelShift;
        acc = local.scoreAccuracy;
        vocab = local.scoreVocab;
        clarity = local.scoreClarity;
        corrections = local.corrections;
      }

      final finalLvl = LevelTestEngine.applyShift(base, levelShift);
      final entry = LevelTestEngine.entryDayForLevel(finalLvl);
      final writingAvg = ((acc + vocab + clarity) / 3).round();
      final profile = {
        'grammar': skillPct('grammar'),
        'vocab': skillPct('vocab'),
        'listening': skillPct('listening'),
        'speaking': _speakingScore,
        'writing': writingAvg,
      };
      final tagCounts = <String, int>{};
      for (final a in _engine.answers.where((a) => !a.correct)) {
        tagCounts[a.ruleTag] = (tagCounts[a.ruleTag] ?? 0) + 1;
      }
      if (_speakingScore < 55) {
        tagCounts['pronunciation'] = (tagCounts['pronunciation'] ?? 0) + 1;
      }
      for (final c in corrections) {
        tagCounts[c.ruleTag] = (tagCounts[c.ruleTag] ?? 0) + 1;
      }
      final sortedTags = tagCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final weakTags = sortedTags.take(6).map((e) => e.key).toList();

      final db = await DatabaseHelper.instance.database;
      await db.insert('level_tests', {
        'date': todayIso(),
        'kind': widget.mode,
        'answersJson': jsonEncode(_engine.answers.map((a) => a.questionId).toList()),
        'scorePerLevelJson': '{}',
        'skillProfileJson': jsonEncode(profile),
        'estimatedLevel': finalLvl,
        'weakTagsJson': jsonEncode(weakTags),
        'writingText': _writingCtrl.text.trim(),
        'writingFeedbackFr': feedbackFr,
      });

      final qById = {for (final q in _bank) q.id: q};
      final missedQuestions = _engine.answers
          .where((a) => !a.correct)
          .map((a) => qById[a.questionId])
          .whereType<PlacementQuestion>()
          .toList();

      var seededCount = await DatabaseHelper.instance.seedWeakTagCards(
        weakTags,
        missedQuestions: missedQuestions,
      );
      for (final c in corrections) {
        await DatabaseHelper.instance.addErrorAndCard(
          wrong: c.wrong,
          right: c.right,
          ruleTag: c.ruleTag,
          ruleFr: c.ruleFr,
          topic: widget.mode,
        );
        seededCount += 1;
      }

      final milestoneAvg = ((profile['grammar']! +
                  profile['vocab']! +
                  profile['listening']! +
                  profile['speaking']! +
                  profile['writing']!) /
              5)
          .round();
      final isMilestone = widget.mode == 'J30' || widget.mode == 'J60' || widget.mode == 'J90';
      final triggerConsolidation = isMilestone && widget.mode != 'J90' && milestoneAvg < 65;

      var next = widget.settings.copyWith(
        userName: cleanName,
        goal: _goal,
        currentLevel: finalLvl,
        placementDone: true,
        clearPendingMilestone: true,
      );
      if (widget.mode == 'placement') {
        next = next.copyWith(
          entryPoint: entry,
          currentDay: entry,
          startDate: todayIso(),
          consolidationDaysLeft: 0,
          dailyTargetMinutes: _dailyTargetMinutes,
          scheduledTimes: _scheduledTimes,
          minExitPct: _minExitPct,
          alarmEnabled: _alarmEnabled,
          todayProgressDate: todayIso(),
        );
        await DatabaseHelper.instance.clearPlacementDraft();
      } else if (widget.mode == 'J30' && widget.settings.currentDay == 30) {
        next = next.copyWith(
          currentDay: 31,
          consolidationDaysLeft: triggerConsolidation ? 2 : 0,
        );
      } else if (widget.mode == 'J60' && widget.settings.currentDay == 60) {
        next = next.copyWith(
          currentDay: 61,
          consolidationDaysLeft: triggerConsolidation ? 2 : 0,
        );
      } else if (widget.mode == 'J90') {
        next = next.copyWith(currentDay: 90, consolidationDaysLeft: 0);
      }
      await DatabaseHelper.instance.saveSettings(next);
      await JarvisAlarmService.scheduleMorningAlarm(next);

      if (mounted) {
        setState(() {
          _finalLevel = finalLvl;
          _feedbackFr = feedbackFr;
          _skillProfile = profile;
          _weakTags = weakTags;
          _seededCardsCount = seededCount;
          _consolidationTriggered = triggerConsolidation;
          _step = 'result';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _skillLabelFr(String key) {
    switch (key) {
      case 'grammar':
        return 'Grammaire';
      case 'vocab':
        return 'Vocabulaire';
      case 'listening':
        return 'Écoute';
      case 'speaking':
        return 'Expression orale';
      case 'writing':
        return 'Expression écrite';
      default:
        return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentQ = _bank.isEmpty ? null : _engine.pickNextQuestion(_bank);
    final primary = Theme.of(context).colorScheme.primary;

    if (_step == 'adaptive' && _bank.isNotEmpty && currentQ == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step == 'adaptive') {
          setState(() => _step = 'speaking');
          _persistDraft();
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mode == 'placement' ? 'Test de placement' : 'Bilan niveau ${widget.mode}'),
        leading: widget.onCancel != null && _step != 'result'
            ? IconButton(icon: const Icon(Icons.close), onPressed: widget.onCancel)
            : null,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _step == 'welcome'
            ? Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: JarvisAvatar(size: 68, happy: true)),
                      const SizedBox(height: 16),
                      const Text(
                        'Bienvenue sur Teacher JARVIS',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'En quelques minutes, Jarvis calibre ton point de départ exact pour bâtir tes 90 jours sans décision à prendre.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: AppTokens.textSecondary(context)),
                      ),
                      const SizedBox(height: 18),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: const [
                              _WelcomeStepItem(
                                number: '01',
                                title: 'Questions adaptatives',
                                sub: 'Grammaire, vocabulaire & compréhension orale',
                              ),
                              SizedBox(height: 10),
                              _WelcomeStepItem(
                                number: '02',
                                title: 'Vérification orale rapide',
                                sub: 'Lecture d’une phrase au micro (ou hors-ligne)',
                              ),
                              SizedBox(height: 10),
                              _WelcomeStepItem(
                                number: '03',
                                title: 'Production écrite courte',
                                sub: '2 à 3 phrases analysées pour cibler tes faiblesses',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ton prénom',
                          hintText: 'Ex. Samira, Karim, Abdoul...',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton(
                        onPressed: () {
                          setState(() => _step = 'goal');
                          _persistDraft();
                        },
                        child: const Text('Commencer l’évaluation'),
                      ),
                    ],
                  ),
                ),
              )
            : _step == 'goal'
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ListView(
                          children: [
                            const Text(
                              'Ton objectif principal',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Le vocabulaire quotidien et les mises en situation s’adaptent automatiquement.',
                              style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                            ),
                            const SizedBox(height: 16),
                            for (final g in [
                              (
                                id: 'both',
                                title: 'Les deux (général + télécoms & IoT)',
                                sub: 'Conversation fluide + termes techniques réseau & capteurs',
                                icon: Icons.hub_outlined,
                              ),
                              (
                                id: 'telecom',
                                title: 'Anglais technique & télécoms',
                                sub: 'Priorité réseaux, firmware, labo et documentation',
                                icon: Icons.memory_outlined,
                              ),
                              (
                                id: 'general',
                                title: 'Anglais général',
                                sub: 'Vie quotidienne, travail, voyages et échanges naturels',
                                icon: Icons.public_outlined,
                              ),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    setState(() => _goal = g.id);
                                    _persistDraft();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: _goal == g.id
                                          ? AppTokens.primarySoftBg(context)
                                          : AppTokens.cardBg(context),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: _goal == g.id ? primary : AppTokens.border(context),
                                        width: _goal == g.id ? 2 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          g.icon,
                                          color: _goal == g.id ? primary : AppTokens.textSecondary(context),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                g.title,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                g.sub,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: AppTokens.textSecondary(context),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (_goal == g.id)
                                          Icon(Icons.check_circle, color: primary),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () {
                          setState(() => _step = 'commitment');
                          _persistDraft();
                        },
                        child: const Text('Choisir mon temps quotidien'),
                      ),
                    ],
                  )
                : _step == 'commitment'
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: ListView(
                              children: [
                                const Text(
                                  'Ton engagement quotidien',
                                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Fixe ta durée par jour et tes heures de session. Tu dois boucler 100 % du quota chaque jour.',
                                  style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Durée fixe par jour',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final mins in [30, 45, 60, 90, 120, 150, 180])
                                      ChoiceChip(
                                        label: Text(_formatDuration(mins)),
                                        selected: _dailyTargetMinutes == mins,
                                        onSelected: (_) {
                                          setState(() => _dailyTargetMinutes = mins);
                                          _persistDraft();
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Tes heures de session',
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                    ),
                                    if (_scheduledTimes.length < 4)
                                      TextButton.icon(
                                        onPressed: _addScheduleSlot,
                                        icon: const Icon(Icons.add_alarm, size: 18),
                                        label: const Text('Ajouter'),
                                      ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final t in _scheduledTimes)
                                      InputChip(
                                        avatar: const Icon(Icons.schedule, size: 16),
                                        label: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
                                        onDeleted: _scheduledTimes.length > 1
                                            ? () {
                                                setState(() {
                                                  _scheduledTimes = _scheduledTimes.where((x) => x != t).toList();
                                                });
                                                _persistDraft();
                                              }
                                            : null,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Card(
                                  child: SwitchListTile(
                                    title: const Text('Alarmes automatiques à ces heures'),
                                    subtitle: const Text('Sonne jusqu’au démarrage réel de ta session'),
                                    value: _alarmEnabled,
                                    onChanged: (v) async {
                                      if (v) await JarvisAlarmService.requestAllPermissions();
                                      setState(() => _alarmEnabled = v);
                                      _persistDraft();
                                    },
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Card(
                                  color: AppTokens.primarySoftBg(context),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(Icons.shield_outlined, color: primary, size: 20),
                                            const SizedBox(width: 8),
                                            const Text(
                                              'Règle équilibrée de sortie',
                                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'À l’heure prévue : aucune sortie libre avant $_minExitPct% (${((_dailyTargetMinutes * _minExitPct) / 100).round().clamp(5, _dailyTargetMinutes)} min). Une fois ce seuil atteint, tu peux sortir librement et Jarvis te rappelle plus tard pour finir tes ${_formatDuration(_dailyTargetMinutes)}.',
                                          style: TextStyle(fontSize: 12, color: AppTokens.textPrimary(context)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () {
                              setState(() => _step = 'adaptive');
                              _persistDraft();
                            },
                            child: const Text('Passer aux questions'),
                          ),
                        ],
                      )
                    : _step == 'adaptive' && currentQ != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              JarvisTag(
                                label: 'Question ${_engine.answers.length + 1}',
                                bg: AppTokens.primarySoftBg(context),
                                fg: primary,
                              ),
                              const SizedBox(width: 8),
                              JarvisTag(
                                label: '${currentQ.level} · ${_skillLabelFr(currentQ.skill)}',
                                bg: AppTokens.subtleBg(context),
                                fg: AppTokens.textSecondary(context),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: ((_engine.answers.length + 1) / 16).clamp(0.06, 1.0),
                              minHeight: 6,
                              backgroundColor: AppTokens.subtleBg(context),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    currentQ.promptFr,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppTokens.textSecondary(context),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  if (currentQ.audioText != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: OutlinedButton.icon(
                                        onPressed: () => SpeechService.speak(currentQ.audioText!),
                                        icon: const Icon(Icons.volume_up),
                                        label: const Text('Écouter la phrase'),
                                      ),
                                    ),
                                  Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        currentQ.question,
                                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  for (final opt in currentQ.options)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size.fromHeight(54),
                                          backgroundColor: _selectedOpt == opt
                                              ? AppTokens.primarySoftBg(context)
                                              : AppTokens.cardBg(context),
                                          side: BorderSide(
                                            color: _selectedOpt == opt
                                                ? primary
                                                : AppTokens.border(context),
                                            width: _selectedOpt == opt ? 2 : 1,
                                          ),
                                        ),
                                        onPressed: () => setState(() => _selectedOpt = opt),
                                        child: Text(
                                          opt,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontWeight: _selectedOpt == opt ? FontWeight.w700 : FontWeight.w500,
                                            color: AppTokens.textPrimary(context),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: _selectedOpt == null
                                ? null
                                : () {
                                    final ok = _selectedOpt == currentQ.answer;
                                    _engine.recordAnswer(currentQ, correct: ok, dontKnow: false);
                                    setState(() {
                                      _selectedOpt = null;
                                      if (_engine.isFinished || _engine.pickNextQuestion(_bank) == null) {
                                        _step = 'speaking';
                                      }
                                    });
                                    _persistDraft();
                                  },
                            child: const Text('Valider'),
                          ),
                          TextButton(
                            onPressed: () {
                              _engine.recordAnswer(currentQ, correct: false, dontKnow: true);
                              setState(() {
                                _selectedOpt = null;
                                if (_engine.isFinished || _engine.pickNextQuestion(_bank) == null) {
                                  _step = 'speaking';
                                }
                              });
                              _persistDraft();
                            },
                            child: const Text('Je ne sais pas'),
                          ),
                        ],
                      )
                    : _step == 'speaking'
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          const JarvisAvatar(size: 42),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Vérification orale rapide',
                                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                                ),
                                                Text(
                                                  'Écoute le modèle puis lis la phrase au micro.',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: AppTokens.textSecondary(context),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      Card(
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _speakingPromptSentence(),
                                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                                              ),
                                              const SizedBox(height: 12),
                                              OutlinedButton.icon(
                                                onPressed: () => SpeechService.speak(_speakingPromptSentence(), rate: 0.9),
                                                icon: const Icon(Icons.volume_up),
                                                label: const Text('Écouter le modèle'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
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
                                                  _speakingTranscript = t;
                                                  _speakingScore = _scoreSpoken(_speakingPromptSentence(), t);
                                                  _listeningSpeech = false;
                                                });
                                                _persistDraft();
                                              },
                                              onStopped: () {
                                                if (mounted && _listeningSpeech) {
                                                  setState(() => _listeningSpeech = false);
                                                }
                                              },
                                            );
                                            if (!started && mounted) {
                                              setState(() => _listeningSpeech = false);
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                  content: Text('Micro indisponible. Tu peux continuer directement.'),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        icon: Icon(_listeningSpeech ? Icons.mic_off : Icons.mic),
                                        label: Text(_listeningSpeech ? 'Arrêter le micro' : 'Lire la phrase au micro'),
                                      ),
                                      if (_speakingTranscript.isNotEmpty)
                                        Container(
                                          margin: const EdgeInsets.only(top: 12),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: AppTokens.successSoftBg(context),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            'Entendu ($_speakingScore%) : "$_speakingTranscript"',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: AppTokens.successText(context),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () {
                                  setState(() => _step = 'writing');
                                  _persistDraft();
                                },
                                child: const Text('Passer à l’écrit final'),
                              ),
                            ],
                          )
                        : _step == 'writing'
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: SingleChildScrollView(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              const JarvisAvatar(size: 42),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Production libre',
                                                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                                    ),
                                                    Text(
                                                      'Écris 2 à 3 phrases simples en anglais sur ta journée ou ton projet.',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        color: AppTokens.textSecondary(context),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 14),
                                          TextField(
                                            controller: _writingCtrl,
                                            maxLines: 5,
                                            onChanged: (_) => _persistDraft(),
                                            decoration: const InputDecoration(
                                              hintText: 'Ex: Yesterday I went to the lab and tested a sensor...',
                                            ),
                                          ),
                                          if (_error != null)
                                            Container(
                                              margin: const EdgeInsets.only(top: 10),
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: AppTokens.errorSoftBg(context),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                _error!,
                                                style: TextStyle(fontSize: 13, color: AppTokens.errorText(context)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: _submitting ? null : _submitWriting,
                                    child: Text(_submitting ? 'Analyse par Jarvis...' : 'Voir mon point de départ'),
                                  ),
                                ],
                              )
                            : ListView(
                                children: [
                                  Card(
                                    color: AppTokens.primarySoftBg(context),
                                    child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(
                                        children: [
                                          const JarvisAvatar(size: 56, happy: true),
                                          const SizedBox(height: 10),
                                          Text(
                                            'POINT DE DÉPART CALIBRÉ',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.7,
                                              color: AppTokens.textSecondary(context),
                                            ),
                                          ),
                                          Text(
                                            _finalLevel,
                                            style: TextStyle(
                                              fontSize: 44,
                                              fontWeight: FontWeight.bold,
                                              color: primary,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            _consolidationTriggered
                                                ? 'Palier débloqué avec 2 séances de consolidation ciblée avant d’accélérer.'
                                                : LevelTestEngine.entryDescriptionForLevel(_finalLevel),
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(fontWeight: FontWeight.w600),
                                          ),
                                          const SizedBox(height: 10),
                                          JarvisTag(
                                            label: '$_seededCardsCount carte(s) de révision créées',
                                            icon: Icons.auto_awesome,
                                            bg: AppTokens.cardBg(context),
                                            fg: primary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Text(_feedbackFr, style: const TextStyle(fontSize: 14)),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const JarvisSectionHeader(title: 'Profil par compétence'),
                                  Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        children: [
                                          for (final entry in _skillProfile.entries)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 10),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                    children: [
                                                      Text(_skillLabelFr(entry.key),
                                                          style: const TextStyle(fontWeight: FontWeight.w600)),
                                                      Text('${entry.value}%',
                                                          style: TextStyle(
                                                            fontWeight: FontWeight.bold,
                                                            color: primary,
                                                          )),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(6),
                                                    child: LinearProgressIndicator(
                                                      value: entry.value / 100,
                                                      minHeight: 8,
                                                      backgroundColor: AppTokens.subtleBg(context),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_weakTags.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    const JarvisSectionHeader(title: 'Priorités injectées dans tes séances'),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (final tag in _weakTags)
                                          JarvisTag(
                                            label: tag,
                                            icon: Icons.track_changes,
                                            bg: AppTokens.warningSoftBg(context),
                                            fg: AppTokens.warningText(context),
                                          ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 22),
                                  ElevatedButton(
                                    onPressed: widget.onCompleted,
                                    child: const Text('Voir mon parcours'),
                                  ),
                                ],
                              ),
      ),
    );
  }
}

class _WelcomeStepItem extends StatelessWidget {
  final String number;
  final String title;
  final String sub;

  const _WelcomeStepItem({
    required this.number,
    required this.title,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTokens.primarySoftBg(context),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            number,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              Text(sub, style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context))),
            ],
          ),
        ),
      ],
    );
  }
}
