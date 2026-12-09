import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../data/curriculum_loader.dart';
import '../data/database_helper.dart';
import '../models/models.dart';
import '../services/alarm_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';
import 'placement_screen.dart';
import 'session_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenSettings;

  const HomeScreen({
    super.key,
    required this.settings,
    required this.onRefresh,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _dueCount = 0;
  List<bool> _last7Days = List.filled(7, false);
  bool _doneToday = false;
  String _dayTheme = '';
  String _dayOutcome = '';
  List<String> _dayObjectives = [];
  List<String> _focusTags = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.currentDay != widget.settings.currentDay ||
        oldWidget.settings.currentLevel != widget.settings.currentLevel ||
        oldWidget.settings.goal != widget.settings.goal ||
        oldWidget.settings.dailyTargetMinutes != widget.settings.dailyTargetMinutes ||
        oldWidget.settings.todayFocusSeconds != widget.settings.todayFocusSeconds ||
        oldWidget.settings.alarmEnabled != widget.settings.alarmEnabled ||
        oldWidget.settings.scheduledTimes.join(',') != widget.settings.scheduledTimes.join(',') ||
        oldWidget.settings.pendingMilestone != widget.settings.pendingMilestone ||
        oldWidget.settings.consolidationDaysLeft != widget.settings.consolidationDaysLeft ||
        oldWidget.settings.lastCompletedCalendarDate != widget.settings.lastCompletedCalendarDate) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    final cards = await DatabaseHelper.instance.getDueCards(limit: 20);
    final days7 = await DatabaseHelper.instance.getLast7DaysActivity();
    final diag = await DatabaseHelper.instance.getLatestDiagnostics();
    final dayData = await CurriculumLoader.loadDay(
      widget.settings.currentDay,
      goal: widget.settings.goal,
      weakTags: diag.weakTags,
      skillProfile: diag.skills,
      consolidation: widget.settings.consolidationDaysLeft > 0,
    );
    if (mounted) {
      setState(() {
        _dueCount = cards.length;
        _last7Days = days7;
        _doneToday = widget.settings.lastCompletedCalendarDate == todayIso();
        _dayTheme = (dayData['theme'] as String?) ?? '';
        _dayOutcome = (dayData['phaseOutcome'] as String?) ?? '';
        _dayObjectives = List<String>.from((dayData['objectives'] as List<dynamic>?) ?? const []);
        _focusTags = List<String>.from((dayData['diagnosticFocusTags'] as List<dynamic>?) ?? const []);
      });
    }
  }

  Future<void> _startSession({required int duration}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SessionScreen(
          settings: widget.settings,
          durationMinutes: duration,
          isSurvivalFloor: false,
          alarmTriggered: false,
          onCompleted: () {
            if (mounted) Navigator.of(context).pop();
            widget.onRefresh();
            _loadData();
          },
        ),
      ),
    );
  }

  Future<void> _showHealthCheck() async {
    final report = await JarvisAlarmService.runHealthCheck(widget.settings);
    if (!mounted) return;
    final hours = report.sleepIfBedNow.inHours;
    final mins = report.sleepIfBedNow.inMinutes % 60;
    final lowSleep = report.sleepIfBedNow.inMinutes < 390; // < 6h30

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Contrôle de santé du réveil'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HealthRow(label: 'Alarme armée', ok: report.alarmArmed, textOk: 'OK', textKo: 'Non'),
            _HealthRow(label: 'Permissions alarme', ok: report.permissionsOk, textOk: 'OK', textKo: 'Manquante'),
            _HealthRow(label: 'Exemption batterie', ok: report.batteryExempt, textOk: 'OK', textKo: 'À activer'),
            _HealthRow(label: 'Volume alarme', ok: report.volumeOk, textOk: 'OK', textKo: 'Trop bas'),
            _HealthRow(label: 'Fichier sonnerie', ok: report.soundFileOk, textOk: 'OK', textKo: 'Secours actif'),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: lowSleep ? AppTokens.warningSoftBg(ctx) : AppTokens.successSoftBg(ctx),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sommeil si coucher maintenant : ${hours}h${mins.toString().padLeft(2, "0")}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: lowSleep ? AppTokens.warningText(ctx) : AppTokens.successText(ctx),
                    ),
                  ),
                  if (lowSleep)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Moins de 6h30 de sommeil augmente le risque d’abandon demain matin. Couche-toi maintenant ou active un Joker.',
                        style: TextStyle(fontSize: 12, color: AppTokens.textPrimary(ctx)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (widget.settings.jokersLeftThisMonth > 0)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _showJokerDialog();
              },
              child: const Text('Utiliser 1 Joker'),
            ),
          TextButton(
            onPressed: () async {
              final db = await DatabaseHelper.instance.database;
              await db.insert(
                'health_check_log',
                {
                  'date': todayIso(),
                  'alarmArmed': report.alarmArmed ? 1 : 0,
                  'permissionsOk': report.permissionsOk ? 1 : 0,
                  'volumeOk': report.volumeOk ? 1 : 0,
                  'soundFileOk': report.soundFileOk ? 1 : 0,
                  'batteryOk': report.batteryExempt ? 1 : 0,
                  'bedtimeConfirmedAt': DateTime.now().toIso8601String(),
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              await JarvisAlarmService.scheduleMorningAlarm(widget.settings);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Prêt pour demain'),
          ),
        ],
      ),
    );
  }

  Future<void> _showJokerDialog() async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Activer un Joker (${widget.settings.jokersLeftThisMonth} restant)'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'Motif (maladie, voyage, examen)...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(136, 44)),
            onPressed: () async {
              if (ctrl.text.trim().length < 6) return;
              await JarvisAlarmService.activateJokerForToday(
                settings: widget.settings,
                justification: ctrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              await widget.onRefresh();
            },
            child: const Text('Confirmer le Joker'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  String _weekdayShort(int daysAgo) {
    final wd = DateTime.now().subtract(Duration(days: daysAgo)).weekday;
    const labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return labels[(wd - 1).clamp(0, 6)];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final today = todayIso();
    final doneTodaySec = s.effectiveTodayFocusSeconds(today);
    final doneTodayMin = (doneTodaySec / 60).floor();
    final remTodayMin = JarvisAlarmService.remainingMinutesToday(s);
    final todayPct = (doneTodaySec / s.dailyTargetSeconds.clamp(1, 999999)).clamp(0.0, 1.0);
    final nextSlot = JarvisAlarmService.nextSlotToday(s);
    final minSliceMin = (s.minExitThresholdSeconds / 60).round();
    final pct = s.currentDay <= 0
        ? ((s.currentDay + 14) / 14).clamp(0.0, 1.0)
        : (s.currentDay / 90).clamp(0.0, 1.0);
    final dueMilestone = s.pendingMilestone;
    final primary = Theme.of(context).colorScheme.primary;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // Top greeting bar
        Row(
          children: [
            JarvisAvatar(size: 46, happy: _doneToday),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bonjour ${s.userName}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    _doneToday
                        ? 'Mission du jour accomplie'
                        : 'Prêt pour ta séance guidée',
                    style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Réglages',
              onPressed: widget.onOpenSettings,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Milestone callout if unlocked
        if (dueMilestone != null) ...[
          Card(
            color: AppTokens.primarySoftBg(context),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.workspace_premium, color: primary, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bilan de palier $dueMilestone prêt',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Mesure tes progrès depuis le Jour 1.',
                          style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(minimumSize: const Size(84, 42)),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PlacementScreen(
                          settings: s,
                          mode: dueMilestone,
                          onCancel: () => Navigator.of(context).pop(),
                          onCompleted: () {
                            if (mounted) Navigator.of(context).pop();
                            widget.onRefresh();
                          },
                        ),
                      ),
                    ),
                    child: const Text('Passer'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Hero Day Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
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
                            CurriculumLoader.formatDayLabel(s.currentDay),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            CurriculumLoader.phaseLabel(s.currentDay),
                            style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                          ),
                        ],
                      ),
                    ),
                    JarvisTag(
                      label: 'Niveau ${s.currentLevel}',
                      bg: AppTokens.primarySoftBg(context),
                      fg: primary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 8,
                          backgroundColor: AppTokens.subtleBg(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${(pct * 100).round()}%',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: primary),
                    ),
                  ],
                ),
                if (_dayTheme.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTokens.subtleBg(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'THÈME DU JOUR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: AppTokens.textSecondary(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _dayTheme,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        if (_dayOutcome.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('Cap de cette étape : $_dayOutcome',
                              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context))),
                        ],
                        if (_dayObjectives.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text('Aujourd’hui, tu vas :',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTokens.textSecondary(context))),
                          for (final objective in _dayObjectives.take(2))
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text('• $objective', style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context))),
                            ),
                        ],
                        if (_focusTags.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tag in _focusTags)
                                JarvisTag(
                                  label: tag,
                                  icon: Icons.track_changes,
                                  bg: AppTokens.primarySoftBg(context),
                                  fg: primary,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    JarvisTag(
                      label: _doneToday
                          ? 'Objectif validé ✓ (${s.formattedDailyTarget})'
                          : doneTodayMin > 0
                              ? '$doneTodayMin / ${s.dailyTargetMinutes} min faites · reste $remTodayMin min'
                              : 'Objectif fixe · ${s.formattedDailyTarget}',
                      icon: _doneToday ? Icons.check_circle_outline : Icons.timer_outlined,
                      bg: _doneToday ? AppTokens.successSoftBg(context) : AppTokens.subtleBg(context),
                      fg: _doneToday ? AppTokens.successText(context) : AppTokens.textPrimary(context),
                    ),
                    JarvisTag(
                      label: 'Palier sortie $minSliceMin min (${s.minExitPct}%)',
                      icon: Icons.shield_outlined,
                      bg: AppTokens.primarySoftBg(context),
                      fg: primary,
                    ),
                    JarvisTag(
                      label: '$_dueCount carte(s) en file',
                      icon: Icons.style_outlined,
                      bg: AppTokens.subtleBg(context),
                      fg: AppTokens.textPrimary(context),
                    ),
                  ],
                ),
                if (!_doneToday && doneTodaySec > 0) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: todayPct,
                      minHeight: 7,
                      backgroundColor: AppTokens.subtleBg(context),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _AgendaStepRow(
                  number: '01',
                  icon: Icons.style_outlined,
                  title: 'Révision SM-2 automatique',
                  trailingText: '$_dueCount carte(s)',
                ),
                _AgendaStepRow(
                  number: '02',
                  icon: Icons.record_voice_over_outlined,
                  title: 'Modèle oral & shadowing actif',
                  trailingText: 'Voix haute',
                ),
                _AgendaStepRow(
                  number: '03',
                  icon: Icons.bolt_outlined,
                  title: 'Entraînement ciblé & dictée',
                  trailingText: 'Corrigé',
                ),
                _AgendaStepRow(
                  number: '04',
                  icon: Icons.chat_bubble_outline,
                  title: 'Expression guidée & cycles d’ancrage',
                  trailingText: s.formattedDailyTarget,
                  isLast: true,
                ),
                const SizedBox(height: 14),
                if (s.consolidationDaysLeft > 0 && dueMilestone == null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTokens.warningSoftBg(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Séance de consolidation ciblée · ${s.consolidationDaysLeft} jour(s) restant(s)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTokens.warningText(context),
                      ),
                    ),
                  ),
                if (dueMilestone != null)
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PlacementScreen(
                          settings: s,
                          mode: dueMilestone,
                          onCancel: () => Navigator.of(context).pop(),
                          onCompleted: () {
                            if (mounted) Navigator.of(context).pop();
                            widget.onRefresh();
                          },
                        ),
                      ),
                    ),
                    child: Text('Passer le bilan $dueMilestone pour débloquer la suite'),
                  )
                else ...[
                  ElevatedButton.icon(
                    onPressed: () => _startSession(duration: s.dailyTargetMinutes),
                    icon: Icon(_doneToday ? Icons.replay : Icons.play_arrow_rounded),
                    label: Text(
                      _doneToday
                          ? 'Objectif validé · Entraînement bonus'
                          : doneTodayMin > 0
                              ? 'Reprendre la session (reste $remTodayMin min)'
                              : 'Démarrer la séance (${s.formattedDailyTarget})',
                    ),
                  ),
                ],
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Régularité (7 j)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTokens.textSecondary(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          children: [
                            for (var i = 0; i < _last7Days.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _last7Days[i]
                                            ? AppTokens.successSoftBg(context)
                                            : AppTokens.subtleBg(context),
                                        border: Border.all(
                                          color: _last7Days[i]
                                              ? AppTokens.successText(context)
                                              : AppTokens.border(context),
                                        ),
                                      ),
                                      child: _last7Days[i]
                                          ? Icon(Icons.check, size: 12, color: AppTokens.successText(context))
                                          : null,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _weekdayShort(6 - i),
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: AppTokens.textSecondary(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Alarm & Engagement Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: s.alarmEnabled
                        ? AppTokens.primarySoftBg(context)
                        : AppTokens.subtleBg(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    s.alarmEnabled ? Icons.alarm_on : Icons.alarm_off,
                    color: s.alarmEnabled ? primary : AppTokens.textSecondary(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Créneaux · ${s.scheduledTimes.join(" · ")}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                          ),
                          const SizedBox(width: 8),
                          JarvisTag(
                            label: s.alarmEnabled ? 'Armé' : 'Inactif',
                            bg: s.alarmEnabled
                                ? AppTokens.successSoftBg(context)
                                : AppTokens.subtleBg(context),
                            fg: s.alarmEnabled
                                ? AppTokens.successText(context)
                                : AppTokens.textSecondary(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        nextSlot != null
                            ? 'Prochain : $nextSlot · Coucher ${s.bedtime} · ${s.jokersLeftThisMonth} Joker(s)'
                            : 'Coucher ${s.bedtime} · ${s.strictnessLevel} · ${s.jokersLeftThisMonth} Joker(s)',
                        style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _showHealthCheck,
                  child: const Text('Contrôle'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        const JarvisSectionHeader(
          title: 'Parcours sur 90 jours',
          subtitle: 'Chaque palier valide les réflexes avant d’accélérer.',
        ),
        for (final stage in [
          if (s.entryPoint <= 0 || s.currentDay <= 0)
            (
              min: -13,
              max: 0,
              title: 'Palier 0 · Bases essentielles (14 j)',
              sub: 'Être, articles, prépositions, présent simple.'
            ),
          (
            min: 1,
            max: 30,
            title: 'Palier 1 · Réflexes & Survie (J1–J30)',
            sub: 'Passé irrégulier, questions do/did, modaux & durées.'
          ),
          (
            min: 31,
            max: 60,
            title: 'Palier 2 · Cap B1 & Conversation (J31–J60)',
            sub: 'Conditionnels 1 & 2, present perfect, opinions.'
          ),
          (
            min: 61,
            max: 90,
            title: 'Palier 3 · Fluidité & Pro / Tech (J61–J90)',
            sub: 'Connecteurs B1/B2, passif, discours rapporté & démos.'
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                leading: Icon(
                  s.currentDay > stage.max
                      ? Icons.check_circle
                      : (s.currentDay >= stage.min && s.currentDay <= stage.max)
                          ? Icons.play_circle_fill
                          : Icons.schedule,
                  color: s.currentDay > stage.max
                      ? AppTokens.successText(context)
                      : (s.currentDay >= stage.min && s.currentDay <= stage.max)
                          ? primary
                          : AppTokens.textSecondary(context),
                ),
                title: Text(stage.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(stage.sub, style: const TextStyle(fontSize: 12)),
                trailing: JarvisTag(
                  label: s.currentDay > stage.max
                      ? 'Validé'
                      : (s.currentDay >= stage.min && s.currentDay <= stage.max)
                          ? 'En cours'
                          : 'À venir',
                  bg: s.currentDay > stage.max
                      ? AppTokens.successSoftBg(context)
                      : (s.currentDay >= stage.min && s.currentDay <= stage.max)
                          ? AppTokens.primarySoftBg(context)
                          : AppTokens.subtleBg(context),
                  fg: s.currentDay > stage.max
                      ? AppTokens.successText(context)
                      : (s.currentDay >= stage.min && s.currentDay <= stage.max)
                          ? primary
                          : AppTokens.textSecondary(context),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AgendaStepRow extends StatelessWidget {
  final String number;
  final IconData icon;
  final String title;
  final String trailingText;
  final bool isLast;

  const _AgendaStepRow({
    required this.number,
    required this.icon,
    required this.title,
    required this.trailingText,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTokens.primarySoftBg(context),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              number,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Icon(icon, size: 17, color: AppTokens.textSecondary(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          Text(
            trailingText,
            style: TextStyle(fontSize: 11, color: AppTokens.textSecondary(context)),
          ),
        ],
      ),
    );
  }
}

class _HealthRow extends StatelessWidget {
  final String label;
  final bool ok;
  final String textOk;
  final String textKo;

  const _HealthRow({
    required this.label,
    required this.ok,
    required this.textOk,
    required this.textKo,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          JarvisTag(
            label: ok ? textOk : textKo,
            bg: ok ? AppTokens.successSoftBg(context) : AppTokens.warningSoftBg(context),
            fg: ok ? AppTokens.successText(context) : AppTokens.warningText(context),
          ),
        ],
      ),
    );
  }
}
