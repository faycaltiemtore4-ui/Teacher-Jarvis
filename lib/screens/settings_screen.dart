import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../data/database_helper.dart';
import '../models/models.dart';
import '../services/alarm_service.dart';
import '../services/native_engagement_service.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class SettingsScreen extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function() onUpdated;

  const SettingsScreen({super.key, required this.settings, required this.onUpdated});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettings _s;

  @override
  void initState() {
    super.initState();
    _s = widget.settings;
  }

  Future<void> _save(AppSettings next) async {
    if (mounted) setState(() => _s = next);
    await DatabaseHelper.instance.saveSettings(next);
    await JarvisAlarmService.scheduleMorningAlarm(next);
    await widget.onUpdated();
  }

  Future<void> _applyWith7DayFreeze({
    required bool isRelaxing,
    required Map<String, dynamic> relaxPatch,
    required AppSettings immediateNext,
  }) async {
    if (isRelaxing) {
      final freezeUntil = DateTime.now().add(const Duration(days: 7)).toIso8601String();
      await _save(_s.copyWith(
        settingsFreezeUntil: freezeUntil,
        pendingRelaxJson: jsonEncode(relaxPatch),
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gel de 7 jours activé avant cet assouplissement.')),
        );
      }
    } else {
      await _save(immediateNext);
    }
  }

  Future<void> _updateStrictness(String nextStrict) async {
    const rank = {'standard': 1, 'strict': 2, 'max': 3};
    final isRelaxing = (rank[nextStrict] ?? 2) < (rank[_s.strictnessLevel] ?? 2);
    final maxPauses = nextStrict == 'standard' ? 2 : 1;
    final budget = nextStrict == 'standard' ? 15 : nextStrict == 'strict' ? 10 : 5;
    await _applyWith7DayFreeze(
      isRelaxing: isRelaxing,
      relaxPatch: {
        'strictnessLevel': nextStrict,
        'maxPauses': maxPauses,
        'pauseBudgetMin': budget,
      },
      immediateNext: _s.copyWith(
        strictnessLevel: nextStrict,
        maxPauses: maxPauses,
        pauseBudgetMin: budget,
      ),
    );
  }

  Future<void> _updateDailyTarget(int mins) async {
    final isRelaxing = mins < _s.dailyTargetMinutes;
    await _applyWith7DayFreeze(
      isRelaxing: isRelaxing,
      relaxPatch: {'dailyTargetMinutes': mins},
      immediateNext: _s.copyWith(dailyTargetMinutes: mins),
    );
  }

  Future<void> _updateMinExitPct(int pct) async {
    final isRelaxing = pct < _s.minExitPct;
    await _applyWith7DayFreeze(
      isRelaxing: isRelaxing,
      relaxPatch: {'minExitPct': pct},
      immediateNext: _s.copyWith(minExitPct: pct),
    );
  }

  Future<void> _addScheduleSlot() async {
    if (_s.scheduledTimes.length >= 4) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
    );
    if (picked == null) return;
    final nextStr = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    if (!_s.scheduledTimes.contains(nextStr)) {
      await _save(_s.copyWith(scheduledTimes: [..._s.scheduledTimes, nextStr]));
    }
  }

  Future<void> _removeScheduleSlot(String slot) async {
    if (_s.scheduledTimes.length <= 1) return;
    final next = _s.scheduledTimes.where((t) => t != slot).toList();
    await _save(_s.copyWith(scheduledTimes: next));
  }

  Future<void> _pickBedtime() async {
    final parts = _s.bedtime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 22,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final nextStr = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await _save(_s.copyWith(bedtime: nextStr));
  }

  Future<void> _pickRingtone() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.audio);
    if (result?.files.single.path == null) return;
    final copied = await JarvisAlarmService.importRingtoneToAppStorage(result!.files.single.path!);
    await _save(_s.copyWith(ringtoneFiles: [..._s.ringtoneFiles, copied]));
  }

  Future<void> _removeRingtone(String filePath) async {
    final updated = _s.ringtoneFiles.where((f) => f != filePath).toList();
    await _save(_s.copyWith(ringtoneFiles: updated));
  }

  Future<void> _exportJson() async {
    final json = await DatabaseHelper.instance.exportAllJson();
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/teacher_jarvis_backup.json');
    await f.writeAsString(json);
    await Share.shareXFiles([XFile(f.path)], text: 'Sauvegarde Teacher JARVIS');
  }

  Future<void> _importJson() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (result?.files.single.path == null) return;
    final raw = await File(result!.files.single.path!).readAsString();
    await DatabaseHelper.instance.importAllJson(raw);
    final reloaded = await DatabaseHelper.instance.getSettings();
    if (mounted) setState(() => _s = reloaded);
    await widget.onUpdated();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sauvegarde restaurée avec succès.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (_s.settingsFreezeUntil != null) ...[
            Card(
              color: AppTokens.warningSoftBg(context),
              child: ListTile(
                leading: Icon(Icons.lock_clock, color: AppTokens.warningText(context)),
                title: Text(
                  'Gel de 7 jours actif',
                  style: TextStyle(fontWeight: FontWeight.bold, color: AppTokens.warningText(context)),
                ),
                subtitle: Text('Un assouplissement s’appliquera après le ${_s.settingsFreezeUntil!.substring(0, 10)}.'),
              ),
            ),
            const SizedBox(height: 14),
          ],

          const JarvisSectionHeader(title: 'Apparence & Voix'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Thème sombre'),
                  value: _s.themeMode == 'dark',
                  onChanged: (v) => _save(_s.copyWith(themeMode: v ? 'dark' : 'light')),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Vitesse de voix TTS', style: TextStyle(fontWeight: FontWeight.w600)),
                          JarvisTag(
                            label: '${_s.speechRate.toStringAsFixed(2)}x',
                            bg: AppTokens.primarySoftBg(context),
                            fg: primary,
                          ),
                        ],
                      ),
                      Slider(
                        value: _s.speechRate.clamp(0.70, 1.15),
                        min: 0.70,
                        max: 1.15,
                        divisions: 9,
                        onChanged: (v) => setState(() => _s = _s.copyWith(speechRate: v)),
                        onChangeEnd: (v) => _save(_s.copyWith(speechRate: v)),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () => SpeechService.speak(
                            'Every morning I practice English with Jarvis.',
                            rate: _s.speechRate,
                          ),
                          icon: const Icon(Icons.volume_up, size: 17),
                          label: const Text('Tester la voix'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const JarvisSectionHeader(title: 'Engagement & Créneaux horaires'),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Objectif quotidien fixe'),
                  subtitle: Text('Obligatoire à 100 % chaque jour (${_s.formattedDailyTarget})'),
                  trailing: DropdownButton<int>(
                    value: [30, 45, 60, 90, 120, 150, 180].contains(_s.dailyTargetMinutes)
                        ? _s.dailyTargetMinutes
                        : 60,
                    items: const [
                      DropdownMenuItem(value: 30, child: Text('30 min')),
                      DropdownMenuItem(value: 45, child: Text('45 min')),
                      DropdownMenuItem(value: 60, child: Text('1 h 00')),
                      DropdownMenuItem(value: 90, child: Text('1 h 30')),
                      DropdownMenuItem(value: 120, child: Text('2 h 00')),
                      DropdownMenuItem(value: 150, child: Text('2 h 30')),
                      DropdownMenuItem(value: 180, child: Text('3 h 00')),
                    ],
                    onChanged: (v) {
                      if (v != null) _updateDailyTarget(v);
                    },
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Mes heures de session', style: TextStyle(fontWeight: FontWeight.w600)),
                          if (_s.scheduledTimes.length < 4)
                            TextButton.icon(
                              onPressed: _addScheduleSlot,
                              icon: const Icon(Icons.add_alarm, size: 17),
                              label: const Text('Ajouter'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final slot in _s.scheduledTimes)
                            InputChip(
                              avatar: const Icon(Icons.schedule, size: 16),
                              label: Text(slot, style: const TextStyle(fontWeight: FontWeight.w600)),
                              onDeleted: _s.scheduledTimes.length > 1
                                  ? () => _removeScheduleSlot(slot)
                                  : null,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Seuil avant sortie autorisée'),
                  subtitle: Text(
                    'Minimum ${_s.minExitPct}% (${(_s.minExitThresholdSeconds / 60).round()} min) avant pause libre',
                  ),
                  trailing: DropdownButton<int>(
                    value: [20, 25, 35, 50].contains(_s.minExitPct) ? _s.minExitPct : 25,
                    items: const [
                      DropdownMenuItem(value: 20, child: Text('20 %')),
                      DropdownMenuItem(value: 25, child: Text('25 %')),
                      DropdownMenuItem(value: 35, child: Text('35 %')),
                      DropdownMenuItem(value: 50, child: Text('50 %')),
                    ],
                    onChanged: (v) {
                      if (v != null) _updateMinExitPct(v);
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Rappel après sortie partielle'),
                  subtitle: const Text('Si aucun autre créneau n’arrive avant'),
                  trailing: DropdownButton<int>(
                    value: [60, 120, 180].contains(_s.reminderDelayMinutes) ? _s.reminderDelayMinutes : 120,
                    items: const [
                      DropdownMenuItem(value: 60, child: Text('Après 1 h')),
                      DropdownMenuItem(value: 120, child: Text('Après 2 h')),
                      DropdownMenuItem(value: 180, child: Text('Après 3 h')),
                    ],
                    onChanged: (v) {
                      if (v != null) _save(_s.copyWith(reminderDelayMinutes: v));
                    },
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Alarmes aux créneaux choisis'),
                  subtitle: Text('No pitié à ${_s.scheduledTimes.join(" · ")} avant de démarrer'),
                  value: _s.alarmEnabled,
                  onChanged: (v) async {
                    if (v) await JarvisAlarmService.requestAllPermissions();
                    await _applyWith7DayFreeze(
                      isRelaxing: !v && _s.alarmEnabled,
                      relaxPatch: {'alarmEnabled': false},
                      immediateNext: _s.copyWith(alarmEnabled: v),
                    );
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Alarme de rattrapage avant coucher'),
                  subtitle: Text('Sonne avant ${_s.bedtime} s’il reste du quota'),
                  value: _s.eveningCatchupAlarm,
                  onChanged: (v) => _save(_s.copyWith(eveningCatchupAlarm: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Verrouillage d’écran avant palier'),
                  value: _s.engagementMode,
                  onChanged: (v) => _applyWith7DayFreeze(
                    isRelaxing: !v && _s.engagementMode,
                    relaxPatch: {'engagementMode': false},
                    immediateNext: _s.copyWith(engagementMode: v),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Défi physique anti-rendormissement'),
                  subtitle: Text('Exige 15 pas/mouvements OU code bureau (${_s.deskUnlockCode})'),
                  value: _s.requirePhysicalUnlock,
                  onChanged: (v) => _save(_s.copyWith(requirePhysicalUnlock: v)),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Heure de coucher visée'),
                  subtitle: Text('${_s.bedtime} (rappel 30 min avant)'),
                  trailing: const Icon(Icons.bedtime_outlined),
                  onTap: _pickBedtime,
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Niveau de rigueur'),
                  subtitle: Text(_s.strictnessLevel),
                  trailing: DropdownButton<String>(
                    value: _s.strictnessLevel,
                    items: const [
                      DropdownMenuItem(value: 'standard', child: Text('Standard')),
                      DropdownMenuItem(value: 'strict', child: Text('Strict')),
                      DropdownMenuItem(value: 'max', child: Text('Maximum')),
                    ],
                    onChanged: (v) {
                      if (v != null) _updateStrictness(v);
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Tester l’alarme maintenant'),
                  trailing: const Icon(Icons.alarm_on),
                  onTap: () => JarvisAlarmService.restartAlarmImmediately(_s),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Exemption batterie Android'),
                  subtitle: const Text('Nécessaire pour garantir le réveil en veille'),
                  trailing: const Icon(Icons.battery_saver),
                  onTap: NativeEngagementService.requestIgnoreBatteryOptimizations,
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Paramètres Ne pas déranger'),
                  trailing: const Icon(Icons.do_not_disturb_on_outlined),
                  onTap: NativeEngagementService.openDndSettings,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const JarvisSectionHeader(title: 'Sonneries locales'),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Ajouter une sonnerie (MP3 local)'),
                  subtitle: Text('${_s.ringtoneFiles.length} sonnerie(s) copiée(s) en interne'),
                  trailing: const Icon(Icons.audio_file),
                  onTap: _pickRingtone,
                ),
                for (final f in _s.ringtoneFiles) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.music_note_outlined),
                    title: Text(p.basename(f), overflow: TextOverflow.ellipsis),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.play_arrow),
                          tooltip: 'Écouter',
                          onPressed: () => SpeechService.playLocalRecording(f),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline, color: AppTokens.errorText(context)),
                          tooltip: 'Supprimer',
                          onPressed: () => _removeRingtone(f),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          const JarvisSectionHeader(title: 'Données & Parcours'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Exporter la progression (JSON)'),
                  onTap: _exportJson,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.upload),
                  title: const Text('Importer une sauvegarde (JSON)'),
                  onTap: _importJson,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.refresh),
                  title: const Text('Refaire le test de placement'),
                  onTap: () async {
                    await _save(_s.copyWith(placementDone: false));
                    if (mounted) Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
