import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../data/database_helper.dart';
import '../models/models.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';
import 'errors_screen.dart';
import 'review_screen.dart';
import 'words_screen.dart';

class ProgressScreen extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function() onRefresh;

  const ProgressScreen({super.key, required this.settings, required this.onRefresh});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  int _sessionsDone = 0;
  int _masteredWords = 0;
  int _activeErrors = 0;
  int _dueCardsCount = 0;
  Map<String, int> _b1Mastery = {};
  Map<String, dynamic> _weekly = {};
  List<Map<String, dynamic>> _tests = [];
  List<Map<String, dynamic>> _recordings = [];
  String? _recordingPath;
  bool _isRecording = false;
  String _selectedWeeklyGoal = '5 sessions complètes + 15 phrases';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await DatabaseHelper.instance.database;
    final sessions = await db.query('sessions', where: 'status IN (?, ?)', whereArgs: ['complete', 'survival']);
    final mastered = await db.query('cards', where: 'type = ? AND interval > 21', whereArgs: ['word']);
    final errors = await db.query('error_log');
    final dueCards = await DatabaseHelper.instance.getDueCards(limit: 50);
    final b1 = await DatabaseHelper.instance.getB1RulesMastery();
    final weekly = await DatabaseHelper.instance.getWeeklySummary();
    final tests = await db.query('level_tests', orderBy: 'id ASC');
    final recs = await db.query('voice_recordings', orderBy: 'date DESC');

    if (mounted) {
      setState(() {
        _sessionsDone = sessions.length;
        _masteredWords = mastered.length;
        _activeErrors = errors.length;
        _dueCardsCount = dueCards.length;
        _b1Mastery = b1;
        _weekly = weekly;
        _tests = tests;
        _recordings = recs;
      });
    }
  }

  Future<void> _toggleVoiceProof() async {
    if (_isRecording) {
      final path = await SpeechService.stopMilestoneRecording();
      if (mounted) setState(() => _isRecording = false);
      if (path != null || _recordingPath != null) {
        final db = await DatabaseHelper.instance.database;
        final milestone = widget.settings.currentDay <= 5
            ? 'J1'
            : widget.settings.currentDay <= 35
                ? 'J30'
                : widget.settings.currentDay <= 65
                    ? 'J60'
                    : 'J90';
        await db.insert('voice_recordings', {
          'id': 'rec-${DateTime.now().millisecondsSinceEpoch}',
          'date': todayIso(),
          'milestone': milestone,
          'prompt': 'Présentation + projet technique (30 s)',
          'filePath': path ?? _recordingPath!,
          'durationSec': 30,
        });
        await _load();
      }
    } else {
      final milestone = 'J${widget.settings.currentDay}';
      final path = await SpeechService.startMilestoneRecording(milestone);
      if (!mounted) return;
      if (path != null) {
        setState(() {
          _recordingPath = path;
          _isRecording = true;
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permission micro requise pour enregistrer un jalon vocal.')),
        );
      }
    }
  }

  String _skillLabel(String key) {
    switch (key) {
      case 'listening':
        return 'Compréhension orale';
      case 'grammar':
        return 'Grammaire';
      case 'vocab':
      case 'vocabulary':
        return 'Vocabulaire';
      case 'reading':
        return 'Compréhension écrite';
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
    final latestSkills = _tests.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(_tests.last['skillProfileJson'] as String) as Map)
        : <String, dynamic>{};
    final primary = Theme.of(context).colorScheme.primary;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        const JarvisSectionHeader(
          title: 'Progression & Preuves',
          subtitle: 'Suivi chiffré de ton niveau réel et de tes automatismes.',
        ),

        // 3-KPI Top Grid
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                value: '$_masteredWords',
                label: 'Mots > 21 j',
                icon: Icons.verified_outlined,
                color: AppTokens.successText(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                value: '$_sessionsDone',
                label: 'Sessions',
                icon: Icons.bolt_outlined,
                color: primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                value: '$_activeErrors',
                label: 'Erreurs suivies',
                icon: Icons.track_changes_outlined,
                color: AppTokens.warningText(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Level & Skills Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NIVEAU ACTUEL',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.6,
                              color: AppTokens.textSecondary(context),
                            ),
                          ),
                          Text(
                            widget.settings.currentLevel,
                            style: TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_tests.isNotEmpty)
                      JarvisTag(
                        label: _tests.map((t) => '${t['kind']}:${t['estimatedLevel']}').join(' → '),
                        bg: AppTokens.primarySoftBg(context),
                        fg: primary,
                      ),
                  ],
                ),
                if (latestSkills.isNotEmpty) ...[
                  const Divider(height: 20),
                  for (final e in latestSkills.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(_skillLabel(e.key), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              Text('${e.value}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: ((e.value as num).toDouble() / 100).clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: AppTokens.subtleBg(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Quick tools: ReviewScreen + WordsScreen + ErrorsScreen
        Card(
          child: ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTokens.primarySoftBg(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.style_outlined, color: primary),
            ),
            title: const Text('Révision libre SM-2', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('$_dueCardsCount carte(s) prêtes à réviser maintenant'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ReviewScreen(settings: widget.settings)),
              );
              _load();
            },
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTokens.subtleBg(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.menu_book_outlined, color: AppTokens.textPrimary(context)),
            ),
            title: const Text('Lexique 500 mots & blocs oraux', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Recherche, écoute & ajout manuel SM-2'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => WordsScreen(settings: widget.settings)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTokens.warningSoftBg(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.warning_amber_outlined, color: AppTokens.warningText(context)),
            ),
            title: const Text('Journal d’erreurs', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('$_activeErrors règle(s) suivies en révision SM-2'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ErrorsScreen()),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // B1 Radar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JarvisSectionHeader(
                  title: 'Radar des 7 règles B1 prioritaires',
                  subtitle: 'Jarvis confirme l’usage correct dans une production sur 3 jours distincts. Le suivi reste indicatif.',
                ),
                for (final r in kPriorityB1Rules) ...[
                  Builder(builder: (_) {
                    final hits = (_b1Mastery[r['tag']] ?? 0).clamp(0, 3);
                    final mastered = hits >= 3;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  r['label']!,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                                ),
                              ),
                              const SizedBox(width: 8),
                              JarvisTag(
                                label: '$hits / 3 j',
                                bg: mastered ? AppTokens.successSoftBg(context) : AppTokens.subtleBg(context),
                                fg: mastered ? AppTokens.successText(context) : AppTokens.textSecondary(context),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (var step = 0; step < 3; step++)
                                Expanded(
                                  child: Container(
                                    height: 6,
                                    margin: EdgeInsets.only(right: step == 2 ? 0 : 4),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(4),
                                      color: step < hits
                                          ? (mastered ? AppTokens.successText(context) : primary)
                                          : AppTokens.subtleBg(context),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Weekly Summary
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JarvisSectionHeader(title: 'Bilan des 7 derniers jours'),
                _WeeklyMetricRow(
                  label: 'Journées bouclées',
                  value: '${_weekly['completeCount'] ?? 0} / ${widget.settings.restDayWeekday != null ? 6 : 7}',
                ),
                _WeeklyMetricRow(
                  label: 'Concentration effective',
                  value: '${_weekly['focusMin'] ?? 0} / ${widget.settings.dailyTargetMinutes * (widget.settings.restDayWeekday != null ? 6 : 7)} min',
                ),
                _WeeklyMetricRow(label: 'Phrases produites', value: '${_weekly['sentences'] ?? 0} / 15'),
                _WeeklyMetricRow(label: 'Sorties / pauses enregistrées', value: '${_weekly['exitsCount'] ?? 0}'),
                _WeeklyMetricRow(
                  label: 'Réveils honorés',
                  value: '${_weekly['honoredWakes'] ?? 0} / ${_weekly['totalWakes'] ?? 0}',
                ),
                if ((_weekly['topErrors'] as List<dynamic>? ?? const []).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Top erreurs', style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final err in (_weekly['topErrors'] as List))
                        JarvisTag(
                          label: '$err',
                          bg: AppTokens.warningSoftBg(context),
                          fg: AppTokens.warningText(context),
                        ),
                    ],
                  ),
                ],
                const Divider(height: 22),
                const Text('Objectif semaine suivante :', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 4),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _selectedWeeklyGoal,
                  items: const [
                    DropdownMenuItem(value: '5 sessions complètes + 15 phrases', child: Text('5 sessions complètes + 15 phrases')),
                    DropdownMenuItem(value: '6 sessions complètes + 0 sortie non déclarée', child: Text('6 sessions complètes + 0 sortie non déclarée')),
                    DropdownMenuItem(value: 'Maîtriser 2 règles B1 supplémentaires', child: Text('Maîtriser 2 règles B1 supplémentaires')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => _selectedWeeklyGoal = v);
                    final db = await DatabaseHelper.instance.database;
                    await db.insert(
                      'weekly_goals',
                      {
                        'weekKey': todayIso().substring(0, 7),
                        'goalText': v,
                        'completed': 0,
                        'chosenAt': DateTime.now().toIso8601String(),
                      },
                      conflictAlgorithm: ConflictAlgorithm.replace,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Voice Milestones
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JarvisSectionHeader(
                  title: 'Preuve vocale (J1 vs J30 vs J60 vs J90)',
                  subtitle: 'Enregistre 30 s en anglais sur ton projet pour comparer ta fluidité.',
                ),
                ElevatedButton.icon(
                  onPressed: _toggleVoiceProof,
                  icon: Icon(_isRecording ? Icons.stop : Icons.mic),
                  label: Text(_isRecording ? 'Arrêter et sauvegarder' : 'Enregistrer un jalon vocal'),
                ),
                const SizedBox(height: 10),
                for (final rec in _recordings)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: JarvisTag(
                      label: '${rec['milestone']}',
                      bg: AppTokens.primarySoftBg(context),
                      fg: primary,
                    ),
                    title: Text('${rec['date']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text((rec['prompt'] as String?) ?? ''),
                    trailing: IconButton(
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () {
                        final fp = rec['filePath'] as String?;
                        if (fp != null && fp.isNotEmpty) {
                          SpeechService.playLocalRecording(fp);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  const _KpiTile({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppTokens.textSecondary(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyMetricRow extends StatelessWidget {
  final String label;
  final String value;

  const _WeeklyMetricRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context))),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
