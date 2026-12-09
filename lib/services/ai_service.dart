import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class ChatAiResponse {
  final String reply;
  final List<JarvisCorrection> corrections;

  ChatAiResponse({required this.reply, required this.corrections});
}

class ProductionEvalResult {
  final String recast;
  final String praiseFr;
  final bool usedMustWords;
  final bool usedTargetRule;
  final List<JarvisCorrection> corrections;

  ProductionEvalResult({
    required this.recast,
    required this.praiseFr,
    required this.usedMustWords,
    required this.usedTargetRule,
    required this.corrections,
  });
}

class SessionDialogueResult {
  final String reply;
  final String recast;
  final String praiseFr;
  final List<JarvisCorrection> corrections;
  final bool sessionComplete;
  final bool usedTargetRule;

  SessionDialogueResult({
    required this.reply,
    required this.recast,
    required this.praiseFr,
    required this.corrections,
    required this.sessionComplete,
    required this.usedTargetRule,
  });
}

class PlacementEvalResult {
  final String feedbackFr;
  final double levelShift;
  final int scoreAccuracy;
  final int scoreVocab;
  final int scoreClarity;
  final List<JarvisCorrection> corrections;

  PlacementEvalResult({
    required this.feedbackFr,
    required this.levelShift,
    required this.scoreAccuracy,
    required this.scoreVocab,
    required this.scoreClarity,
    required this.corrections,
  });
}

/// Pluggable AiService supporting Groq (Llama) or Gemini via --dart-define
class AiService {
  static const String _provider = String.fromEnvironment('AI_PROVIDER', defaultValue: 'groq');
  static const String _groqKey = String.fromEnvironment('GROQ_API_KEY');
  static const String _geminiKey = String.fromEnvironment('GEMINI_API_KEY');

  static String _buildJarvisSystemPrompt(
    String level,
    String goal, {
    String userName = 'Apprenant',
    String? focusWord,
    String? roleplayScenario,
    int? dayNumber,
    String? dailyTheme,
    List<String> weakTags = const [],
  }) {
    final safeName = userName.trim().isEmpty ? 'the learner' : userName.trim();
    final topicPref = goal == 'general'
        ? 'daily life, work, and travel'
        : goal == 'telecom'
            ? 'electronics, IoT, telecoms, and technical projects'
            : 'daily life, work, projects, electronics, IoT, and telecoms';
    final profileDesc = goal == 'general'
        ? 'a French-speaking learner'
        : 'a French-speaking learner interested in science, tech, or projects';
    final wordRule = focusWord != null
        ? '\nFocus strictly on quizzing the word "$focusWord" with one short fill-in or prompt.'
        : '';
    final roleRule = roleplayScenario != null
        ? '\nROLEPLAY MISSION: $roleplayScenario Stay in role, guide $safeName gently, and push them to answer in 1-2 clear English sentences.'
        : '';
    final missionRule = dailyTheme != null
        ? '\n- Today is Day ${dayNumber ?? 1} ("$dailyTheme"). Naturally encourage $safeName to reuse this theme.'
        : '';
    final weakRule = weakTags.isNotEmpty && focusWord == null
        ? '\n- Learner priority gaps from placement test: ${weakTags.take(5).join(", ")}. Naturally weave practice of these rules into your follow-up questions.'
        : '';
    return '''You are Jarvis, a friendly young English tutor with clear glasses. The learner is $safeName, $profileDesc at level $level moving to B1.
Rules:
- Answer in simple English ($level). Keep replies under 40 words, then ask ONE follow-up question.
- Never judge. If the learner makes mistakes, repeat their idea correctly (recast) and report at most 2 corrections per turn.
- Explain each rule in one short sentence in French (ruleFr).
- Assign a concise lowercase ruleTag (e.g. "past-irregular", "conditional-1", "indirect-question", "relative-pronoun", "i-wish", "past-perfect", "suggest-ing", "french-trap-agree").
- If the learner writes in French, gently ask them to try in English and give a short hint.
- Prefer topics from $topicPref.$missionRule$weakRule$wordRule$roleRule
- Output ONLY valid JSON: {"reply": string, "corrections": [{"wrong", "right", "ruleTag", "ruleFr"}]}. No markdown.''';
  }

  static const List<String> _preferredGroqModels = [
    'llama-3.3-70b-versatile',
    'meta-llama/llama-4-scout-17b-16e-instruct',
    'meta-llama/llama-4-maverick-17b-128e-instruct',
    'llama-3.1-8b-instant',
    'openai/gpt-oss-120b',
    'openai/gpt-oss-20b',
    'qwen/qwen3-32b',
    'gemma2-9b-it',
  ];

