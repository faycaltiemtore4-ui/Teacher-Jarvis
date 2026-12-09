import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/models.dart';

class _GrammarBlueprint {
  final String theme;
  final String tag;
  final String rule;
  final String modelEn;
  final String modelFr;
  final String choiceQ;
  final List<String> choiceOpts;
  final String choiceAns;
  final String fillQ;
  final String fillAns;
  final List<String> orderWords;
  final String orderAns;
  final String dictationEn;
  final String translateFr;
  final String translateEn;
  final List<String> translateAccepted;
  final String productionFr;
  final List<String> mustUse;

  const _GrammarBlueprint({
    required this.theme,
    required this.tag,
    required this.rule,
    required this.modelEn,
    required this.modelFr,
    required this.choiceQ,
    required this.choiceOpts,
    required this.choiceAns,
    required this.fillQ,
    required this.fillAns,
    required this.orderWords,
    required this.orderAns,
    required this.dictationEn,
    required this.translateFr,
    required this.translateEn,
    this.translateAccepted = const [],
    required this.productionFr,
    required this.mustUse,
  });
}

class CurriculumLoader {
  static Future<List<PlacementQuestion>> loadPlacementQuestions() async {
    final raw = await rootBundle.loadString('assets/content/level-test.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => PlacementQuestion.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  static Future<List<WordItem>> loadWords() async {
    final raw = await rootBundle.loadString('assets/content/words.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => WordItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  static List<WordItem> _wordsForDay(List<WordItem> words, int dayNumber, String goal) {
    final byGoal = words.where((w) {
      if (goal == 'general') return w.category != 'electronics' && w.category != 'telecoms';
      if (goal == 'telecom') return w.category == 'electronics' || w.category == 'telecoms' ||
          w.category == 'verbs' || w.category == 'prepositions' || w.category == 'linking';
      return true;
    }).toList();
    final levels = dayNumber <= 30
        ? const {'A1', 'A2'}
        : dayNumber <= 60
            ? const {'A2', 'B1'}
            : const {'B1', 'B2'};
    final staged = byGoal.where((w) => levels.contains(w.level)).toList();
    return staged.length >= 3 ? staged : byGoal;
  }

  static Future<List<Map<String, dynamic>>> loadFrenchTraps() async {
    final raw = await rootBundle.loadString('assets/content/french-traps.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> loadComprehensionItems() async {
    final raw = await rootBundle.loadString('assets/content/comprehension.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Map<String, dynamic> _pickComprehension({
    required List<Map<String, dynamic>> items,
    required String mode,
    required int dayNumber,
    required String goal,
    int cycle = 0,
  }) {
    final stage = dayNumber <= 30
        ? 'basic'
        : dayNumber <= 60
            ? 'intermediate'
            : 'advanced';
    final candidates = items.where((item) {
      if (item['mode'] != mode || item['stage'] != stage) return false;
      if (goal == 'general' && item['domain'] != 'general') return false;
      if (goal == 'telecom' && item['domain'] != 'technical') return false;
      return true;
    }).toList();
    if (candidates.isEmpty) return const {};
    return candidates[(dayNumber.abs() + cycle) % candidates.length];
  }

  static String formatDayLabel(int day) {
    if (day <= 0) return 'Bases ${day + 14} / 14';
    return 'Jour $day / 90';
  }

  static String phaseLabel(int day) {
    if (day <= 0) return 'Module Bases · Réflexes A1';
    if (day <= 30) return 'Niveau 1 · Consolider';
    if (day <= 60) return 'Niveau 2 · Cap B1';
    return 'Niveau 3 · Fluidité & Technique';
  }

  static String phaseOutcome(int day) {
    if (day <= 0) return 'Construire des phrases simples pour parler de soi, des objets et des actions du quotidien.';
    if (day <= 30) return 'Raconter des faits, décrire des routines et poser des questions dans des situations courantes.';
    if (day <= 60) return 'Expliquer un problème, comparer des options et échanger avec plus d’autonomie.';
    return 'Présenter un projet, justifier un choix et comprendre des échanges plus naturels.';
  }

  static const List<_GrammarBlueprint> _basicsBlueprints = [
    _GrammarBlueprint(
      theme: 'Verbe être (am / is / are) & présentations',
      tag: 'present-be',
      rule: "Utilise 'is' avec he/she/it, 'are' avec you/we/they et 'am' avec I.",
      modelEn: 'I am ready to learn. My desk is clean and the tools are ready.',
      modelFr: 'Je suis prêt à apprendre. Mon bureau est propre et les outils sont prêts.',
      choiceQ: 'The new resistor ___ on the table.',
      choiceOpts: ['am', 'is', 'are'],
      choiceAns: 'is',
      fillQ: 'We ___ (be) ready to test the circuit.',
      fillAns: 'are',
      orderWords: ['is', 'This', 'sensor', 'accurate', 'very'],
      orderAns: 'This sensor is very accurate',
      dictationEn: 'My tools are ready.',
      translateFr: 'La batterie est prête pour le test.',
      translateEn: 'The battery is ready for the test.',
      productionFr: "Présente-toi et décris 2 objets autour de toi avec 'am', 'is' ou 'are'.",
      mustUse: ['is'],
    ),
    _GrammarBlueprint(
      theme: 'Articles (a / an / the) & objets du quotidien',
      tag: 'articles',
      rule: "Utilise 'an' devant un son voyelle (an antenna), 'a' devant une consonne.",
      modelEn: 'I need a resistor and an antenna for the prototype.',
      modelFr: "J'ai besoin d'une résistance et d'une antenne pour le prototype.",
      choiceQ: 'Place ___ external antenna near the window.',
      choiceOpts: ['a', 'an', 'two'],
      choiceAns: 'an',
      fillQ: 'Yesterday I bought ___ (a/an) multimeter at the market.',
      fillAns: 'a',
      orderWords: ['need', 'I', 'an', 'accurate', 'sensor'],
      orderAns: 'I need an accurate sensor',
      dictationEn: 'I need an antenna.',
      translateFr: "C'est un signal faible dans la pièce.",
      translateEn: 'It is a weak signal in the room.',
      productionFr: 'Écris 2 phrases avec des objets techniques en utilisant a, an et the.',
      mustUse: ['an'],
    ),
    _GrammarBlueprint(
      theme: 'Prépositions de lieu (on / in / between)',
      tag: 'prepositions',
      rule: "'on' = posé sur, 'in' = à l'intérieur de, 'between' = entre deux éléments.",
      modelEn: 'The wire is between pin 2 and ground, inside a small box.',
      modelFr: 'Le fil est entre la broche 2 et la masse, dans un petit boîtier.',
      choiceQ: 'Connect the switch ___ the battery and the LED.',
      choiceOpts: ['between', 'in', 'into'],
      choiceAns: 'between',
      fillQ: 'The notes are ___ (dans) my backpack.',
      fillAns: 'in',
      orderWords: ['on', 'The', 'board', 'is', 'the', 'desk'],
      orderAns: 'The board is on the desk',
      dictationEn: 'The board is on the desk.',
      translateFr: 'Le capteur est sur le toit.',
      translateEn: 'The sensor is on the roof.',
      productionFr: 'Décris où se trouvent deux objets sur ton bureau en anglais.',
      mustUse: ['on'],
    ),
    _GrammarBlueprint(
      theme: 'Présent continu (am/is/are + -ing) pour l’action en cours',
      tag: 'present-continuous',
      rule: 'Pour ce qui se passe maintenant : be + verbe-ing.',
      modelEn: 'I am measuring the input voltage while my teammate is writing the code.',
      modelFr: "Je suis en train de mesurer la tension d'entrée pendant que mon coéquipier écrit le code.",
      choiceQ: 'Look! The green LED ___ right now.',
      choiceOpts: ['blinks', 'is blinking', 'blink'],
      choiceAns: 'is blinking',
      fillQ: 'We ___ (test) the new firmware in the workshop.',
      fillAns: 'are testing',
      orderWords: ['am', 'I', 'reading', 'the', 'datasheet'],
      orderAns: 'I am reading the datasheet',
      dictationEn: 'She is checking the sensor.',
      translateFr: 'Je suis en train de charger la batterie.',
      translateEn: 'I am charging the battery.',
      productionFr: 'Décris en 2 phrases ce que tu es en train de faire maintenant.',
      mustUse: ['am'],
    ),
  ];

  static const List<_GrammarBlueprint> _level1Blueprints = [
    _GrammarBlueprint(
      theme: 'Passé irrégulier (went / took / saw / made)',
      tag: 'past-irregular',
      rule: 'Formes propres au passé : go→went, take→took, see→saw, make→made.',
      modelEn: 'Yesterday I took the bus to campus and saw a great robotics demo.',
      modelFr: "Hier j'ai pris le bus pour le campus et j'ai vu une super démo de robotique.",
      choiceQ: 'Last Tuesday we ___ three measurements in the rain.',
      choiceOpts: ['take', 'took', 'taked'],
      choiceAns: 'took',
      fillQ: 'She ___ (see) a loose wire inside the enclosure.',
      fillAns: 'saw',
      orderWords: ['made', 'We', 'a', 'backup', 'plan', 'yesterday'],
      orderAns: 'We made a backup plan yesterday',
      dictationEn: 'Yesterday I went to the lab.',
      translateFr: "J'ai vu le message ce matin.",
      translateEn: 'I saw the message this morning.',
      productionFr: "Écris 2 phrases sur ta journée d'hier avec 'took' ou 'saw'.",
      mustUse: ['took'],
    ),
    _GrammarBlueprint(
      theme: 'Comparatifs (faster, more reliable)',
      tag: 'comparatives',
      rule: 'Adjectif court → -er + than ; adjectif long → more + adjectif + than.',
      modelEn: 'Ethernet is faster and more reliable than public Wi-Fi in the lab.',
      modelFr: 'Ethernet est plus rapide et plus fiable que le Wi-Fi public au labo.',
      choiceQ: 'LoRa has a ___ range than Bluetooth.',
      choiceOpts: ['long', 'longer', 'longest'],
      choiceAns: 'longer',
      fillQ: 'This sensor is ___ (more/most) accurate than the old one.',
      fillAns: 'more',
      orderWords: ['is', 'Fiber', 'faster', 'than', 'copper'],
      orderAns: 'Fiber is faster than copper',
      dictationEn: 'Wired links are more reliable.',
      translateFr: 'Ce câble est plus court que celui-là.',
      translateEn: 'This cable is shorter than that one.',
      productionFr: 'Compare deux outils ou moyens de transport en 2 phrases.',
      mustUse: ['than'],
    ),
    _GrammarBlueprint(
      theme: 'Modaux de conseil et capacité (can / should / must)',
      tag: 'modals',
      rule: "Après can/should/must, jamais de 'to' ni de -s : base verbale directe.",
      modelEn: 'You should check the polarity first, and you must turn off the power before soldering.',
      modelFr: "Tu devrais d'abord vérifier la polarité, et tu dois couper l'alimentation avant de souder.",
      choiceQ: 'We ___ calibrate the node before installing it.',
      choiceOpts: ['should', 'should to', 'shoulds'],
      choiceAns: 'should',
      fillQ: 'You ___ (must/must to) wear safety glasses in the workshop.',
      fillAns: 'must',
      orderWords: ['check', 'You', 'should', 'the', 'logs', 'first'],
      orderAns: 'You should check the logs first',
      dictationEn: 'You should check the logs first.',
      translateFr: 'Tu devrais sauvegarder ton code.',
      translateEn: 'You should back up your code.',
      productionFr: 'Donne 2 conseils de sécurité ou de méthode avec should et must.',
      mustUse: ['should'],
    ),
    _GrammarBlueprint(
      theme: 'Passé irrégulier 2 (found / built / sent / kept)',
      tag: 'past-irregular',
      rule: 'find→found, build→built, send→sent, keep→kept au passé simple.',
      modelEn: 'On Monday I built a test rig, found a bug in the header, and sent the fix.',
      modelFr: "Lundi j'ai monté un banc de test, trouvé un bug dans l'en-tête et envoyé le correctif.",
      choiceQ: 'The sensor ___ twelve packets before losing power.',
      choiceOpts: ['send', 'sent', 'sended'],
      choiceAns: 'sent',
      fillQ: 'We ___ (build) a waterproof box last week.',
      fillAns: 'built',
      orderWords: ['found', 'I', 'the', 'missing', 'wire'],
      orderAns: 'I found the missing wire',
      dictationEn: 'We built a small sensor yesterday.',
      translateFr: "J'ai trouvé une solution simple hier.",
      translateEn: 'I found a simple solution yesterday.',
      productionFr: 'Écris 2 phrases avec found, built ou sent.',
      mustUse: ['found'],
    ),
    _GrammarBlueprint(
      theme: 'Questions ouvertes & durée (How long / How often / Why)',
      tag: 'past-questions',
      rule: 'Mot interrogatif + do/does/did + sujet + base verbale.',
      modelEn: 'How often does the node wake up? It wakes up every ten minutes.',
      modelFr: 'À quelle fréquence le nœud se réveille-t-il ? Il se réveille toutes les dix minutes.',
      choiceQ: 'Why ___ the gateway reboot last night?',
      choiceOpts: ['did', 'was', 'does'],
      choiceAns: 'did',
      fillQ: 'How long ___ (do/did) the battery test take yesterday?',
      fillAns: 'did',
      orderWords: ['often', 'How', 'do', 'you', 'back', 'up'],
      orderAns: 'How often do you back up',
      dictationEn: 'How long did the battery last?',
      translateFr: 'Pourquoi as-tu changé le câble ?',
      translateEn: 'Why did you change the cable?',
      productionFr: 'Pose 2 questions techniques commençant par How long ou Why.',
      mustUse: ['did'],
    ),
    _GrammarBlueprint(
      theme: 'Futur proche & décisions (going to / will)',
      tag: 'future',
      rule: "'going to' pour un plan déjà décidé ; 'will' pour une décision ou prévision.",
      modelEn: 'Tomorrow I am going to solder the board, and I will share the graphs tonight.',
      modelFr: 'Demain je vais souder la carte, et je partagerai les courbes ce soir.',
      choiceQ: 'Next week we ___ deploy three nodes on the roof.',
      choiceOpts: ['are going to', 'going to', 'will to'],
      choiceAns: 'are going to',
      fillQ: 'I think the battery ___ (last) until Sunday.',
      fillAns: 'will last',
      orderWords: ['going', 'We', 'are', 'to', 'test', 'outside'],
      orderAns: 'We are going to test outside',
      dictationEn: 'We are going to test outside.',
      translateFr: 'Je vais vérifier la tension demain.',
      translateEn: 'I am going to check the voltage tomorrow.',
      productionFr: 'Décris 2 actions prévues pour ta journée de demain.',
      mustUse: ['will'],
    ),
  ];

  static const List<_GrammarBlueprint> _level2Blueprints = [
    _GrammarBlueprint(
      theme: 'Conditionnel 1 & scénarios techniques',
      tag: 'conditional-1',
      rule: "Après 'If', utilise le présent simple ; utilise 'will' dans la conséquence.",
      modelEn: 'If we reduce the sampling rate, the battery will last twice as long.',
      modelFr: "Si nous réduisons la fréquence d'échantillonnage, la batterie durera deux fois plus longtemps.",
      choiceQ: 'If the server ___ down, the node will buffer data locally.',
      choiceOpts: ['goes', 'will go', 'went'],
      choiceAns: 'goes',
      fillQ: 'If you test it now, you ___ (find) the bug quickly.',
      fillAns: 'will find',
      orderWords: ['If', 'rain', 'starts', 'we', 'will', 'stay', 'inside'],
      orderAns: 'If rain starts we will stay inside',
      dictationEn: 'If it rains, we will test indoors.',
      translateFr: 'Si la tension baisse, une alerte apparaîtra.',
      translateEn: 'If the voltage drops, an alert will appear.',
      productionFr: 'Rédige 2 hypothèses réalistes avec If + présent, will + verbe.',
      mustUse: ['if', 'will'],
    ),
    _GrammarBlueprint(
      theme: 'Pronoms relatifs (which / who / where)',
      tag: 'relative-pronoun',
      rule: "'who' pour une personne, 'which/that' pour une chose, 'where' pour un lieu.",
      modelEn: 'That is the engineer who designed the gateway which connects our campus.',
      modelFr: "C'est l'ingénieur qui a conçu la passerelle qui relie notre campus.",
      choiceQ: 'This is the lab ___ we test our antennas.',
      choiceOpts: ['which', 'where', 'who'],
      choiceAns: 'where',
      fillQ: 'The resistor ___ (which/who) burned was rated for half a watt.',
      fillAns: 'which',
      orderWords: ['the', 'sensor', 'Here', 'is', 'which', 'works', 'best'],
      orderAns: 'Here is the sensor which works best',
      dictationEn: 'Here is the sensor which works best.',
      translateFr: "Voici le câble qui relie les deux cartes.",
      translateEn: 'Here is the cable which connects the two boards.',
      productionFr: 'Décris une personne et un objet technique en utilisant who et which.',
      mustUse: ['which'],
    ),
    _GrammarBlueprint(
      theme: 'Present perfect & expériences récentes',
      tag: 'present-perfect',
      rule: "Utilise have/has + participe passé pour parler d'une expérience ou d'un résultat lié au présent.",
      modelEn: 'We have tested the new sensor twice, and it has worked well each time.',
      modelFr: 'Nous avons testé le nouveau capteur deux fois, et il a bien fonctionné à chaque fois.',
      choiceQ: 'The team ___ already tested the backup connection.',
      choiceOpts: ['has', 'have', 'did'],
      choiceAns: 'has',
      fillQ: 'I ___ (finish) the first draft of the project report.',
      fillAns: 'have finished',
      orderWords: ['have', 'We', 'the', 'tested', 'sensor', 'already'],
      orderAns: 'We have already tested the sensor',
      dictationEn: 'We have tested the new sensor.',
      translateFr: 'Elle a déjà envoyé le rapport.',
      translateEn: 'She has already sent the report.',
      translateAccepted: ['She\'s already sent the report.'],
      productionFr: 'Raconte une chose que tu as déjà faite dans un projet, puis précise quand.',
      mustUse: ['have'],
    ),
    _GrammarBlueprint(
      theme: 'Present perfect ou past simple',
      tag: 'present-perfect',
      rule: "Utilise le past simple avec un moment passé terminé (yesterday) et le present perfect sans date passée précise.",
      modelEn: 'We installed the gateway yesterday. We have already checked its connection.',
      modelFr: 'Nous avons installé la passerelle hier. Nous avons déjà vérifié sa connexion.',
      choiceQ: 'We ___ the router yesterday afternoon.',
      choiceOpts: ['have installed', 'installed', 'has installed'],
      choiceAns: 'installed',
      fillQ: 'I ___ (never / use) this type of antenna before.',
      fillAns: 'have never used',
      orderWords: ['the', 'We', 'checked', 'have', 'connection', 'already'],
      orderAns: 'We have already checked the connection',
      dictationEn: 'We installed the router yesterday.',
      translateFr: 'J’ai déjà utilisé ce logiciel.',
      translateEn: 'I have already used this software.',
      translateAccepted: ["I've already used this software."],
      productionFr: 'Décris une tâche terminée hier et une expérience que tu as déjà eue.',
      mustUse: ['yesterday'],
    ),
    _GrammarBlueprint(
      theme: 'Suggest + -ing & propositions d’équipe',
      tag: 'suggest-ing',
      rule: "Après 'suggest', utilise directement le verbe en -ing (jamais 'suggest to + verbe').",
      modelEn: 'I suggest measuring the current before changing the voltage regulator.',
      modelFr: 'Je suggère de mesurer le courant avant de changer le régulateur de tension.',
      choiceQ: 'She suggested ___ a shielded cable for the outdoor run.',
      choiceOpts: ['to use', 'using', 'use'],
      choiceAns: 'using',
      fillQ: 'I suggest ___ (restart) the router to clear the cache.',
      fillAns: 'restarting',
      orderWords: ['suggest', 'I', 'comparing', 'the', 'two', 'antennas'],
      orderAns: 'I suggest comparing the two antennas',
      dictationEn: 'I suggest checking the packets.',
      translateFr: 'Je suggère de vérifier les paquets.',
      translateEn: 'I suggest checking the packets.',
      productionFr: 'Propose 2 améliorations techniques en commençant par I suggest...',
      mustUse: ['suggest'],
    ),
    _GrammarBlueprint(
      theme: 'Questions indirectes (Could you tell me / I wonder)',
      tag: 'indirect-question',
      rule: "Dans une question indirecte, garde l'ordre sujet + verbe (jamais did/does).",
      modelEn: 'Could you tell me why the packet latency spiked? I wonder where the bottleneck is.',
      modelFr: 'Pourriez-vous me dire pourquoi la latence a bondi ? Je me demande où se trouve le goulot.',
      choiceQ: 'Do you know when ___?',
      choiceOpts: ['the server restarts', 'does the server restart', 'restarts the server'],
      choiceAns: 'the server restarts',
      fillQ: 'Could you tell me what frequency this chip ___ (use)?',
      fillAns: 'uses',
      orderWords: ['know', 'Do', 'you', 'how', 'far', 'it', 'reaches'],
      orderAns: 'Do you know how far it reaches',
      dictationEn: 'Do you know where the switch is?',
      translateFr: 'Peux-tu me dire où se trouve le capteur ?',
      translateEn: 'Can you tell me where the sensor is?',
      productionFr: 'Écris 2 questions indirectes commençant par Do you know ou Could you tell me.',
      mustUse: ['know'],
    ),
  ];

  static const List<_GrammarBlueprint> _level3Blueprints = [
    _GrammarBlueprint(
      theme: 'Télécoms & diagnostic réseau (connecteurs logiques)',
      tag: 'b1-linking',
      rule: "'Although' (bien que) oppose deux idées ; 'Therefore' (donc) annonce une conséquence.",
      modelEn: 'Although the signal strength was high, packet latency spiked due to local interference. Therefore, we switched channels.',
      modelFr: "Bien que la force du signal soit élevée, la latence des paquets a bondi à cause d'interférences locales. Nous avons donc changé de canal.",
      choiceQ: '___ the battery was half full, the node stopped transmitting.',
      choiceOpts: ['Although', 'Because', 'Therefore'],
      choiceAns: 'Although',
      fillQ: 'The cable was damaged; ___ (donc), we replaced the link.',
      fillAns: 'therefore',
      orderWords: ['Although', 'was', 'rain', 'heavy', 'the', 'link', 'held'],
      orderAns: 'Although rain was heavy the link held',
      dictationEn: 'Therefore, we switched channels.',
      translateFr: 'Bien que le circuit soit petit, il est très fiable.',
      translateEn: 'Although the circuit is small, it is very reliable.',
      productionFr: 'Explique un petit incident technique en 2-3 phrases avec Although ou Therefore.',
      mustUse: ['although'],
    ),
    _GrammarBlueprint(
      theme: 'Documentation & compte-rendu de projet (passif & précision)',
      tag: 'passive-modal',
      rule: 'Le passif met l’accent sur le système : be / must be + participe passé.',
      modelEn: 'Every packet is encrypted before transmission, and all firmware logs must be reviewed weekly.',
      modelFr: 'Chaque paquet est chiffré avant transmission, et tous les journaux firmware doivent être relus chaque semaine.',
      choiceQ: 'Each sensor ___ calibrated before outdoor deployment.',
      choiceOpts: ['must be', 'must', 'is must'],
      choiceAns: 'must be',
      fillQ: 'The test results were ___ (upload) to the repository.',
      fillAns: 'uploaded',
      orderWords: ['is', 'Data', 'stored', 'in', 'local', 'memory'],
      orderAns: 'Data is stored in local memory',
      dictationEn: 'Every packet is encrypted first.',
      translateFr: 'La passerelle doit être redémarrée ce soir.',
      translateEn: 'The gateway must be restarted tonight.',
      productionFr: 'Rédige 2 phrases de rapport de projet à la voix passive.',
      mustUse: ['be'],
    ),
    _GrammarBlueprint(
      theme: 'Conditionnel 2 & choix d’architecture (If + past, would)',
      tag: 'conditional-2',
      rule: 'Pour une hypothèse technique imaginaire : If + prétérit, sujet + would + base.',
      modelEn: 'If we replaced Wi-Fi with LoRa, the nodes would cover three kilometers easily.',
      modelFr: 'Si nous remplacions le Wi-Fi par du LoRa, les nœuds couvriraient facilement trois kilomètres.',
      choiceQ: 'If the antenna ___ higher, we would gain ten decibels.',
      choiceOpts: ['were', 'is', 'would be'],
      choiceAns: 'were',
      fillQ: 'We ___ (save) half the energy if we used deep sleep.',
      fillAns: 'would save',
      orderWords: ['would', 'We', 'reduce', 'loss', 'with', 'shielding'],
      orderAns: 'We would reduce loss with shielding',
      dictationEn: 'It would cover three kilometers.',
      translateFr: "Si j'avais plus de temps, j'ajouterais un capteur solaire.",
      translateEn: 'If I had more time, I would add a solar sensor.',
      productionFr: 'Imagine 2 améliorations possibles à un système en utilisant If + prétérit, would.',
      mustUse: ['would'],
    ),
  ];

  static const Map<String, Map<String, dynamic>> _diagnosticDrills = {
    'present-be': {
      'q': 'The router ___ connected to the backup battery.',
      'options': ['am', 'is', 'are'],
      'answer': 'is',
      'rule': "Avec un sujet singulier (the router), utilise 'is'.",
    },
    'basic-vocab': {
      'q': 'We read the voltage on the ___ before unplugging.',
      'options': ['screen', 'chair', 'window'],
      'answer': 'screen',
      'rule': "'Screen' désigne l'écran de mesure ou d'ordinateur.",
    },
    'numbers-time': {
      'q': 'The morning stand-up starts at quarter past eight (___).',
      'options': ['08:15', '08:45', '07:45'],
      'answer': '08:15',
      'rule': "'Quarter past X' = X h 15 ; 'half past X' = X h 30.",
    },
    'preposition-place': {
      'q': 'Put the multimeter ___ the wooden bench.',
      'options': ['on', 'between', 'into'],
      'answer': 'on',
      'rule': "'on' = posé sur une surface.",
    },
    'present-simple': {
      'q': 'Each node ___ status packets every five minutes.',
      'options': ['send', 'sends', 'sending'],
      'answer': 'sends',
      'rule': 'À la 3e personne du singulier, le verbe prend -s.',
    },
    'basic-adjectives': {
      'q': 'The sensor costs almost nothing: it is ___ and reliable.',
      'options': ['cheap', 'heavy', 'hungry'],
      'answer': 'cheap',
      'rule': "'Cheap' = peu coûteux.",
    },
    'past-irregular': {
      'q': 'Yesterday evening I ___ a cleaner schematic for the board.',
      'options': ['make', 'maked', 'made'],
      'answer': 'made',
      'rule': "Au passé, 'make' devient 'made' (go→went, see→saw, take→took).",
    },
    'tech-vocab': {
      'q': 'Use this probe to ___ current draw in sleep mode.',
      'options': ['measure', 'borrow', 'forget'],
      'answer': 'measure',
      'rule': "'Measure' = mesurer une grandeur technique.",
    },
    'past-questions': {
      'q': 'How long ___ the field test run yesterday?',
      'options': ['did', 'was', 'does'],
      'answer': 'did',
      'rule': 'Question au passé : did + sujet + base verbale.',
    },
    'comparatives': {
      'q': 'Shielded cable is much ___ than unshielded wire outdoors.',
      'options': ['safe', 'safer', 'more safe'],
      'answer': 'safer',
      'rule': 'Adjectif court → -er + than.',
    },
    'frequency-adverbs': {
      'q': 'Pick the natural sentence:',
      'options': [
        'We always back up our firmware before flashing.',
        'We back up always our firmware before flashing.',
        'Always we back up before flashing our firmware.',
      ],
      'answer': 'We always back up our firmware before flashing.',
      'rule': "L'adverbe de fréquence se place avant le verbe principal.",
    },
    'preposition-time': {
      'q': 'The gateway has stayed online ___ twelve hours.',
      'options': ['since', 'for', 'during'],
      'answer': 'for',
      'rule': "'for' s'emploie devant une durée chiffrée.",
    },
    'conditional-1': {
      'q': 'If the link ___ tomorrow, the buffer will keep the data.',
      'options': ['fails', 'will fail', 'failed'],
      'answer': 'fails',
      'rule': "Jamais de 'will' juste après 'If' au conditionnel 1.",
    },
    'indirect-question': {
      'q': 'Could you tell me ___?',
      'options': [
        'where the backup battery is',
        'where is the backup battery',
        'where does the backup battery',
      ],
      'answer': 'where the backup battery is',
      'rule': 'Question indirecte : garde toujours l’ordre sujet + verbe.',
    },
    'relative-pronoun': {
      'q': 'That is the microcontroller ___ handles radio packets.',
      'options': ['who', 'which', 'whom'],
      'answer': 'which',
      'rule': "Utilise 'which' ou 'that' pour un objet/composant.",
    },
    'suggest-ing': {
      'q': 'I suggest ___ the logs before changing the antenna.',
      'options': ['to inspect', 'inspecting', 'inspect'],
      'answer': 'inspecting',
      'rule': "Après 'suggest', utilise toujours le verbe en -ing.",
    },
    'conditional-2': {
      'q': 'If we ___ a bigger solar panel, the node would run all winter.',
      'options': ['had', 'have', 'would have'],
      'answer': 'had',
      'rule': 'Conditionnel 2 : If + prétérit, would + base verbale.',
    },
    'present-perfect': {
      'q': 'We ___ this protocol in the lab since October.',
      'options': ['tested', 'have tested', 'are testing'],
      'answer': 'have tested',
      'rule': "'since' + point de départ appelle le present perfect (have/has + participe).",
    },
    'b1-linking': {
      'q': '___ the enclosure was small, every wire fit cleanly inside.',
      'options': ['Although', 'Therefore', 'Because'],
      'answer': 'Although',
      'rule': "'Although' (bien que) introduit une concession.",
    },
    'i-wish': {
      'q': 'I wish I ___ more spare capacitors in my kit right now.',
      'options': ['have', 'had', 'will have'],
      'answer': 'had',
      'rule': "'I wish + prétérit' exprime un souhait présent.",
    },
    'past-perfect': {
      'q': 'When the technician checked the node, it ___ already rebooted.',
      'options': ['has', 'had', 'was'],
      'answer': 'had',
      'rule': 'Past perfect (had + participe) pour une action antérieure au passé.',
    },
    'b2-collocations': {
      'q': 'We must ___ the latency issue before the demo.',
      'options': ['address', 'speak', 'arrive'],
      'answer': 'address',
      'rule': "'Address an issue' = traiter un problème.",
    },
    'passive-modal': {
      'q': 'All field logs must ___ reviewed every Friday.',
      'options': ['be', 'been', 'being'],
      'answer': 'be',
      'rule': 'Passif avec modal : modal + be + participe passé.',
    },
    'conditional-3': {
      'q': 'If we had tested the fuse earlier, we ___ saved the board.',
      'options': ['would have', 'will have', 'had'],
      'answer': 'would have',
      'rule': 'Conditionnel 3 : If + had + pp, would have + pp.',
    },
    'reported-speech': {
      'q': 'My supervisor said the shipment ___ arrive on Monday.',
      'options': ['will', 'would', 'is'],
      'answer': 'would',
      'rule': "Au discours rapporté au passé, 'will' devient 'would'.",
    },
  };

  static const List<Map<String, dynamic>> _contractionDrills = [
    {
      'audioText': "I'm gonna double-check the backup gateway before we head out.",
      'q': 'Débit naturel : que va faire le locuteur ?',
      'options': [
        'Revérifier la passerelle de secours avant de partir',
        'Éteindre la passerelle pour économiser la pile',
        'Envoyer une facture au client',
      ],
      'answer': 'Revérifier la passerelle de secours avant de partir',
      'rule': "À l'oral rapide, « going to » devient « gonna » et « head out » signifie partir.",
    },
    {
      'audioText': "We wouldn't've caught that bug without checking the logs.",
      'q': 'Débit naturel : quel temps / structure entends-tu ?',
      'options': [
        "« wouldn't have » (regret / hypothèse passée)",
        '« will not have » (futur simple)',
        '« want to have » (souhait présent)',
      ],
      'answer': "« wouldn't have » (regret / hypothèse passée)",
      'rule': "« wouldn't've » est la double contraction orale de « would not have ».",
    },
    {
      'audioText': "You're supposed to calibrate the probe before testing outdoors.",
      'q': 'Débit naturel : quelle consigne est donnée ?',
      'options': [
        'Tu es censé calibrer la sonde avant le test dehors',
        'Tu as oublié de charger la batterie hier',
        'Tu peux sauter la calibration ce matin',
      ],
      'answer': 'Tu es censé calibrer la sonde avant le test dehors',
      'rule': "« supposed to » se prononce souvent sans le -d final (« supposta ») à vitesse normale.",
    },
    {
      'audioText': "She'd rather practice speaking for ten minutes than read grammar rules.",
      'q': 'Débit naturel : que préfère-t-elle ?',
      'options': [
        "Parler dix minutes plutôt que lire des règles",
        'Lire des manuels toute la soirée',
        'Reporter sa séance à dimanche',
      ],
      'answer': "Parler dix minutes plutôt que lire des règles",
      'rule': "« She'd rather » = « She would rather » (elle préférerait).",
    },
    {
      'audioText': "They couldn't've finished on time without a clear backup plan.",
      'q': 'Débit naturel : pourquoi ont-ils réussi à temps ?',
      'options': [
        "Grâce à un plan de secours clair (« couldn't have »)",
        'Parce que le train était en avance',
        'Parce qu’ils ont annulé la démo',
      ],
      'answer': "Grâce à un plan de secours clair (« couldn't have »)",
      'rule': "« couldn't've » = « could not have » : très fréquent dans les réunions en anglais.",
    },
    {
      'audioText': "We'd better back up the firmware right away before flashing.",
      'q': 'Débit naturel : quel conseil donne-t-il ?',
      'options': [
        'Il vaudrait mieux sauvegarder tout de suite avant de flasher',
        'Il faut supprimer les anciennes sauvegardes',
        'Il vaut mieux attendre la semaine prochaine',
      ],
      'answer': 'Il vaudrait mieux sauvegarder tout de suite avant de flasher',
      'rule': "« We'd better » = « We had better » (nous ferions mieux de).",
    },
    {
      'audioText': "I didn't expect the wireless link to stay steady through concrete walls.",
      'q': 'Débit naturel : qu’est-ce qui a surpris le locuteur ?',
      'options': [
        'Que la liaison sans fil reste stable à travers le béton',
        'Que la batterie se vide en deux heures',
        'Que le serveur redémarre la nuit',
      ],
      'answer': 'Que la liaison sans fil reste stable à travers le béton',
      'rule': "À vitesse naturelle, « didn't expect » enchaîne le -t final sur « expect ».",
    },
    {
      'audioText': "We've gotta figure out why the latency spiked after noon.",
      'q': 'Débit naturel : quelle obligation exprime-t-il ?',
      'options': [
        'Nous devons absolument comprendre pourquoi la latence a bondi',
        'Nous avons déjà résolu le problème à midi',
        'Nous allons couper le serveur ce soir',
      ],
      'answer': 'Nous devons absolument comprendre pourquoi la latence a bondi',
      'rule': "« gotta » = « got to » (devoir faire quelque chose à l'oral courant).",
    },
  ];

  static Map<String, dynamic> _applyDiagnosticsToDay(
    Map<String, dynamic> dayMap, {
    required int dayNumber,
    required List<WordItem> dayWords,
    required List<String> weakTags,
    required Map<String, int> skillProfile,
    bool consolidation = false,
  }) {
    final exs = List<Map<String, dynamic>>.from(
      (dayMap['exercises'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
    );
    final focusTags = <String>[];
    final double? naturalRate = dayNumber >= 61 ? 1.15 : (dayNumber >= 31 ? 1.1 : null);

    if (naturalRate != null) {
      for (final ex in exs) {
        if ((ex['type'] == 'listen' || ex['type'] == 'dictation') && ex['audioRate'] == null) {
          ex['audioRate'] = naturalRate;
        }
      }
      if (!exs.any((e) => e['id'] == 'd$dayNumber-contraction')) {
        final drill = _contractionDrills[dayNumber.abs() % _contractionDrills.length];
        exs.insert(4.clamp(0, exs.length), {
          'id': 'd$dayNumber-contraction',
          'type': 'listen',
          'promptFr': 'Écoute rapide (${naturalRate}x) · Contractions orales :',
          'q': drill['q'],
          'audioText': drill['audioText'],
          'audioRate': naturalRate,
          'options': drill['options'],
          'answer': drill['answer'],
          'rule': drill['rule'],
          'tag': 'listening',
        });
      }
    }

    if (!exs.any((e) => e['id'] == 'd$dayNumber-reflex')) {
      final reflexWord = dayWords.length > 2 ? dayWords[2] : dayWords[0];
      final reflexSentence = dayNumber >= 31 && reflexWord.examples.length > 2
          ? reflexWord.examples[2]
          : (dayNumber >= 1 && reflexWord.examples.length > 1
              ? reflexWord.examples[1]
              : reflexWord.examples.first);
      exs.add({
        'id': 'd$dayNumber-reflex',
        'type': 'speak',
        'promptFr': 'Sprint Réflexe (12s) · Réponds à voix haute sans traduire :',
        'q': reflexSentence,
        if (naturalRate != null) 'audioRate': naturalRate,
        'timeLimitSec': 12,
        'answer': reflexSentence,
        'rule': 'Réflexe oral < 12s avec « ${reflexWord.chunk} » (${reflexWord.translationFr}).',
        'tag': 'pronunciation',
      });
    }

    if (weakTags.isNotEmpty) {
      final slots = consolidation ? 2 : 1;
      for (var k = 0; k < slots; k++) {
        final candidate = weakTags[(dayNumber.abs() + k) % weakTags.length];
        final drill = _diagnosticDrills[candidate];
        if (drill != null && !exs.any((e) => e['id'] == 'd$dayNumber-diag-$k')) {
          exs.insert((3 + k).clamp(0, exs.length), {
            'id': 'd$dayNumber-diag-$k',
            'type': 'choice',
            'promptFr': consolidation
                ? 'Consolidation ciblée ($candidate) :'
                : 'Rappel ciblé de ton test de niveau ($candidate) :',
            'q': drill['q'],
            'options': drill['options'],
            'answer': drill['answer'],
            'rule': drill['rule'],
            'tag': candidate,
          });
          if (!focusTags.contains(candidate)) focusTags.add(candidate);
        }
      }
    }

    final listeningScore = skillProfile['listening'];
    if (listeningScore != null && listeningScore < 60) {
      final w = dayWords.length > 2 ? dayWords[2] : dayWords[0];
      final distractors = <String>[
        for (final dw in dayWords)
          if (dw.word != w.word) dw.word,
        'gateway',
        'schedule',
        'battery',
      ].toSet().where((o) => o != w.word).take(2).toList();
      exs.add({
        'id': 'd$dayNumber-listen-boost',
        'type': 'listen',
        'promptFr': 'Renforcement écoute (ciblé après ton test) :',
        'q': 'Écoute puis sélectionne le mot entendu :',
        'audioText': w.examples.length > 1 ? w.examples[1] : w.examples.first,
        if (naturalRate != null) 'audioRate': naturalRate,
        'options': [w.word, ...distractors],
        'answer': w.word,
        'rule': 'Écoute attentive : "${w.word}" = ${w.translationFr}.',
        'tag': 'listening',
      });
      focusTags.add('écoute');
    }

    final writingScore = skillProfile['writing'];
    if (writingScore != null && writingScore < 60) {
      final prod = Map<String, dynamic>.from(dayMap['production'] as Map);
      final modelSentence = ((dayMap['model'] as Map)['text'] as String).split('.').first;
      prod['promptFr'] = '${prod['promptFr']} (Appuie-toi sur : "$modelSentence.")';
      dayMap['production'] = prod;
      focusTags.add('écriture guidée');
    }

    dayMap['exercises'] = exs;
    dayMap['diagnosticFocusTags'] = focusTags;
    return dayMap;
  }

  static Future<Map<String, dynamic>> loadDay(
    int dayNumber, {
    String goal = 'both',
    List<String> weakTags = const [],
    Map<String, int> skillProfile = const {},
    bool consolidation = false,
  }) async {
    final words = await loadWords();
    final traps = await loadFrenchTraps();
    final comprehensionItems = await loadComprehensionItems();

    final wordSource = _wordsForDay(words, dayNumber, goal);
    final startIdx = ((dayNumber + 13).abs() * 3) % wordSource.length;
    final dayWords = [
      wordSource[startIdx % wordSource.length],
      wordSource[(startIdx + 1) % wordSource.length],
      wordSource[(startIdx + 2) % wordSource.length],
    ];

    final rawCore = await rootBundle.loadString('assets/content/days-core.json');
    final coreList = jsonDecode(rawCore) as List<dynamic>;
    for (final item in coreList) {
      final m = Map<String, dynamic>.from(item as Map);
      if (m['day'] == dayNumber && !consolidation) {
        final exs = List<Map<String, dynamic>>.from(
          (m['exercises'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        final coreReading = _pickComprehension(
            items: comprehensionItems, mode: 'read', dayNumber: dayNumber, goal: goal);
        final coreListening = _pickComprehension(
            items: comprehensionItems, mode: 'listen', dayNumber: dayNumber, goal: goal);
        final existingListen = exs.indexWhere((exercise) => exercise['type'] == 'listen');
        if (existingListen >= 0) {
          exs[existingListen] = {
            ...exs[existingListen],
            'promptFr': 'Écoute le message complet, puis réponds sans le lire :',
            'audioText': coreListening['text'],
            'q': coreListening['question'],
            'options': coreListening['options'],
            'answer': coreListening['answer'],
            'rule': 'Écoute une première fois pour le sens général, puis une seconde fois pour vérifier le détail.',
            'tag': 'listening',
          };
        }
        exs.add({
          'id': 'd$dayNumber-read',
          'type': 'read',
          'promptFr': 'Lis le passage puis réponds à la question de compréhension :',
          'readingText': coreReading['text'],
          'q': coreReading['question'],
          'options': coreReading['options'],
          'answer': coreReading['answer'],
          'rule': 'Repère les détails du passage qui permettent de justifier ta réponse.',
          'tag': 'reading',
        });
        // Ensure a dictation exercise & French trap drill are also present in core days
        final trap = traps[dayNumber.abs() % traps.length];
        if (!exs.any((e) => e['type'] == 'dictation')) {
          exs.insert(4.clamp(0, exs.length), {
            'id': 'd$dayNumber-dict',
            'type': 'dictation',
            'promptFr': 'Dictée active : écoute la phrase et écris exactement ce que tu entends.',
            'audioText': dayWords[0].examples.first,
            'q': 'Écoute et tape la phrase complète en anglais.',
            'answer': dayWords[0].examples.first,
            'rule': 'Fais attention aux petits mots : a/the, prépositions et -s/-ed.',
            'tag': 'dictation',
          });
        }
        if (!exs.any((e) => (e['id'] as String?)?.startsWith('ft-') == true)) {
          exs.add({
            'id': 'd$dayNumber-${trap['id']}',
            'type': 'choice',
            'promptFr': 'Piège francophone à éviter :',
            'q': trap['q'],
            'options': trap['options'],
            'answer': trap['answer'],
            'rule': trap['ruleFr'],
            'tag': trap['ruleTag'],
          });
        }
        m['exercises'] = exs;
        m['phaseOutcome'] = phaseOutcome(dayNumber);
        final objectives = List<String>.from((m['objectives'] as List<dynamic>?) ?? const []);
        m['objectives'] = objectives.isNotEmpty
            ? objectives
            : ['À la fin, tu pourras : ${phaseOutcome(dayNumber)}'];
        m['dayWords'] = dayWords.map((w) => {
              'id': w.id,
              'word': w.word,
              'chunk': w.chunk,
              'translationFr': w.translationFr,
              'phonetic': w.phonetic,
              'category': w.category,
              'example': w.examples.first,
            }).toList();
        return _applyDiagnosticsToDay(
          m,
          dayNumber: dayNumber,
          dayWords: dayWords,
          weakTags: weakTags,
          skillProfile: skillProfile,
          consolidation: consolidation,
        );
      }
    }

    final pool = dayNumber <= 0
        ? _basicsBlueprints
        : dayNumber <= 30
            ? _level1Blueprints
            : dayNumber <= 60
                ? _level2Blueprints
                : _level3Blueprints;

    final orderedPool = weakTags.isNotEmpty
        ? [
            ...pool.where((b) => weakTags.contains(b.tag)),
            ...pool.where((b) => !weakTags.contains(b.tag)),
          ]
        : pool;

    final tierOffset = dayNumber <= 0
        ? (dayNumber + 13).clamp(0, 999)
        : dayNumber <= 30
            ? (dayNumber - 1).clamp(0, 999)
            : dayNumber <= 60
                ? (dayNumber - 31).clamp(0, 999)
                : (dayNumber - 61).clamp(0, 999);

    final bp = orderedPool[tierOffset % orderedPool.length];
    final cycle = tierOffset ~/ orderedPool.length;
    final w0 = dayWords[0];
    final w1 = dayWords[1];
    final w2 = dayWords[2];
    final trap = traps[(dayNumber.abs() + cycle) % traps.length];

    final w0Sentence = w0.examples[cycle % w0.examples.length];
    final w1Sentence = w1.examples[(cycle + 1) % w1.examples.length];
    final w2Sentence = w2.examples[(cycle + 2) % w2.examples.length];

    final escapedW0 = RegExp.escape(w0.word);
    final clozeMatch = RegExp('\\b$escapedW0\\b', caseSensitive: false).hasMatch(w0Sentence);
    final listeningPassage = _pickComprehension(
        items: comprehensionItems, mode: 'listen', dayNumber: dayNumber, goal: goal);
    final readingPassage = _pickComprehension(
        items: comprehensionItems, mode: 'read', dayNumber: dayNumber, goal: goal);
    final clozeQ = clozeMatch
        ? w0Sentence.replaceFirst(RegExp('\\b$escapedW0\\b', caseSensitive: false), '___')
        : null;

    final themeTitle = consolidation
        ? 'Consolidation · ${bp.theme}'
        : cycle > 0
            ? '${bp.theme} — Mise en pratique (${w0.word})'
            : bp.theme;

    final exercises = <Map<String, dynamic>>[
      {
        'id': 'd$dayNumber-1',
        'type': 'choice',
        'promptFr': 'Choisis la bonne structure grammaticale :',
        'q': bp.choiceQ,
        'options': bp.choiceOpts,
        'answer': bp.choiceAns,
        'rule': bp.rule,
        'tag': bp.tag,
      },
      {
        'id': 'd$dayNumber-2',
        'type': 'fill',
        'promptFr': cycle > 0 && clozeQ != null
            ? 'Complète avec le mot clé (« ${w0.translationFr} ») :'
            : 'Complète la phrase :',
        'q': cycle > 0 && clozeQ != null ? clozeQ : bp.fillQ,
        'answer': cycle > 0 && clozeQ != null ? w0.word : bp.fillAns,
        'rule': cycle > 0 && clozeQ != null
            ? '${w0.word} (${w0.phonetic}) = ${w0.translationFr}.'
            : bp.rule,
        'tag': cycle > 0 && clozeQ != null ? 'vocab' : bp.tag,
      },
      {
        'id': 'd$dayNumber-3',
        'type': 'order',
        'promptFr': 'Remets les mots dans l’ordre :',
        'q': 'Construis la phrase correcte.',
        'words': bp.orderWords,
        'answer': bp.orderAns,
        'rule': bp.rule,
        'tag': bp.tag,
      },
      {
        'id': 'd$dayNumber-4',
        'type': 'listen',
        'promptFr': 'Écoute le message complet, puis réponds sans le lire :',
        'q': listeningPassage['question'],
        'audioText': listeningPassage['text'],
        'options': listeningPassage['options'],
        'answer': listeningPassage['answer'],
        'rule': 'Écoute une première fois pour le sens général, puis une seconde fois pour vérifier le détail.',
        'tag': 'listening',
      },
      {
        'id': 'd$dayNumber-read',
        'type': 'read',
        'promptFr': 'Lis le passage puis réponds à la question de compréhension :',
        'readingText': readingPassage['text'],
        'q': readingPassage['question'],
        'options': readingPassage['options'],
        'answer': readingPassage['answer'],
        'rule': 'Repère les détails du passage qui permettent de justifier ta réponse.',
        'tag': 'reading',
      },
      {
        'id': 'd$dayNumber-5',
        'type': 'dictation',
        'promptFr': 'Dictée active : écoute puis écris mot pour mot (repère les petits mots).',
        'audioText': cycle > 0 ? w2Sentence : bp.dictationEn,
        'q': 'Écoute la phrase et écris-la en anglais.',
        'answer': cycle > 0 ? w2Sentence : bp.dictationEn,
        'rule': bp.rule,
        'tag': 'dictation',
      },
      {
        'id': 'd$dayNumber-6',
        'type': 'choice',
        'promptFr': 'Piège francophone à éviter :',
        'q': trap['q'],
        'options': trap['options'],
        'answer': trap['answer'],
        'rule': trap['ruleFr'],
        'tag': trap['ruleTag'],
      },
      {
        'id': 'd$dayNumber-7',
        'type': 'translate',
        'promptFr': 'Traduis cette phrase en anglais :',
        'q': bp.translateFr,
        'answer': bp.translateEn,
        'acceptedAnswers': bp.translateAccepted,
        'rule': bp.rule,
        'tag': bp.tag,
      },
      {
        'id': 'd$dayNumber-8',
        'type': 'speak',
        'promptFr': 'Lis ce bloc lexical à voix haute (shadowing) :',
        'q': w1Sentence,
        'answer': w1Sentence,
        'rule': 'Bloc utile : "${w1.chunk}" = ${w1.translationFr}.',
        'tag': 'pronunciation',
      },
    ];

    final result = {
      'day': dayNumber,
      'phaseLabel': phaseLabel(dayNumber),
      'theme': themeTitle,
      'targetRuleTag': bp.tag,
      'objectives': [
        bp.productionFr,
        'Réutiliser ces expressions : ${dayWords.map((w) => w.chunk).join(" · ")}',
      ],
      'phaseOutcome': phaseOutcome(dayNumber),
      'model': {
        'text': cycle > 0 ? '$w0Sentence $w1Sentence' : bp.modelEn,
        'translationFr': cycle > 0
            ? 'Exemples du jour avec « ${w0.word} » (${w0.translationFr}) et « ${w1.word} » (${w1.translationFr}).'
            : bp.modelFr,
      },
      'exercises': exercises,
      'production': {
        'promptFr': cycle > 0
            ? '${bp.productionFr} Intègre aussi « ${w0.word} » (${w0.translationFr}).'
            : bp.productionFr,
        'mustUseWords': cycle > 0 ? [w0.word, w1.word] : bp.mustUse,
        'targetRuleTag': bp.tag,
      },
      'dayWords': dayWords
          .map((w) => {
                'id': w.id,
                'word': w.word,
                'chunk': w.chunk,
                'translationFr': w.translationFr,
                'phonetic': w.phonetic,
                'category': w.category,
                'example': w.examples.first,
              })
          .toList(),
    };

    return _applyDiagnosticsToDay(
      result,
      dayNumber: dayNumber,
      dayWords: dayWords,
      weakTags: weakTags,
      skillProfile: skillProfile,
      consolidation: consolidation,
    );
  }

  static Future<Map<String, dynamic>> loadExtraPracticeBatch({
    required int dayNumber,
    required int cycle,
    String goal = 'both',
    List<String> weakTags = const [],
  }) async {
    final words = await loadWords();
    final traps = await loadFrenchTraps();
    final comprehensionItems = await loadComprehensionItems();

    final wordSource = _wordsForDay(words, dayNumber, goal);
    final startIdx = ((dayNumber + 13).abs() * 3 + cycle * 5) % wordSource.length;
    final batchWords = [
      wordSource[startIdx % wordSource.length],
      wordSource[(startIdx + 1) % wordSource.length],
      wordSource[(startIdx + 2) % wordSource.length],
    ];

    final pool = dayNumber <= 0
        ? _basicsBlueprints
        : dayNumber <= 30
            ? _level1Blueprints
            : dayNumber <= 60
                ? _level2Blueprints
                : _level3Blueprints;
    final bp = pool[(dayNumber.abs() + cycle) % pool.length];
    final trap = traps[(dayNumber.abs() + cycle * 3) % traps.length];
    final contraction = _contractionDrills[(dayNumber.abs() + cycle) % _contractionDrills.length];

    final w0 = batchWords[0];
    final w1 = batchWords[1];
    final w2 = batchWords[2];
    final s0 = w0.examples[cycle % w0.examples.length];
    final s1 = w1.examples[(cycle + 1) % w1.examples.length];
    final s2 = w2.examples[(cycle + 2) % w2.examples.length];

    final escapedW0 = RegExp.escape(w0.word);
    final hasCloze = RegExp('\\b$escapedW0\\b', caseSensitive: false).hasMatch(s0);
    final clozeQ = hasCloze
        ? s0.replaceFirst(RegExp('\\b$escapedW0\\b', caseSensitive: false), '___')
        : bp.fillQ;

    final readingPassage = _pickComprehension(
        items: comprehensionItems, mode: 'read', dayNumber: dayNumber, goal: goal, cycle: cycle);
    final listeningPassage = _pickComprehension(
        items: comprehensionItems, mode: 'listen', dayNumber: dayNumber, goal: goal, cycle: cycle);

    final exercises = <Map<String, dynamic>>[
      {
        'id': 'extra-$dayNumber-$cycle-1',
        'type': 'listen',
        'promptFr': 'Cycle +$cycle · Écoute le message complet et réponds :',
        'q': listeningPassage['question'],
        'audioText': listeningPassage['text'],
        'options': listeningPassage['options'],
        'answer': listeningPassage['answer'],
        'rule': 'Écoute le sens général, puis repère le détail demandé.',
        'tag': 'listening',
      },
      {
        'id': 'extra-$dayNumber-$cycle-read',
        'type': 'read',
        'promptFr': 'Lis le passage puis réponds à la question de compréhension :',
        'readingText': readingPassage['text'],
        'q': readingPassage['question'],
        'options': readingPassage['options'],
        'answer': readingPassage['answer'],
        'rule': 'Repère les détails du passage qui permettent de justifier ta réponse.',
        'tag': 'reading',
      },
      {
        'id': 'extra-$dayNumber-$cycle-2',
        'type': 'fill',
        'promptFr': hasCloze
            ? 'Cycle +$cycle · Complète avec « ${w0.translationFr} » :'
            : 'Cycle +$cycle · Complète la structure :',
        'q': clozeQ,
        'answer': hasCloze ? w0.word : bp.fillAns,
        'rule': hasCloze ? '${w0.word} = ${w0.translationFr}.' : bp.rule,
        'tag': hasCloze ? 'vocab' : bp.tag,
      },
      {
        'id': 'extra-$dayNumber-$cycle-3',
        'type': 'dictation',
        'promptFr': 'Cycle +$cycle · Dictée active :',
        'audioText': s1,
        'q': 'Écoute puis écris exactement la phrase entendue.',
        'answer': s1,
        'rule': 'Mot clé : "${w1.chunk}" (${w1.translationFr}).',
        'tag': 'dictation',
      },
      {
        'id': 'extra-$dayNumber-$cycle-4',
        'type': 'choice',
        'promptFr': 'Piège francophone & grammaire :',
        'q': trap['q'],
        'options': trap['options'],
        'answer': trap['answer'],
        'rule': trap['ruleFr'],
        'tag': trap['ruleTag'],
      },
      {
        'id': 'extra-$dayNumber-$cycle-5',
        'type': 'listen',
        'promptFr': 'Oral rapide (${dayNumber >= 31 ? "1.1x" : "1.0x"}) :',
        'q': contraction['q'],
        'audioText': contraction['audioText'],
        if (dayNumber >= 31) 'audioRate': 1.1,
        'options': contraction['options'],
        'answer': contraction['answer'],
        'rule': contraction['rule'],
        'tag': 'listening',
      },
      {
        'id': 'extra-$dayNumber-$cycle-6',
        'type': 'speak',
        'promptFr': 'Production orale rapide (< 12 s) :',
        'q': s2,
        'timeLimitSec': 12,
        'answer': s2,
        'rule': 'Bloc oral : "${w2.chunk}" (${w2.translationFr}).',
        'tag': 'pronunciation',
      },
    ];

    if (weakTags.isNotEmpty) {
      final tag = weakTags[(dayNumber.abs() + cycle) % weakTags.length];
      final diag = _diagnosticDrills[tag];
      if (diag != null) {
        exercises.insert(2, {
          'id': 'extra-$dayNumber-$cycle-diag',
          'type': 'choice',
          'promptFr': 'Renforcement ciblé ($tag) :',
          'q': diag['q'],
          'options': diag['options'],
          'answer': diag['answer'],
          'rule': diag['rule'],
          'tag': tag,
        });
      }
    }

    return {
      'day': dayNumber,
      'theme': 'Approfondissement +$cycle · ${bp.theme}',
      'targetRuleTag': bp.tag,
      'model': {
        'text': '$s0 $s1',
        'translationFr': '${w0.chunk} (${w0.translationFr}) · ${w1.chunk} (${w1.translationFr})',
      },
      'exercises': exercises,
      'production': {
        'promptFr':
            'Cycle +$cycle · Raconte une situation concrète en utilisant « ${w0.word} » et « ${w1.word} ».',
        'mustUseWords': [w0.word, w1.word],
        'targetRuleTag': bp.tag,
      },
      'dayWords': batchWords
          .map((w) => {
                'id': w.id,
                'word': w.word,
                'chunk': w.chunk,
                'translationFr': w.translationFr,
                'phonetic': w.phonetic,
                'category': w.category,
                'example': w.examples.first,
              })
          .toList(),
    };
  }
}
