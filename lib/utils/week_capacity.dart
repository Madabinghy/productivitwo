/// Limites d'effort par jour de semaine et journée active (maquette validée 2026-12-22 « Capacité et cible réunies »).
/// Un seul chiffre par jour, l'effort visé ; une limite est facultative et revient chaque semaine. L'ancienne capacité
/// (`data/meta.weekCapacityMin`) n'est plus lue : elle comptait le temps posé, pas le temps actif.
library;

import 'package:flutter/foundation.dart' show mapEquals;

const List<String> kWeekDayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// Clé `mon..sun` d'une date (DateTime.weekday : 1 = lundi).
String weekDayKey(DateTime d) => kWeekDayKeys[d.weekday - 1];

/// `data/meta.dayLimits {sat: 360, sun: 0}` : minutes actives au plus, 0 = repos, absent = libre.
class DayLimits {
  final Map<String, int> perDay;
  final DayWindow window;
  const DayLimits({this.perDay = const {}, this.window = kDefaultDayWindow});

  /// La limite posée ce jour-là ; null = libre.
  int? of(DateTime d) => perDay[weekDayKey(d)];
  bool isRest(DateTime d) => of(d) == 0;

  /// L'effort le plus haut qu'on vise ce jour-là : sa limite, sinon la longueur de la journée active.
  int maxFor(DateTime d) {
    final l = of(d);
    return l != null && l < window.spanMin ? l : window.spanMin;
  }

  /// Une limite aussi longue que la journée active n'en est plus une.
  DayLimits withLimit(String day, int? min) {
    final next = {...perDay}..remove(day);
    if (min != null && min < window.spanMin) next[day] = min < 0 ? 0 : min;
    return DayLimits(perDay: next, window: window);
  }

  /// L'heure pleine suivante dans le sens de [by] ; un jour libre part de [current], l'effort visé du moment.
  DayLimits step(String day, int by, {required int current}) {
    final from = perDay[day];
    if (from == null) return by > 0 ? this : withLimit(day, ((current - 1) ~/ 60) * 60);
    return withLimit(day, by > 0 ? (from ~/ 60 + 1) * 60 : ((from + 59) ~/ 60 - 1) * 60);
  }

  static DayLimits from(dynamic limits, dynamic window) => DayLimits(perDay: {
        if (limits is Map)
          for (final k in kWeekDayKeys)
            if (limits[k] case final num v when v >= 0 && v <= 24 * 60) k: v.toInt(),
      }, window: parseDayWindow(window));

  bool sameAs(DayLimits o) => o.window == window && mapEquals(o.perDay, perDay);
}

/// Journée active : plage horaire (minutes depuis minuit) dans laquelle les
/// blocs comptent pour la charge et les créneaux
/// proposés. Stockée dans `data/meta.dayWindow` = `{startMin, endMin}`.
/// Défaut 8 h → 22 h ; quelqu'un qui se lève à 4 h règle 4 h → 20 h.
class DayWindow {
  final int startMin;
  final int endMin;
  const DayWindow(this.startMin, this.endMin);

  int get spanMin => endMin - startMin;
  String get label => '${_h(startMin)} → ${_h(endMin)}';

  static String _h(int min) =>
      min % 60 == 0 ? '${min ~/ 60} h' : '${min ~/ 60} h ${(min % 60).toString().padLeft(2, '0')}';

  Map<String, int> toJson() => {'startMin': startMin, 'endMin': endMin};

  @override
  bool operator ==(Object o) => o is DayWindow && o.startMin == startMin && o.endMin == endMin;
  @override
  int get hashCode => Object.hash(startMin, endMin);
}

const DayWindow kDefaultDayWindow = DayWindow(8 * 60, 22 * 60);
const int kDayWindowMinSpan = 4 * 60;

/// Valide une plage : début ≥ 0 h, fin ≤ 24 h, au moins 4 h d'écart.
bool isValidDayWindow(int startMin, int endMin) =>
    startMin >= 0 && endMin <= 24 * 60 && endMin - startMin >= kDayWindowMinSpan;

/// Lit `data/meta.dayWindow` ; toute valeur absente ou incohérente retombe
/// au défaut.
DayWindow parseDayWindow(dynamic raw) {
  if (raw is! Map) return kDefaultDayWindow;
  int? n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v');
  final s = n(raw['startMin']), e = n(raw['endMin']);
  if (s == null || e == null || !isValidDayWindow(s, e)) return kDefaultDayWindow;
  return DayWindow(s, e);
}
