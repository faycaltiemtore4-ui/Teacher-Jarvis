
class JarvisExplanation {
  final String explainFr;
  final String tipFr;

  const JarvisExplanation({
    required this.explainFr,
    required this.tipFr,
  });

  /// Crée une explication à partir des données JSON.
  factory JarvisExplanation.fromJson(
      Map<String, dynamic> json,
      ) {
    return JarvisExplanation(
      explainFr: json['explain_fr'] as String,
      tipFr: json['tip_fr'] as String,
    );
  }

  /// Convertit l'explication en JSON.
  Map<String, dynamic> toJson() {
    return {
      'explain_fr': explainFr,
      'tip_fr': tipFr,
    };
  }
}
