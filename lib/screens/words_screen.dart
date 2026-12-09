import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../data/curriculum_loader.dart';
import '../data/database_helper.dart';
import '../models/models.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class WordsScreen extends StatefulWidget {
  final AppSettings settings;
  const WordsScreen({super.key, required this.settings});

  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen> {
  List<WordItem> _words = [];
  Set<String> _enrolledIds = {};
  String _filter = 'all';
  String _statusFilter = 'all'; // all | enrolled | new
  String _query = '';
  final _searchCtrl = TextEditingController();

  String _categoryLabel(String category) {
    const labels = {
      'all': 'Toutes',
      'expressions': 'Expressions',
      'linking': 'Connecteurs',
      'verbs': 'Verbes',
      'adjectives': 'Adjectifs',
      'prepositions': 'Prépositions',
      'electronics': 'Électronique',
      'telecoms': 'Télécoms',
      'city': 'Ville',
      'work': 'Travail',
      'daily-life': 'Vie courante',
      'nature': 'Nature',
      'animals': 'Animaux',
    };
    return labels[category] ?? category;
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final list = await CurriculumLoader.loadWords();
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('cards', columns: ['id'], where: 'type = ?', whereArgs: ['word']);
    final enrolled = rows.map((r) => r['id'] as String).toSet();
    if (mounted) {
      setState(() {
        _words = list;
        _enrolledIds = enrolled;
      });
    }
  }

  Future<void> _enrollWord(WordItem w) async {
    final cardId = 'word-${w.id}';
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'cards',
      {
        'id': cardId,
        'type': 'word',
        'front': w.chunk,
        'back': '${w.word} = ${w.translationFr}',
        'example': w.examples.isNotEmpty ? w.examples.first : w.chunk,
        'topic': w.category,
        'ruleTag': 'vocab',
        'ease': 2.5,
        'interval': 0,
        'reps': 0,
        'lapses': 0,
        'due': todayIso(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (mounted) {
      setState(() => _enrolledIds = {..._enrolledIds, cardId});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bloc "${w.chunk}" ajouté aux révisions SM-2')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final visible = _words.where((w) {
      if (_filter != 'all' && w.category != _filter) return false;
      final isEnrolled = _enrolledIds.contains('word-${w.id}');
      if (_statusFilter == 'enrolled' && !isEnrolled) return false;
      if (_statusFilter == 'new' && isEnrolled) return false;
      if (q.isNotEmpty) {
        final match = w.word.toLowerCase().contains(q) ||
            w.chunk.toLowerCase().contains(q) ||
            w.translationFr.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: Text('Vocabulaire & Blocs (${visible.length})')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Rechercher un mot, bloc ou traduction...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                for (final st in [
                  ('all', 'Tous'),
                  ('enrolled', 'En SM-2'),
                  ('new', 'À apprendre'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(st.$2),
                      selected: _statusFilter == st.$1,
                      onSelected: (_) => setState(() => _statusFilter = st.$1),
                    ),
                  ),
                const SizedBox(width: 4),
                for (final c in [
                  'all',
                  'expressions',
                  'linking',
                  'verbs',
                  'adjectives',
                  'prepositions',
                  'electronics',
                  'telecoms',
                  'city',
                  'work',
                  'daily-life',
                  'nature',
                  'animals'
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c == 'all' ? 'Catégorie : Toutes' : _categoryLabel(c)),
                      selected: _filter == c,
                      onSelected: (_) => setState(() => _filter = c),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      'Aucun mot ne correspond à ta recherche.',
                      style: TextStyle(color: AppTokens.textSecondary(context)),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: visible.length,
                    itemBuilder: (_, i) {
                      final w = visible[i];
                      final isEnrolled = _enrolledIds.contains('word-${w.id}');
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                w.word,
                                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            JarvisTag(
                                              label: w.level,
                                              bg: AppTokens.primarySoftBg(context),
                                              fg: primary,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          w.phonetic,
                                          style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.volume_up),
                                    onPressed: () => SpeechService.speak(w.chunk, rate: widget.settings.speechRate),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      isEnrolled ? Icons.check_circle : Icons.add_circle_outline,
                                      color: isEnrolled ? AppTokens.successText(context) : primary,
                                    ),
                                    tooltip: isEnrolled ? 'Déjà en révision SM-2' : 'Ajouter aux révisions SM-2',
                                    onPressed: isEnrolled ? null : () => _enrollWord(w),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                w.translationFr,
                                style: TextStyle(color: primary, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppTokens.subtleBg(context),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Bloc oral : "${w.chunk}"',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (final ex in w.examples)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Text(
                                    '• $ex',
                                    style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
