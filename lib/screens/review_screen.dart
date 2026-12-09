import 'package:flutter/material.dart';
import '../data/database_helper.dart';
import '../engine/srs_engine.dart';
import '../models/models.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class ReviewScreen extends StatefulWidget {
  final AppSettings settings;
  const ReviewScreen({super.key, required this.settings});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  List<SrsCard> _cards = [];
  int _idx = 0;
  bool _flipped = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final due = await DatabaseHelper.instance.getDueCards(limit: 20);
    if (mounted) {
      setState(() {
        _cards = due;
        _idx = 0;
        _flipped = false;
      });
    }
  }

  Future<void> _grade(int q) async {
    final c = _cards[_idx];
    final next = SrsEngine.gradeCard(c, q);
    final db = await DatabaseHelper.instance.database;
    await db.update('cards', next.toMap(), where: 'id = ?', whereArgs: [c.id]);
    await db.insert('review_log', {'cardId': c.id, 'date': todayIso(), 'quality': q});
    if (!mounted) return;
    setState(() {
      _flipped = false;
      _idx += 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Révision libre SM-2')),
      body: _idx >= _cards.length
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline, size: 52, color: AppTokens.successText(context)),
                    const SizedBox(height: 12),
                    const Text(
                      'Aucune carte à réviser pour aujourd’hui.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(onPressed: _load, child: const Text('Actualiser')),
                  ],
                ),
              ),
            )
          : Builder(
              builder: (_) {
                final card = _cards[_idx];
                final isErrorCard = card.type == 'error';
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          JarvisTag(
                            label: isErrorCard ? 'Erreur suivie' : 'Vocabulaire',
                            bg: isErrorCard ? AppTokens.warningSoftBg(context) : AppTokens.primarySoftBg(context),
                            fg: isErrorCard ? AppTokens.warningText(context) : primary,
                          ),
                          Text(
                            'Révision ${_idx + 1} / ${_cards.length}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => setState(() => _flipped = !_flipped),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Column(
                                  key: ValueKey('${card.id}-$_flipped'),
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    IconButton.filledTonal(
                                      icon: const Icon(Icons.volume_up),
                                      onPressed: () => SpeechService.speak(
                                        isErrorCard ? card.back : card.front,
                                        rate: widget.settings.speechRate,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      card.front,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                                    ),
                                    if (_flipped) ...[
                                      const Divider(height: 30),
                                      Text(
                                        card.back,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                          color: AppTokens.successText(context),
                                        ),
                                      ),
                                      if (card.example.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: AppTokens.subtleBg(context),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            card.example,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                                          ),
                                        ),
                                      ],
                                    ] else
                                      Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: Text(
                                          'Touche pour voir la réponse',
                                          style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_flipped)
                        Row(
                          children: [
                            for (final item in [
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
                                      backgroundColor: item.bg,
                                      foregroundColor: item.fg,
                                      side: BorderSide(color: item.fg.withValues(alpha: 0.35)),
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                                    ),
                                    onPressed: () => _grade(item.q),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(item.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                        Text('${SrsEngine.previewIntervalDays(card, item.q)} j',
                                            style: const TextStyle(fontSize: 11)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        )
                      else
                        ElevatedButton(
                          onPressed: () => setState(() => _flipped = true),
                          child: const Text('Afficher la réponse'),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
