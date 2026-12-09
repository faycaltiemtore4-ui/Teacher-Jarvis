import 'dart:async';
import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'data/database_helper.dart';
import 'models/models.dart';
import 'services/alarm_service.dart';
import 'theme/app_theme.dart';
import 'screens/placement_screen.dart';
import 'screens/home_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/progress_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/session_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JarvisAlarmService.init();
  runApp(const TeacherJarvisApp());
}

class TeacherJarvisApp extends StatefulWidget {
  const TeacherJarvisApp({super.key});

  @override
  State<TeacherJarvisApp> createState() => _TeacherJarvisAppState();
}

class _TeacherJarvisAppState extends State<TeacherJarvisApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<AlarmSettings>? _alarmSub;
  AppSettings? _settings;
  ActiveSessionState? _unfinishedSession;
  int _tabIndex = 0;
  bool _alarmTriggered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState();
    _alarmSub = Alarm.ringStream.stream.listen((alarmSettings) {
      _activateAlarmScreen();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _alarmSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncRingingState();
    }
  }

  void _activateAlarmScreen() {
    if (!mounted) return;
    setState(() => _alarmTriggered = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    });
  }

  Future<void> _syncRingingState() async {
    final ringing = await JarvisAlarmService.isAnyJarvisAlarmRinging();
    if (ringing) {
      _activateAlarmScreen();
    }
  }

  Future<void> _loadState() async {
    final s = await DatabaseHelper.instance.getSettings();
    final unfinished = await DatabaseHelper.instance.getActiveSession();
    final ringingNow = await JarvisAlarmService.isAnyJarvisAlarmRinging();

    if (!ringingNow && !_alarmTriggered) {
      await JarvisAlarmService.scheduleMorningAlarm(s);
    }

    if (mounted) {
      setState(() {
        _settings = s;
        _unfinishedSession = unfinished;
        if (ringingNow) {
          _alarmTriggered = true;
        }
      });
      if (ringingNow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigatorKey.currentState?.popUntil((route) => route.isFirst);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    if (s == null) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Teacher JARVIS',
      debugShowCheckedModeBanner: false,
      theme: AppTokens.lightTheme(),
      darkTheme: AppTokens.darkTheme(),
      themeMode: s.themeMode == 'dark' ? ThemeMode.dark : ThemeMode.light,
      home: _buildRoot(s),
    );
  }

  Widget _buildRoot(AppSettings s) {
    if (!s.placementDone) {
      return PlacementScreen(
        settings: s,
        onCompleted: _loadState,
      );
    }

    if (_unfinishedSession != null) {
      final r = _unfinishedSession!;
      return SessionScreen(
        settings: s,
        durationMinutes: s.dailyTargetMinutes,
        isSurvivalFloor: false,
        alarmTriggered: r.alarmTriggered || _alarmTriggered,
        resumeState: r,
        onCompleted: () async {
          if (mounted) setState(() => _alarmTriggered = false);
          await _loadState();
        },
      );
    }

    if (_alarmTriggered) {
      return SessionScreen(
        settings: s,
        durationMinutes: s.dailyTargetMinutes,
        alarmTriggered: true,
        onCompleted: () async {
          if (mounted) setState(() => _alarmTriggered = false);
          await _loadState();
        },
      );
    }

    final screens = [
      Builder(
        builder: (innerContext) => HomeScreen(
          settings: s,
          onRefresh: _loadState,
          onOpenSettings: () => Navigator.of(innerContext).push(
            MaterialPageRoute(
              builder: (_) => SettingsScreen(
                settings: s,
                onUpdated: _loadState,
              ),
            ),
          ),
        ),
      ),
      ChatScreen(settings: s),
      ProgressScreen(settings: s, onRefresh: _loadState),
    ];

    final currentIdx = _tabIndex.clamp(0, screens.length - 1);

    return Scaffold(
      body: SafeArea(child: screens[currentIdx]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIdx,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Parcours'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Parler'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Bilan'),
        ],
      ),
    );
  }
}
