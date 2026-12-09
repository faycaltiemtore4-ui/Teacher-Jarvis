import 'dart:io';
import 'package:alarm/alarm.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../data/database_helper.dart';
import '../models/models.dart';
import 'native_engagement_service.dart';

class AlarmHealthReport {
  final bool alarmArmed;
  final bool permissionsOk;
  final bool batteryExempt;
  final bool volumeOk;
  final bool soundFileOk;
  final Duration sleepIfBedNow;

  AlarmHealthReport({
    required this.alarmArmed,
    required this.permissionsOk,
    required this.batteryExempt,
    required this.volumeOk,
    required this.soundFileOk,
    required this.sleepIfBedNow,
  });

  bool get allGood =>
      alarmArmed && permissionsOk && batteryExempt && volumeOk && soundFileOk;
}

class JarvisAlarmService {
  static const int morningAlarmId = 9001; // legacy cleanup
  static const int slotAlarmBaseId = 9101; // 9101..9104
  static const int slotNudgeBaseId = 9201; // 9201..9204
  static const int bedtimeReminderId = 9002;
  static const int persistentSessionNotifId = 9003;
  static const int bedtimeFollowupId = 9004;
  static const int catchupAlarmId = 9005;
  static const int nudgeNoonId = 9006;
  static const int nudgeEveningId = 9007;
  static const int postExitReminderId = 9008;

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _tzInitialized = false;

  static Future<void> init() async {
    if (!_tzInitialized) {
      tzdata.initializeTimeZones();
      _tzInitialized = true;
    }
    await Alarm.init();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notifications.initialize(
      const InitializationSettings(android: androidInit),
    );
  }

  static Future<void> requestAllPermissions() async {
    await Permission.notification.request();
    await Permission.scheduleExactAlarm.request();
    final exempt = await NativeEngagementService.isIgnoringBatteryOptimizations();
    if (!exempt) {
      await NativeEngagementService.requestIgnoreBatteryOptimizations();
    }
  }

  static Future<String> importRingtoneToAppStorage(String sourcePath) async {
    final dir = await getApplicationDocumentsDirectory();
    final ringtonesDir = Directory(p.join(dir.path, 'ringtones'));
    if (!await ringtonesDir.exists()) {
      await ringtonesDir.create(recursive: true);
    }
    final ext = p.extension(sourcePath);
    final destPath = p.join(
      ringtonesDir.path,
      'ringtone_${DateTime.now().millisecondsSinceEpoch}$ext',
    );
    await File(sourcePath).copy(destPath);
    return destPath;
  }

  static String _pickAudioPath(AppSettings settings) {
    final validFiles = settings.ringtoneFiles
        .where((path) => File(path).existsSync())
        .toList();
    if (validFiles.isEmpty) {
      return 'assets/audio/fallback_alarm.mp3';
    }
    if (settings.ringtoneRotation) {
      final dayIndex = DateTime.now().day % validFiles.length;
      return validFiles[dayIndex];
    }
    return validFiles.first;
  }