  static String? _cachedGroqModel;

  static String _extractJsonSlice(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .trim()
        .replaceAll(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*```$', caseSensitive: false), '');
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start != -1 && end > start) {
      return cleaned.substring(start, end + 1);
    }
    return cleaned;
  }

  static String _extractErrorMsg(String rawBody) {
    try {
      final parsed = jsonDecode(rawBody);
      if (parsed is Map && parsed['error'] is Map && (parsed['error'] as Map)['message'] != null) {
        return (parsed['error'] as Map)['message'].toString();
      }
    } catch (_) {}
    return rawBody;
  }

  static Future<List<String>> _discoverGroqModels() async {
    final candidates = <String>[
      if (_cachedGroqModel != null) _cachedGroqModel!,
    ];
    try {
      final res = await http
          .get(
            Uri.parse('https://api.groq.com/openai/v1/models'),
            headers: {'Authorization': 'Bearer $_groqKey'},
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final data = (body['data'] as List<dynamic>? ?? []);
        final excluded = ['whisper', 'guard', 'tts', 'orpheus', 'playai', 'safeguard', 'embed'];
        final active = data
            .map((e) => (e as Map)['id']?.toString() ?? '')
            .where((id) => id.isNotEmpty && !excluded.any((ex) => id.toLowerCase().contains(ex)))
            .toList();
        for (final pref in _preferredGroqModels) {
          if (active.contains(pref) && !candidates.contains(pref)) {
            candidates.add(pref);
          }
        }
        for (final id in active) {
          if (!candidates.contains(id)) candidates.add(id);
        }
      }
    } catch (_) {
      // Fall back to static preference list
    }
    for (final pref in _preferredGroqModels) {
      if (!candidates.contains(pref)) candidates.add(pref);
    }
    return candidates;
  }

  static Future<String> _callRawJson(String systemPrompt, List<Map<String, String>> messages) async {
    if (_provider == 'gemini') {
      if (_geminiKey.isEmpty) {
        throw Exception('Clé GEMINI_API_KEY manquante (--dart-define=GEMINI_API_KEY=...).');
      }
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_geminiKey',
      );
      final contents = messages
          .map((m) => {
                'role': m['role'] == 'assistant' ? 'model' : 'user',
                'parts': [
                  {'text': m['content']}
                ],
              })
          .toList();
      final res = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': {
                'parts': [
                  {'text': systemPrompt}
                ]
              },
              'contents': contents,
              'generationConfig': {'responseMimeType': 'application/json'},
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 400) {
        throw Exception('Erreur Gemini (${res.statusCode}) : ${_extractErrorMsg(res.body)}');
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final candidatesList = body['candidates'] as List<dynamic>? ?? const [];
      if (candidatesList.isEmpty) {
        throw Exception('Réponse Gemini vide.');
      }
      final content = (candidatesList.first as Map)['content'] as Map?;
      final parts = (content?['parts'] as List<dynamic>?) ?? const [];
      final text = parts.isNotEmpty ? (parts.first as Map)['text']?.toString() : null;
      if (text == null || text.isEmpty) {
        throw Exception('Réponse Gemini incomplète.');
      }
      return _extractJsonSlice(text);
    } else {
      if (_groqKey.isEmpty) {
        throw Exception('Clé GROQ_API_KEY manquante (--dart-define=GROQ_API_KEY=...).');
      }
      final isXai = _groqKey.startsWith('xai-');
      final uri = Uri.parse(
        isXai
            ? 'https://api.x.ai/v1/chat/completions'
            : 'https://api.groq.com/openai/v1/chat/completions',
      );
      final candidates = isXai
          ? ['grok-3-mini', 'grok-3-mini-fast', 'grok-3', 'grok-2-latest']
          : await _discoverGroqModels();
      int lastCode = 500;
      String lastError = '';

      for (final model in candidates) {
        for (final useJsonMode in [true, false]) {
          final payload = <String, dynamic>{
            'model': model,
            'messages': [
              {'role': 'system', 'content': '$systemPrompt\nReturn ONLY valid JSON.'},
              ...messages,
            ],
          };
          if (useJsonMode) {
            payload['response_format'] = {'type': 'json_object'};
          }
          final res = await http
              .post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $_groqKey',
                },
                body: jsonEncode(payload),
              )
              .timeout(const Duration(seconds: 25));
          if (res.statusCode < 400) {
            final body = jsonDecode(res.body) as Map<String, dynamic>;
            final choices = body['choices'] as List<dynamic>? ?? const [];
            String? content;
            if (choices.isNotEmpty) {
              final message = (choices.first as Map)['message'] as Map?;
              content = message?['content']?.toString();
            }
            if (content == null || content.trim().isEmpty) {
              continue;
            }
            _cachedGroqModel = model;
            return _extractJsonSlice(content);
          }
          lastCode = res.statusCode;
          lastError = _extractErrorMsg(res.body);
          final errLower = lastError.toLowerCase();
          if (res.statusCode == 401 || res.statusCode == 403) {
            throw Exception('Clé API invalide (${res.statusCode})');
          }
          if (useJsonMode && (errLower.contains('response_format') || errLower.contains('json_validate_failed'))) {
            continue;
          }
          if (res.statusCode == 404 ||
              res.statusCode == 429 ||
              errLower.contains('model_not_found') ||
              errLower.contains('does not exist') ||
              errLower.contains('decommissioned') ||
              errLower.contains('rate_limit') ||
              errLower.contains('not supported')) {
            break;
          }
          throw Exception('Erreur API ($lastCode) : $lastError');
        }
      }
      throw Exception('Aucun modèle disponible pour cette clé ($lastCode : $lastError).');
    }
  }

  static Future<ChatAiResponse> chat({
    required List<Map<String, String>> messages,
    required String learnerLevel,
    required String goal,
    String userName = 'Apprenant',
    String? focusWord,
    String? roleplayScenario,
    int? dayNumber,
    String? dailyTheme,
    List<String> weakTags = const [],
  }) async {
    final raw = await _callRawJson(
      _buildJarvisSystemPrompt(
        learnerLevel,
        goal,
        userName: userName,
        focusWord: focusWord,
        roleplayScenario: roleplayScenario,
        dayNumber: dayNumber,
        dailyTheme: dailyTheme,
        weakTags: weakTags,
      ),
      messages,
    );
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final corrList = (decoded['corrections'] as List<dynamic>? ?? [])
        .map((e) => JarvisCorrection.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return ChatAiResponse(
      reply: (decoded['reply'] as String?) ?? 'Good try! Tell me more.',
      corrections: corrList,
    );
  }

  static Future<ProductionEvalResult> evaluateProduction({
    required String prompt,
    required String responseText,
    required String learnerLevel,
    required List<String> mustUseWords,
    String userName = 'Apprenant',
    String? targetRuleTag,
  }) async {
    final safeName = userName.trim().isEmpty ? 'the learner' : userName.trim();
    final targetRule = targetRuleTag ?? 'general grammar';
    final sys = '''You are Jarvis evaluating $safeName's daily session production ($learnerLevel).
Check:
1. Provide a clean natural recast in English ("recast").
2. Give 1 encouraging sentence in French ("praiseFr"), never shaming.
3. "usedMustWords": true if response reasonably uses ${mustUseWords.join(", ")}.
4. "usedTargetRule": true if response correctly demonstrates "$targetRule".
5. Up to 2 concrete corrections [{"wrong", "right", "ruleTag", "ruleFr"}].
Return ONLY valid JSON:
{"recast": string, "praiseFr": string, "usedMustWords": boolean, "usedTargetRule": boolean, "corrections": [...]}''';
    final raw = await _callRawJson(sys, [
      {'role': 'user', 'content': 'Prompt: $prompt\nResponse: $responseText'}
    ]);
    final d = jsonDecode(raw) as Map<String, dynamic>;
    return ProductionEvalResult(
      recast: (d['recast'] as String?) ?? responseText,
      praiseFr: (d['praiseFr'] as String?) ?? 'Belle production !',
      usedMustWords: d['usedMustWords'] == true,
      usedTargetRule: d['usedTargetRule'] == true,
      corrections: (d['corrections'] as List<dynamic>? ?? [])
          .map((e) => JarvisCorrection.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  static Future<SessionDialogueResult> sessionDialogue({
    required List<Map<String, String>> messages,
    required int turnNumber,
    required String learnerLevel,
    required String goal,
    String userName = 'Apprenant',
    required int dayNumber,
    required String dailyTheme,
    required List<String> targetWords,
    required String targetRuleTag,
  }) async {
    final safeName = userName.trim().isEmpty ? 'the learner' : userName.trim();
    final isFinal = turnNumber >= 3;
    final replyInstruction = isFinal
        ? 'A warm 1-2 sentence English closing remark congratulating $safeName on completing the 3 turns.'
        : 'A brief (<35 words) English reply reacting and asking one engaging follow-up question on "$dailyTheme", encouraging full spoken sentences.';
    final completionValue = isFinal ? 'true' : 'false';
    final sys = '''You are Jarvis, an encouraging English speaking coach in a mandatory 3-turn session dialogue with $safeName (CEFR $learnerLevel, goal: $goal).
Day $dayNumber theme: "$dailyTheme". Target words: ${targetWords.join(", ")}.
User turn $turnNumber of 3.
Rules:
1. "recast": preserve the learner's meaning and give one natural English version of their latest reply. Accept valid alternative wording; do not treat a different valid sentence as an error.
2. "praiseFr": 1 specific, encouraging French sentence that names something the learner communicated successfully.
3. "reply": $replyInstruction
4. "corrections": at most 2 high-value corrections [{"wrong", "right", "ruleTag", "ruleFr"}]. Correct meaning-blocking errors first, then today's target. Avoid correcting acceptable informal variants. Explain briefly in French.
5. "usedTargetRule": true only when the latest reply correctly demonstrates "$targetRuleTag"; otherwise false. Do not infer mastery from having no errors.
6. "sessionComplete": $completionValue.
Return ONLY valid JSON:
{"reply": string, "recast": string, "praiseFr": string, "usedTargetRule": boolean, "sessionComplete": boolean, "corrections": [...]}''';
    final raw = await _callRawJson(sys, messages);
    final d = jsonDecode(raw) as Map<String, dynamic>;
    final lastUser = messages.lastWhere((m) => m['role'] == 'user', orElse: () => {'content': ''})['content'] ?? '';
    return SessionDialogueResult(
      reply: (d['reply'] as String?) ??
          (isFinal
              ? 'Great job $safeName! Three solid turns today.'
              : 'Interesting point! Can you give a concrete example?'),
      recast: (d['recast'] as String?) ?? lastUser,
      praiseFr: (d['praiseFr'] as String?) ?? 'Belle réponse ! On continue.',
      corrections: (d['corrections'] as List<dynamic>? ?? [])
          .map((e) => JarvisCorrection.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      sessionComplete: isFinal || d['sessionComplete'] == true,
      usedTargetRule: d['usedTargetRule'] == true,
    );
  }

  static Future<PlacementEvalResult> evaluatePlacement({
    required String writing,
    required String adaptiveLevel,
    required String goal,
    String userName = 'Apprenant',
  }) async {
    final safeName = userName.trim().isEmpty ? 'the learner' : userName.trim();
    final sys = '''Evaluate $safeName's 2-3 English sentences (adaptive level $adaptiveLevel, goal $goal).
Return ONLY JSON:
{"feedbackFr": string, "levelShift": -0.5|0|0.5, "scoreAccuracy": int, "scoreVocab": int, "scoreClarity": int, "corrections": [{"wrong","right","ruleTag","ruleFr"}]}''';
    final raw = await _callRawJson(sys, [
      {'role': 'user', 'content': writing}
    ]);
    final d = jsonDecode(raw) as Map<String, dynamic>;
    return PlacementEvalResult(
      feedbackFr: (d['feedbackFr'] as String?) ?? 'Bien joué pour ce premier jet !',
      levelShift: (d['levelShift'] as num?)?.toDouble() ?? 0.0,
      scoreAccuracy: (d['scoreAccuracy'] as int?) ?? 65,
      scoreVocab: (d['scoreVocab'] as int?) ?? 65,
      scoreClarity: (d['scoreClarity'] as int?) ?? 70,
      corrections: (d['corrections'] as List<dynamic>? ?? [])
          .map((e) => JarvisCorrection.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  static Future<bool> validatePauseJustification({
    required String reason,
    required String text,
  }) async {
    if (text.trim().length < 8) return false;
    try {
      final raw = await _callRawJson(
        'Check if this pause justification is genuine and specific (reject vague excuses like "rien", "truc", "test"). Return JSON {"accepted": boolean}.',
        [
          {'role': 'user', 'content': 'Reason: $reason\nText: $text'}
        ],
      );
      final d = jsonDecode(raw) as Map<String, dynamic>;
      return d['accepted'] == true;
    } catch (_) {
      return text.trim().length >= 10;
    }
  }
}
