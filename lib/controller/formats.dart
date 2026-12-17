/// Dates, prix et pluriels, écrits de la même façon partout sur le site.
library;

const _mois = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

const _jours = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

String _deux(int value) => value.toString().padLeft(2, '0');

/// « 14 décembre 2026 »
String dateLongue(DateTime? date) => date == null
    ? 'Date à confirmer'
    : '${date.day} ${_mois[date.month - 1]} ${date.year}';

/// « 14/12/2026 »
String dateChiffres(DateTime? date) => date == null
    ? 'Date à confirmer'
    : '${_deux(date.day)}/${_deux(date.month)}/${date.year}';

/// « lun. 14 déc. »
String dateCourte(DateTime? date) {
  if (date == null) return 'Date à confirmer';
  final jour = _jours[date.weekday - 1].substring(0, 3);
  final mois = _mois[date.month - 1];
  return '$jour. ${date.day} ${mois.length > 4 ? '${mois.substring(0, 3)}.' : mois}';
}

/// « mars 2026 »
String moisAnnee(DateTime? date) =>
    date == null ? '' : '${_mois[date.month - 1]} ${date.year}';

/// « 07:30 »
String heureMinute(DateTime date) =>
    '${_deux(date.hour)}:${_deux(date.minute)}';

/// « aujourd'hui », « demain », « hier », sinon « lun. 14 déc. »
String jourRelatif(DateTime? date, {DateTime? now}) {
  if (date == null) return 'Date à confirmer';
  final today = now ?? DateTime.now();
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  return switch (days) {
    0 => 'aujourd’hui',
    1 => 'demain',
    -1 => 'hier',
    _ => dateCourte(date),
  };
}

/// Temps restant avant un départ : « dans 3 jours », « dans 2 h », « dans 12 min ».
String dansCombien(DateTime date, {DateTime? now}) {
  final left = date.difference(now ?? DateTime.now());
  if (left.isNegative) return 'c’est l’heure';
  if (left.inMinutes < 1) return 'maintenant';
  if (left.inMinutes < 60) return 'dans ${left.inMinutes} min';
  if (left.inHours < 24) {
    final minutes = left.inMinutes % 60;
    return minutes == 0
        ? 'dans ${left.inHours} h'
        : 'dans ${left.inHours} h ${_deux(minutes)}';
  }
  return 'dans ${pluriel((left.inHours / 24).round(), 'jour')}';
}

/// « 5 000 »
String nombre(num value) {
  final text = value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
  return text.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
}

/// « 5 000 FCFA »
String montant(num value) => '${nombre(value)} FCFA';

/// « 1 trajet », « 3 trajets ». [plusieurs] pour les pluriels irréguliers.
String pluriel(int count, String mot, {String? plusieurs}) =>
    '$count ${count > 1 ? plusieurs ?? '${mot}s' : mot}';

/// « 4,6 »
String noteSur5(double note) => note.toStringAsFixed(1).replaceAll('.', ',');

/// Première lettre en majuscule.
String majuscule(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

/// Pose des espaces insécables là où le français en veut : la ponctuation
/// double et les guillemets restent collés à leur mot en fin de ligne.
String insecable(String text) => text
    .replaceAllMapped(RegExp(r' (?=[?!:;»€])'), (_) => '\u00A0')
    .replaceAll('« ', '«\u00A0');
