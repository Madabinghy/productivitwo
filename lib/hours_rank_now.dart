import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/week_hours.dart';

/// Le rang à afficher maintenant. Pendant « Le minimum », il est FIGÉ : c'est celui du début de la période, il ne
/// monte ni ne descend ([frozen], choix user 2026-12-09) ; [real] reste le rang des heures réelles.
class HoursRankNow {
  final HoursRank rank, real;
  final bool frozen;
  /// Le plus haut rang atteint : au-dessus, les noms sont cachés.
  final int? top;
  const HoursRankNow({required this.rank, required this.real, required this.frozen, required this.top});
}

DateTime? _startOfLivedDay(String ymd, int dayStartMin) {
  final d = ymd.replaceAll('-', '');
  if (d.length != 8) return null;
  final y = int.tryParse(d.substring(0, 4)), m = int.tryParse(d.substring(4, 6)), day = int.tryParse(d.substring(6, 8));
  if (y == null || m == null || day == null) return null;
  return DateTime(y, m, day).add(Duration(minutes: dayStartMin));
}

HoursRankNow hoursRankNow(AppLogic logic, WeekHours h) {
  final real = rankOf(h.activeMin);
  final min = logic.minimumNow;
  final at = min == null ? null : _startOfLivedDay(min.from, logic.dayStartMin);
  if (at == null || !at.isBefore(DateTime.now())) {
    return HoursRankNow(rank: real, real: real, frozen: false, top: logic.hoursRankTop);
  }
  // Le rang figé ne bouge pas de la période : calculé une fois par période et par état des chronos.
  final key = '${min!.from}|${logic.dayStartMin}|${logic.state.sessions.length}|${leisureActivityIds.length}';
  if (_frozenKey != key) {
    _frozenKey = key;
    _frozenMin = weekHours(sessions: logic.state.sessions, activities: logic.state.activities, leisureIds: leisureActivityIds, now: at).activeMin;
  }
  return HoursRankNow(rank: rankOf(_frozenMin), real: real, frozen: true, top: logic.hoursRankTop);
}

String? _frozenKey;
int _frozenMin = 0;
