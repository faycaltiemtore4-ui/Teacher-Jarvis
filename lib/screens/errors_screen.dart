import 'package:flutter/material.dart';
import '../data/database_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/jarvis_ui.dart';

class ErrorsScreen extends StatefulWidget {
  const ErrorsScreen({super.key});

  @override
  State<ErrorsScreen> createState() => _ErrorsScreenState();
}

class _ErrorsScreenState extends State<ErrorsScreen> {
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await DatabaseHelper.instance.database;
    final list = await db.query('error_log', orderBy: 'date DESC');
    if (mounted) setState(() => _rows = list);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Journal d’erreurs (${_rows.length})')),
      body: _rows.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline, size: 48, color: AppTokens.successText(context)),
                    const SizedBox(height: 10),
                    Text(
                      'Aucune erreur enregistrée pour le moment.',
                      style: TextStyle(color: AppTokens.textSecondary(context)),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _rows.length,
              itemBuilder: (_, i) {
                final r = _rows[i];
                final ruleText = (r['ruleText'] as String?) ?? '';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            JarvisTag(
                              label: '${r['ruleTag'] ?? 'grammar'}',
                              bg: AppTokens.warningSoftBg(context),
                              fg: AppTokens.warningText(context),
                            ),
                            Text(
                              '${r['date'] ?? ''}',
                              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '✗ ${r['wrong']}',
                          style: TextStyle(
                            color: AppTokens.errorText(context),
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '✓ ${r['right']}',
                          style: TextStyle(
                            color: AppTokens.successText(context),
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        if (ruleText.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            ruleText,
                            style: TextStyle(fontSize: 13, color: AppTokens.textSecondary(context)),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
