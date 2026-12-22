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
