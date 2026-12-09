
class AppDateUtils {
  AppDateUtils._();

  /// Retourne uniquement la date, sans les heures.
  static DateTime normalize(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// Ajoute un nombre de jours à une date.
  static DateTime addDays(DateTime date, int days) {
    final normalizedDate = normalize(date);

    return normalizedDate.add(
      Duration(days: days),
    );
  }

  /// Vérifie si une date correspond à aujourd'hui.
  static bool isToday(DateTime date) {
    final today = normalize(DateTime.now());
    final targetDate = normalize(date);

    return today == targetDate;
  }

  /// Vérifie si une révision est arrivée à échéance.
  static bool isDue(DateTime dueDate) {
    final today = normalize(DateTime.now());
    final targetDate = normalize(dueDate);

    return targetDate.isBefore(today) ||
        targetDate.isAtSameMomentAs(today);
  }

  /// Retourne le nombre de jours restants avant une révision.
  static int daysRemaining(DateTime dueDate) {
    final today = normalize(DateTime.now());
    final targetDate = normalize(dueDate);

    return targetDate.difference(today).inDays;
  }

  /// Retourne une date sous forme YYYY-MM-DD.
  static String formatDate(DateTime date) {
    final normalizedDate = normalize(date);

    final year = normalizedDate.year.toString();
    final month = normalizedDate.month.toString().padLeft(2, '0');
    final day = normalizedDate.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }
}