  static DateTime _nextOccurrence(
    String hhmm, {
    int? restWeekday,
    bool afterToday = false,
  }) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 7;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, h, m);
    if (afterToday || !target.isAfter(now)) {
      target = DateTime(now.year, now.month, now.day + 1, h, m);
    }
    while (restWeekday != null && target.weekday == restWeekday) {
      target = target.add(const Duration(days: 1));
    }
    return target;
  }

  static String? nextSlotToday(AppSettings settings) {
    final today = todayIso();
    if (settings.lastCompletedCalendarDate == today) return null;
    if (settings.restDayWeekday != null && DateTime.now().weekday == settings.restDayWeekday) {
      return null;
    }
    final now = DateTime.now();
    for (final slot in settings.scheduledTimes) {
      final parts = slot.split(':');
      final h = int.tryParse(parts[0]) ?? 7;
      final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      final dt = DateTime(now.year, now.month, now.day, h, m);
      if (dt.isAfter(now)) return slot;
    }
    return null;
  }

  static int remainingMinutesToday(AppSettings settings) {
    final today = todayIso();
    if (settings.lastCompletedCalendarDate == today) return 0;
    final doneSec = settings.effectiveTodayFocusSeconds(today);
    final remSec = (settings.dailyTargetSeconds - doneSec).clamp(0, settings.dailyTargetSeconds);
    return (remSec / 60).ceil();
  }

  static Duration computeSleepDurationIfBedNow(String wakeTime) {
    final nextWake = _nextOccurrence(wakeTime);
    return nextWake.difference(DateTime.now());
  }

  static Future<void> _scheduleNotificationAt({
    required int id,
    required DateTime when,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
  }) async {
    if (!when.isAfter(DateTime.now())) return;
    final tzWhen = tz.TZDateTime.from(when.toUtc(), tz.UTC);
    await _notifications.zonedSchedule(
      id,
      title,
      body,
      tzWhen,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> scheduleMorningAlarm(
    AppSettings settings, {
    bool afterToday = false,
  }) async {
    final today = todayIso();
    final isTodayDone = afterToday ||
        settings.lastCompletedCalendarDate == today ||
        remainingMinutesToday(settings) <= 0;

    await NativeEngagementService.syncAlarmBootPreference(
      enabled: settings.alarmEnabled,
      wakeTime: settings.scheduledTimes.isNotEmpty
          ? settings.scheduledTimes.first
          : settings.wakeTime,
      scheduledLabel: settings.scheduledTimes.join(' · '),
    );

    // Clear legacy & previous slots cleanly (never stop an actively ringing alarm)
    Future<void> stopIfNotRinging(int id) async {
      try {
        if (await Alarm.isRinging(id)) return;
      } catch (_) {}
      await Alarm.stop(id);
    }

    await stopIfNotRinging(morningAlarmId);
    for (var i = 0; i < 4; i++) {
      await stopIfNotRinging(slotAlarmBaseId + i);
      await _notifications.cancel(slotNudgeBaseId + i);
    }

    if (!settings.alarmEnabled) {
      await stopIfNotRinging(catchupAlarmId);
      await _notifications.cancel(bedtimeReminderId);
      await _notifications.cancel(bedtimeFollowupId);
      await scheduleDailyCatchupNudges(settings, completedToday: isTodayDone);
      return;
    }

    final audioPath = _pickAudioPath(settings);
    final remMin = remainingMinutesToday(settings);
    final slots = settings.scheduledTimes.isNotEmpty
        ? settings.scheduledTimes.take(4).toList()
        : [settings.wakeTime];

    for (var i = 0; i < slots.length; i++) {
      final slot = slots[i];
      final targetDate = _nextOccurrence(
        slot,
        restWeekday: settings.restDayWeekday,
        afterToday: isTodayDone,
      );
      final isTodayTarget = targetDate.year == DateTime.now().year &&
          targetDate.month == DateTime.now().month &&
          targetDate.day == DateTime.now().day;
      final quotaText = isTodayTarget && remMin > 0 && remMin < settings.dailyTargetMinutes
          ? 'Il reste $remMin min sur ton objectif d’aujourd’hui (${settings.formattedDailyTarget}).'
          : 'Objectif fixe : ${settings.formattedDailyTarget}. Commence maintenant pour couper l’alarme.';

      // Never overwrite an alarm that is currently ringing
      var ringingThisSlot = false;
      try {
        ringingThisSlot = await Alarm.isRinging(slotAlarmBaseId + i);
      } catch (_) {}
      if (!ringingThisSlot) {
        await Alarm.set(
          alarmSettings: AlarmSettings(
            id: slotAlarmBaseId + i,
            dateTime: targetDate,
            assetAudioPath: audioPath,
            loopAudio: true,
            vibrate: true,
            volume: 1.0,
            fadeDuration: settings.alarmStyle == 'ramp10' ? 10.0 : 0.0,
            androidFullScreenIntent: true,
            notificationSettings: NotificationSettings(
              title: 'Teacher JARVIS · Créneau $slot',
              body: quotaText,
            ),
          ),
        );
      }

      final preReminder = targetDate.subtract(const Duration(minutes: 15));
      await _scheduleNotificationAt(
        id: slotNudgeBaseId + i,
        when: preReminder,
        channelId: 'jarvis_slots',
        channelName: 'Créneaux de session',
        title: 'Session dans 15 min ($slot)',
        body: quotaText,
      );
    }

    await scheduleBedtimeReminders(settings);
    await scheduleDailyCatchupNudges(settings, completedToday: isTodayDone);
  }

  static Future<void> scheduleBedtimeReminders(AppSettings settings) async {
    final parts = settings.bedtime.split(':');
    final h = int.tryParse(parts[0]) ?? 22;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30;
    final now = DateTime.now();
    var bed = DateTime(now.year, now.month, now.day, h, m);
    if (!bed.isAfter(now)) {
      bed = bed.add(const Duration(days: 1));
    }
    final reminderAt = bed.subtract(const Duration(minutes: 30));
    final followupAt = bed.subtract(const Duration(minutes: 15));
    final firstSlot = settings.scheduledTimes.isNotEmpty
        ? settings.scheduledTimes.first
        : settings.wakeTime;

    await _scheduleNotificationAt(
      id: bedtimeReminderId,
      when: reminderAt,
      channelId: 'jarvis_bedtime',
      channelName: 'Rappel de coucher',
      title: 'Prêt pour demain ? (1er créneau $firstSlot)',
      body: 'Objectif fixe ${settings.formattedDailyTarget}. Ouvre l’app pour vérifier ton alarme.',
    );

    await _scheduleNotificationAt(
      id: bedtimeFollowupId,
      when: followupAt,
      channelId: 'jarvis_bedtime',
      channelName: 'Relance coucher',
      title: 'Dernier rappel avant coucher',
      body: 'Vérifie le volume d’alarme pour démarrer à l’heure demain.',
    );
  }

  static Future<void> scheduleDailyCatchupNudges(
    AppSettings settings, {
    bool completedToday = false,
  }) async {
    final today = todayIso();
    final remMin = remainingMinutesToday(settings);
    if (completedToday || settings.lastCompletedCalendarDate == today || remMin <= 0) {
      await cancelDailyCatchupReminders();
      return;
    }

    final now = DateTime.now();
    final noon = DateTime(now.year, now.month, now.day, 13, 0);
    final evening = DateTime(now.year, now.month, now.day, 18, 30);

    if (noon.isAfter(now)) {
      await _scheduleNotificationAt(
        id: nudgeNoonId,
        when: noon,
        channelId: 'jarvis_nudges',
        channelName: 'Relances quota du jour',
        title: 'Quota du jour : $remMin min restantes',
        body: 'Avance sur ta session (${settings.formattedDailyTarget}/j). Sortie libre possible après ${settings.minExitPct}%.',
      );
    }

    if (evening.isAfter(now)) {
      await _scheduleNotificationAt(
        id: nudgeEveningId,
        when: evening,
        channelId: 'jarvis_nudges',
        channelName: 'Relances quota du jour',
        title: 'Dernière ligne droite · $remMin min restantes',
        body: 'Boucle ton objectif d’aujourd’hui (${settings.formattedDailyTarget}) avant le coucher.',
      );
    }

    // Smart catch-up alarm before bedtime with enough real minutes to finish
    var catchupRinging = false;
    try {
      catchupRinging = await Alarm.isRinging(catchupAlarmId);
    } catch (_) {}
    if (!catchupRinging) {
      await Alarm.stop(catchupAlarmId);
    }
    if (!catchupRinging && settings.eveningCatchupAlarm && settings.alarmEnabled) {
      final bedParts = settings.bedtime.split(':');
      final bh = int.tryParse(bedParts[0]) ?? 22;
      final bm = int.tryParse(bedParts.length > 1 ? bedParts[1] : '30') ?? 30;
      final bedToday = DateTime(now.year, now.month, now.day, bh, bm);
      final leadMin = (remMin + 15).clamp(45, 180);
      final catchTime = bedToday.subtract(Duration(minutes: leadMin));

      // Skip catchup alarm if user already has a scheduled slot within 30 min of catchTime
      final overlapsUserSlot = settings.scheduledTimes.any((slot) {
        final sp = slot.split(':');
        final sh = int.tryParse(sp[0]) ?? 7;
        final sm = int.tryParse(sp.length > 1 ? sp[1] : '0') ?? 0;
        final slotDt = DateTime(now.year, now.month, now.day, sh, sm);
        return (slotDt.difference(catchTime).inMinutes).abs() <= 30 && slotDt.isAfter(now);
      });

      if (catchTime.isAfter(now) && !overlapsUserSlot) {
        await Alarm.set(
          alarmSettings: AlarmSettings(
            id: catchupAlarmId,
            dateTime: catchTime,
            assetAudioPath: _pickAudioPath(settings),
            loopAudio: true,
            vibrate: true,
            volume: 1.0,
            fadeDuration: 8.0,
            androidFullScreenIntent: true,
            notificationSettings: NotificationSettings(
              title: 'Rattrapage quota · $remMin min restantes',
              body: 'Dernier créneau avant le coucher (${settings.bedtime}) pour boucler tes 100%.',
            ),
          ),
        );
      }
    }
  }

  static Future<void> schedulePostPartialExitReminder(AppSettings settings) async {
    final remMin = remainingMinutesToday(settings);
    if (remMin <= 0) {
      await cancelDailyCatchupReminders();
      await showPersistentSessionLockNotification(false);
      return;
    }

    await showPersistentSessionLockNotification(
      true,
      remainingMin: remMin,
      targetLabel: settings.formattedDailyTarget,
    );

    final now = DateTime.now();
    DateTime remindAt = now.add(Duration(minutes: settings.reminderDelayMinutes));

    // If the user has a scheduled slot today before remindAt, remind 10 min before that slot
    final nextSlot = nextSlotToday(settings);
    if (nextSlot != null) {
      final sp = nextSlot.split(':');
      final sh = int.tryParse(sp[0]) ?? 19;
      final sm = int.tryParse(sp.length > 1 ? sp[1] : '0') ?? 0;
      final preSlot = DateTime(now.year, now.month, now.day, sh, sm)
          .subtract(const Duration(minutes: 10));
      if (preSlot.isAfter(now) && preSlot.isBefore(remindAt)) {
        remindAt = preSlot;
      }
    }

    await _notifications.cancel(postExitReminderId);
    await _scheduleNotificationAt(
      id: postExitReminderId,
      when: remindAt,
      channelId: 'jarvis_post_exit',
      channelName: 'Reprise de session',
      title: 'Reprise Teacher JARVIS · $remMin min restantes',
      body: nextSlot != null
          ? 'Prochain créneau prévu à $nextSlot. Reviens compléter tes 100% du jour.'
          : 'Tu as fait ta première partie. Il te reste $remMin min pour valider la journée.',
    );

    await scheduleMorningAlarm(settings);
  }

  static Future<void> cancelDailyCatchupReminders() async {
    await Alarm.stop(catchupAlarmId);
    await _notifications.cancel(nudgeNoonId);
    await _notifications.cancel(nudgeEveningId);
    await _notifications.cancel(bedtimeFollowupId);
    await _notifications.cancel(postExitReminderId);
    await showPersistentSessionLockNotification(false);
  }

  static Future<bool> isAnyJarvisAlarmRinging() async {
    final ids = <int>[
      morningAlarmId,
      catchupAlarmId,
      for (var i = 0; i < 4; i++) slotAlarmBaseId + i,
    ];
    for (final id in ids) {
      try {
        if (await Alarm.isRinging(id)) return true;
      } catch (_) {}
    }
    return false;
  }

  static Future<void> restartAlarmImmediately(AppSettings settings) async {
    final alarmSettings = AlarmSettings(
      id: morningAlarmId,
      dateTime: DateTime.now().add(const Duration(seconds: 2)),
      assetAudioPath: _pickAudioPath(settings),
      loopAudio: true,
      vibrate: true,
      volume: 1.0,
      fadeDuration: settings.alarmStyle == 'ramp10' ? 10.0 : 0.0,
      androidFullScreenIntent: true,
      notificationSettings: NotificationSettings(
        title: 'Engagement non démarré',
        body: 'Atteins au moins ${settings.minExitPct}% de ta séance avant de quitter.',
      ),
    );
    await Alarm.set(alarmSettings: alarmSettings);
  }

  static Future<void> stopAlarm() async {
    await Alarm.stop(morningAlarmId);
    await Alarm.stop(catchupAlarmId);
    for (var i = 0; i < 4; i++) {
      await Alarm.stop(slotAlarmBaseId + i);
    }
  }

  static Future<void> emergencySnooze60Min(AppSettings settings) async {
    await stopAlarm();
    final target = DateTime.now().add(const Duration(minutes: 60));
    await Alarm.set(
      alarmSettings: AlarmSettings(
        id: morningAlarmId,
        dateTime: target,
        assetAudioPath: _pickAudioPath(settings),
        loopAudio: true,
        vibrate: true,
        volume: 1.0,
        fadeDuration: 5.0,
        androidFullScreenIntent: true,
        notificationSettings: const NotificationSettings(
          title: 'Reprise après pause urgence',
          body: 'Reviens démarrer ta session quand tu es en sécurité.',
        ),
      ),
    );
  }

  static Future<void> activateJokerForToday({
    required AppSettings settings,
    required String justification,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final today = todayIso();
    await db.insert('wake_log', {
      'date': today,
      'status': 'joker',
      'completedAt': DateTime.now().toIso8601String(),
      'restarts': 0,
      'note': justification.trim(),
    });
    final updated = settings.copyWith(
      jokersLeftThisMonth: (settings.jokersLeftThisMonth - 1).clamp(0, 5),
    );
    await DatabaseHelper.instance.saveSettings(updated);
    await stopAlarm();
    await cancelDailyCatchupReminders();
    await scheduleMorningAlarm(updated, afterToday: true);
  }

  static Future<void> showPersistentSessionLockNotification(
    bool show, {
    int? remainingMin,
    String? targetLabel,
  }) async {
    if (!show) {
      await _notifications.cancel(persistentSessionNotifId);
      return;
    }
    const androidDetails = AndroidNotificationDetails(
      'jarvis_daily_lock',
      'Session du jour',
      channelDescription: 'Suivi jusqu’à 100% de l’objectif quotidien',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
    );
    final title = remainingMin != null
        ? 'Objectif du jour · $remainingMin min restantes'
        : 'Session du jour en cours';
    final body = remainingMin != null && targetLabel != null
        ? 'Cible fixe : $targetLabel · Ouvre Teacher JARVIS pour boucler la journée.'
        : 'Progression sauvegardée · Ouvre Teacher JARVIS pour terminer.';
    await _notifications.show(
      persistentSessionNotifId,
      title,
      body,
      const NotificationDetails(android: androidDetails),
    );
  }

  static Future<AlarmHealthReport> runHealthCheck(AppSettings settings) async {
    final alarms = await Alarm.getAlarms();
    final armed = !settings.alarmEnabled ||
        alarms.any((a) =>
            (a.id >= slotAlarmBaseId && a.id < slotAlarmBaseId + 4) ||
            a.id == morningAlarmId);
    final notifGranted = await Permission.notification.isGranted;
    final batteryExempt = await NativeEngagementService.isIgnoringBatteryOptimizations();
    final volRatio = await NativeEngagementService.getAlarmVolumeRatio();
    final soundOk = settings.ringtoneFiles.isEmpty ||
        settings.ringtoneFiles.any((f) => File(f).existsSync());
    final nextWake = settings.scheduledTimes.isNotEmpty
        ? settings.scheduledTimes.first
        : settings.wakeTime;
    final sleepDur = computeSleepDurationIfBedNow(nextWake);

    return AlarmHealthReport(
      alarmArmed: armed,
      permissionsOk: notifGranted,
      batteryExempt: batteryExempt,
      volumeOk: volRatio >= 0.4,
      soundFileOk: soundOk,
      sleepIfBedNow: sleepDur,
    );
  }
}
