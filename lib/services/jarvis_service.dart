
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/vocabulary_word.dart';
import '../models/sentence_explanation.dart';

class JarvisService {
  

  // --------------------------------------------------
  // 1. COMMUNICATION AVEC GROQ
  // --------------------------------------------------

  Future<String> _askJarvis(
      String prompt, {
        bool jsonResponse = false,
      }) async {
    if (_apiKey.trim().isEmpty ||
        _apiKey == 'COLLE_TA_NOUVELLE_CLE_ICI') {
      throw Exception('Clé API Groq non configurée.');
    }

    late http.Response response;

    try {
      response = await _client
          .post(
        Uri.parse(_endpoint),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': _model,
          'messages': [
            {
              'role': 'system',
              'content': '''
Tu es Teacher JARVIS, un professeur d'anglais patient,
bienveillant et spécialisé dans l'enseignement aux francophones débutants.

TES PRINCIPES :
- Tu expliques toujours en français simple.
- Tu enseignes progressivement, sans surcharger l'apprenant.
- Tu privilégies les exemples de la vie quotidienne.
- Tu distingues toujours la traduction littérale du sens naturel.
- Tu ne fabriques jamais une règle grammaticale.
- Tu encourages l'apprenant sans le juger.
- Tu adaptes tes explications à un niveau débutant.
'''.trim(),
            },
            {
              'role': 'user',
              'content': prompt,
            },
          ],
          'temperature': jsonResponse ? 0.2 : 0.4,
          'max_completion_tokens': 3000,
          if (jsonResponse)
            'response_format': {'type': 'json_object'},
        }),
      )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw Exception(
        'JARVIS met trop de temps à répondre. Réessaie.',
      );
    } on http.ClientException {
      throw Exception(
        'Impossible de contacter Groq. Vérifie ta connexion Internet.',
      );
    } catch (_) {
      throw Exception(
        'Une erreur est survenue pendant la communication avec JARVIS.',
      );
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Erreur Groq (${response.statusCode}). '
            'Vérifie ta clé API et ta configuration.',
      );
    }

    try {
      final data = jsonDecode(response.body);

      final content = data['choices'][0]['message']['content'];

      if (content == null || content.toString().trim().isEmpty) {
        throw const FormatException('Réponse vide.');
      }

      return content.toString().trim();
    } catch (_) {
      throw Exception(
        'JARVIS a renvoyé une réponse illisible.',
      );
    }
  }

  // --------------------------------------------------
  // 2. ANALYSER UNE PHRASE ANGLAISE
  // --------------------------------------------------

  Future<SentenceExplanation> explainSentence(
      String sentence,
      ) async {
    final cleanSentence = sentence.trim();

    if (cleanSentence.isEmpty) {
      throw ArgumentError(
        'La phrase ne peut pas être vide.',
      );
    }

    final prompt = '''
Tu es un professeur d'anglais expérimenté.

Analyse pédagogiquement cette phrase :

"$cleanSentence"

L'apprenant est francophone et débute en anglais.

Retourne uniquement un objet JSON valide avec cette structure :

{
  "translation": "Traduction naturelle en français",
  "meaning": "Sens réel de la phrase expliqué simplement",
  "difficult_words": [
    {
      "word": "Mot anglais",
      "translation": "Traduction française",
      "explanation": "Explication pédagogique"
    }
  ],
  "verbs": [
    {
      "verb": "Verbe présent dans la phrase",
      "meaning": "Signification française",
      "base_form": "Base verbale",
      "present": "Forme au présent",
      "past": "Prétérit",
      "past_participle": "Participe passé",
      "ing_form": "Forme en ing",
      "tense": "Temps utilisé dans la phrase",
      "tense_explanation": "Explication simple du temps"
    }
  ],
  "grammar": [
    {
      "rule": "Nom de la règle",
      "explanation": "Explication simple avec son utilité"
    }
  ],
  "additional_examples": [
    {
      "english": "Exemple anglais",
      "french": "Traduction française"
    }
  ]
}

CONSIGNES PÉDAGOGIQUES :

1. Traduis naturellement la phrase.
2. Explique ce que la phrase signifie réellement.
3. Sélectionne les mots difficiles ou importants.
4. Analyse uniquement les verbes réellement présents.
5. Donne les formes verbales correctes.
6. Identifie précisément les temps utilisés.
7. Explique les règles grammaticales importantes.
8. Donne deux exemples supplémentaires utiles.
9. Utilise des explications accessibles à un débutant.
10. N'invente aucune information.
11. Si une catégorie est inutile, retourne une liste vide.
12. Toutes les explications doivent être en français.
''';

    final result = await _askJarvis(
      prompt,
      jsonResponse: true,
    );

    try {
      final decoded = jsonDecode(result);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }

      return SentenceExplanation.fromJson(decoded);
    } catch (_) {
      throw Exception(
        'JARVIS n’a pas réussi à produire une analyse valide.',
      );
    }
  }

  // --------------------------------------------------
  // 3. INDICES PROGRESSIFS
  // --------------------------------------------------

  Future<String> getHint(
      VocabularyWord word, {
        int level = 1,
      }) async {
    final safeLevel = level.clamp(1, 3);

    final prompt = '''
L'apprenant essaie de retrouver ce mot anglais :

Traduction française : ${word.translation}
Catégorie grammaticale : ${word.pos}
Thème : ${word.theme}

Le mot à retrouver est connu de toi, mais tu ne dois pas le révéler.

Niveau d'indice : $safeLevel sur 3.

RÈGLES :

NIVEAU 1 :
Donne un indice général sur le sens du mot.
Ne donne pas sa première lettre.

NIVEAU 2 :
Donne une situation concrète dans laquelle ce mot est utilisé.
Aide l'apprenant à réfléchir.

NIVEAU 3 :
Donne un indice très précis.
Tu peux donner la première lettre ou un indice sur sa construction.
Ne donne toujours pas directement le mot.

Réponds en français simple.
Ne dépasse pas deux phrases.
Ne révèle jamais directement la réponse.
''';

    return _askJarvis(prompt);
  }

  // --------------------------------------------------
  // 4. EXPLICATION PÉDAGOGIQUE D'UN MOT
  // --------------------------------------------------

  Future<String> explainWord(
      VocabularyWord word,
      ) async {
    final prompt = '''
Explique pédagogiquement ce mot anglais :

Mot : ${word.word}
Traduction : ${word.translation}
Catégorie grammaticale : ${word.pos}
Thème : ${word.theme}

Structure obligatoire :

1. SIGNIFICATION :
Explique le sens du mot en français simple.

2. UTILISATION :
Explique dans quelle situation on utilise ce mot.

3. EXEMPLE :
Donne une phrase courte en anglais.

4. TRADUCTION :
Traduis la phrase en français.

5. CONSEIL :
Donne une petite astuce pour mémoriser le mot.

Utilise un langage adapté à un débutant.
Sois précis et ne dépasse pas six petites phrases.
''';

    return _askJarvis(prompt);
  }

  // --------------------------------------------------
  // 5. QUIZ PERSONNALISÉ
  // --------------------------------------------------

  Future<String> generateQuiz(
      List<VocabularyWord> difficultWords, {
        List<String> previousMistakes = const [],
      }) async {
    if (difficultWords.isEmpty) {
      return 'Bravo ! Aucun mot difficile à revoir pour le moment.';
    }

    final words = difficultWords.map((word) {
      return '''
Mot : ${word.word}
Traduction : ${word.translation}
Thème : ${word.theme}
''';
    }).join('\n');

    final mistakes = previousMistakes.isEmpty
        ? 'Aucune erreur particulière signalée.'
        : previousMistakes.join('\n');

    final prompt = '''
Tu es le professeur personnel de l'apprenant.

Voici les mots qu'il maîtrise difficilement :

$words

Voici ses erreurs précédentes :

$mistakes

Crée un test personnalisé de 5 questions maximum.

OBJECTIFS :
- Vérifier la compréhension du vocabulaire.
- Identifier les confusions.
- Renforcer la mémorisation.
- Réutiliser les mots dans des phrases naturelles.

VARIE LES EXERCICES :
1. Traduction français vers anglais.
2. Traduction anglais vers français.
3. Phrase à compléter.
4. Choix de la bonne réponse.
5. Utilisation du mot dans un contexte.

RÈGLES :
- Utilise principalement les mots difficiles fournis.
- Adapte la difficulté au niveau débutant.
- Ne donne pas les réponses immédiatement.
- Explique les erreurs lorsque l'apprenant répond.
- Encourage l'apprenant.

Présente clairement les questions en français.
''';

    return _askJarvis(prompt);
  }

  // --------------------------------------------------
  // 6. BILAN INTELLIGENT D'UNE SESSION
  // --------------------------------------------------

  Future<String> generateSessionSummary({
    required int learnedWords,
    required int correctAnswers,
    required int incorrectAnswers,
  }) async {
    final total = correctAnswers + incorrectAnswers;

    final percentage = total == 0
        ? 0
        : ((correctAnswers / total) * 100).round();

    final prompt = '''
Tu es Teacher JARVIS.

Voici les résultats de la session d'apprentissage :

Nouveaux mots appris : $learnedWords
Réponses correctes : $correctAnswers
Réponses incorrectes : $incorrectAnswers
Taux de réussite : $percentage %

Rédige un bilan pédagogique personnalisé.

TON BILAN DOIT CONTENIR :

1. FÉLICITATIONS :
Encourage l'apprenant en tenant compte de ses résultats.

2. PROGRESSION :
Explique ce que montrent ses résultats.

3. POINTS À AMÉLIORER :
Identifie les difficultés éventuelles sans inventer de données.

4. CONSEIL :
Donne un conseil concret pour la prochaine session.

5. MOT DE MOTIVATION :
Termine par une phrase encourageante.

IMPORTANT :
- Si les résultats sont faibles, encourage sans décourager.
- Si les résultats sont excellents, félicite l'effort.
- Ne prétends pas connaître les erreurs précises si elles ne sont pas fournies.
- Utilise un français naturel.
- Ne dépasse pas huit phrases.
''';

    return _askJarvis(prompt);
  }

  // --------------------------------------------------
  // 7. LIBÉRATION DES RESSOURCES
  // --------------------------------------------------

  void dispose() {
    _client.close();
  }
}
