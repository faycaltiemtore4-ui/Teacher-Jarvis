import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/database_helper.dart';
import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class ChatScreen extends StatefulWidget {
  final AppSettings settings;
  const ChatScreen({super.key, required this.settings});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  bool _loading = false;
  bool _listening = false;
  bool _oralMode = true;
  String? _activeMission;
  String _activeMissionTitle = 'Libre';

  static const _missions = <Map<String, String>>[
    {
      'title': 'Libre',
      'prompt': '',
      'opening': 'What topic or project would you like to talk about today?',
    },
    {
      'title': 'Bug capteur',
      'prompt': 'You are a lab supervisor asking why the LoRa node stopped sending packets. Ask what happened yesterday (past-irregular) and what they suggest (suggest-ing).',
      'opening': 'The rooftop LoRa node went offline last night. What happened when you checked it?',
    },
    {
      'title': 'Questions polies',
      'prompt': 'You work at a help desk. Help the learner practice polite indirect questions (Could you tell me..., Do you know where...).',
      'opening': 'Hello! Welcome to the support desk. What would you like to ask me today?',
    },
    {
      'title': 'Rapport projet',
      'prompt': 'You are a project teammate reviewing a prototype. Ask the learner to explain advantages using conditional-1 (If..., will...) or although/therefore.',
      'opening': 'Thanks for joining the check-in! What will happen if we upgrade this system?',
    },
  ];

  @override
  void initState() {
    super.initState();
    _selectMission(_missions.first);
  }

  @override
  void dispose() {
    SpeechService.stopListening();
    _ctrl.dispose();
    super.dispose();
  }

  void _selectMission(Map<String, String> m) {
    setState(() {
      _activeMissionTitle = m['title']!;
      _activeMission = m['prompt']!.isEmpty ? null : m['prompt'];
      _messages.clear();
      _messages.add({
        'role': 'assistant',
        'content': 'Hi ${widget.settings.userName}! ${m['opening']!}',
        'corrections': <JarvisCorrection>[],
      });
    });
  }

  void _checkAndRecordB1PatternUsage(String text, List<JarvisCorrection> corrections) {
    final lower = text.toLowerCase();
    final errTags = corrections.map((c) => c.ruleTag).toSet();
    final patterns = {
      'past-irregular': RegExp(r'\b(went|took|saw|made|built|found|sent)\b'),
      'conditional-1': RegExp(r'\bif\b.*\bwill\b'),
      'indirect-question': RegExp(r'\b(could you tell me|do you know|i wonder)\b'),
      'relative-pronoun': RegExp(r'\b(which|who|where)\b'),
      'i-wish': RegExp(r'\bi wish\b'),
      'past-perfect': RegExp(r'\bhad\s+(already\s+)?\w+(ed|en|t)\b'),
      'suggest-ing': RegExp(r'\bsuggest\s+\w+ing\b'),
    };
    for (final entry in patterns.entries) {
      if (entry.value.hasMatch(lower) && !errTags.contains(entry.key)) {
        DatabaseHelper.instance.recordRuleProductionSuccess(
          ruleTag: entry.key,
          sampleText: text,
        );
      }
    }
  }

  Future<void> _send() async {
    final txt = _ctrl.text.trim();
    if (txt.isEmpty || _loading) return;
    _ctrl.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': txt, 'corrections': <JarvisCorrection>[]});
      _loading = true;
    });

    try {
      final diag = await DatabaseHelper.instance.getLatestDiagnostics();
      final payload = _messages
          .map((m) => {'role': m['role'] as String, 'content': m['content'] as String})
          .toList();
      final res = await AiService.chat(
        messages: payload,
        learnerLevel: widget.settings.currentLevel,
        goal: widget.settings.goal,
        userName: widget.settings.userName,
        dayNumber: widget.settings.currentDay,
        roleplayScenario: _activeMission,
        weakTags: diag.weakTags,
      );

      for (final c in res.corrections) {
        await DatabaseHelper.instance.addErrorAndCard(
          wrong: c.wrong,
          right: c.right,
          ruleTag: c.ruleTag,
          ruleFr: c.ruleFr,
          topic: 'chat',
        );
      }
      _checkAndRecordB1PatternUsage(txt, res.corrections);

      final db = await DatabaseHelper.instance.database;
      await db.insert('chat_sessions', {
        'id': 'chat-${DateTime.now().millisecondsSinceEpoch}',
        'date': todayIso(),
        'messagesJson': jsonEncode(payload),
        'correctionsCount': res.corrections.length,
      });

      if (mounted) {
        setState(() {
          _messages[_messages.length - 1]['corrections'] = res.corrections;
          _messages.add({'role': 'assistant', 'content': res.reply, 'corrections': <JarvisCorrection>[]});
        });
      }
      if (_oralMode) {
        await SpeechService.speak(res.reply, rate: widget.settings.speechRate);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return Column(
      children: [
        AppBar(
          title: Row(
            children: const [
              JarvisAvatar(size: 30, happy: true),
              SizedBox(width: 10),
              Expanded(child: Text('Jarvis · Tuteur & Missions', overflow: TextOverflow.ellipsis)),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () => setState(() => _oralMode = !_oralMode),
              icon: Icon(_oralMode ? Icons.volume_up : Icons.volume_off, size: 18),
              label: Text(_oralMode ? 'Oral auto' : 'Écrit'),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              for (final m in _missions)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(m['title']!),
                    selected: _activeMissionTitle == m['title'],
                    onSelected: (_) => _selectMission(m),
                  ),
                ),
            ],
          ),
        ),
        if (_activeMission != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTokens.primarySoftBg(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.flag_outlined, size: 16, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mission active : $_activeMissionTitle · Niveau ${widget.settings.currentLevel}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: primary),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length + (_loading ? 1 : 0),
            itemBuilder: (_, i) {
              if (_loading && i == _messages.length) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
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
                          'Jarvis rédige…',
                          style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final m = _messages[i];
              final isUser = m['role'] == 'user';
              final corrs = m['corrections'] as List<JarvisCorrection>;
              return Align(
                alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
                  child: Column(
                    crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isUser ? primary : AppTokens.cardBg(context),
                          borderRadius: BorderRadius.circular(14),
                          border: isUser ? null : Border.all(color: AppTokens.border(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m['content'] as String,
                              style: TextStyle(
                                color: isUser ? onPrimary : AppTokens.textPrimary(context),
                                fontSize: 14,
                              ),
                            ),
                            if (!isUser) ...[
                              const SizedBox(height: 4),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 26),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.volume_up, size: 16),
                                label: const Text('Écouter', style: TextStyle(fontSize: 12)),
                                onPressed: () => SpeechService.speak(
                                  m['content'] as String,
                                  rate: widget.settings.speechRate,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      for (final c in corrs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: JarvisCorrectionCard(correction: c),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: BoxDecoration(
            color: AppTokens.cardBg(context),
            border: Border(top: BorderSide(color: AppTokens.border(context))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  enabled: !_loading,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'Écris ou dicte en anglais...',
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                icon: Icon(
                  _listening ? Icons.mic_off : Icons.mic,
                  color: _listening ? AppTokens.errorText(context) : primary,
                ),
                onPressed: _loading
                    ? null
                    : () async {
                        if (_listening) {
                          await SpeechService.stopListening();
                          if (mounted) setState(() => _listening = false);
                        } else {
                          setState(() => _listening = true);
                          final started = await SpeechService.startListening(
                            onResult: (txt) {
                              if (!mounted) return;
                              setState(() {
                                _ctrl.text = txt;
                                _listening = false;
                              });
                            },
                            onStopped: () {
                              if (mounted && _listening) setState(() => _listening = false);
                            },
                          );
                          if (!started && mounted) {
                            setState(() => _listening = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Micro indisponible ou permission refusée.')),
                            );
                          }
                        }
                      },
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                icon: const Icon(Icons.send_rounded),
                onPressed: _loading ? null : _send,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
