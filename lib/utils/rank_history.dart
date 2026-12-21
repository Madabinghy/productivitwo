import 'dart:math' as math;

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';

/// L'historique des rangs (maquette validée 2026-12-21) : le rang de chaque fin de journée, mois par mois. Rien de
/// stocké, tout est recalculé des chronos.

/// Sous ce temps tracé sur 7 jours (16 h par jour), les chronos ont trop de trous pour un rang juste.
const kHistoryTracedMin = 7 * 16 * 60;
const kHistoryMaxDays = 400;

DateTime _day(DateTime d, int plus) => DateTime(d.year, d.month, d.day + plus);
int _between(DateTime a, DateTime b) => (b.difference(a).inHours + 12) ~/ 24;

/// Le premier jour de l'historique : la première semaine pleine de chronos bien tracés ; sans jamais y arriver (on ne
/// trace que son travail), 7 jours après le premier chrono. Null sans chrono.
DateTime? historyStart({required List<Session> sessions, required DateTime now, int dayStartMin = 0}) {
  final today = livedDayOf(now, dayStartMin);
  final oldest = _day(today, -kHistoryMaxDays - 6);
  DateTime? first;
  for (final s in sessions) {
    if (s.deleted) continue;
    final d = livedDayOf(s.startAt, dayStartMin);
    if (first == null || d.isBefore(first)) first = d;
  }
  if (first == null || first.isAfter(today)) return null;
  if (first.isBefore(oldest)) first = oldest;
  final n = _between(first, today) + 1;
  final traced = List<int>.filled(n, 0);
  for (final s in sessions) {
    if (s.deleted) continue;
    final end = s.endAt ?? now;
    var i = _between(first, livedDayOf(s.startAt, dayStartMin));
    for (i = math.max(0, i); i < n; i++) {
      final from = _day(first, i).add(Duration(minutes: dayStartMin)), to = livedDayEnd(_day(first, i), dayStartMin);
      if (!end.isAfter(from)) break;
      final a = s.startAt.isAfter(from) ? s.startAt : from, b = end.isBefore(to) ? end : to;
      if (b.isAfter(a)) traced[i] += b.difference(a).inMinutes;
    }
  }
  var sum = 0;
  for (var i = 0; i < n; i++) {
    sum += traced[i];
    if (i >= 7) sum -= traced[i - 7];
    if (i >= 6 && sum >= kHistoryTracedMin) return _day(first, i);
  }
  return n > 6 ? _day(first, 6) : null;
}

/// Un mois de l'historique.
class RankMonth {
  final int year, month;
  final List<RankDay> days;
  const RankMonth(this.year, this.month, this.days);

  int get low => days.map((d) => d.level).reduce(math.min);
  int get high => days.map((d) => d.level).reduce(math.max);
  double get mean => days.fold(0, (a, d) => a + d.level) / days.length;
  bool get current => days.last.today;

  /// Commencé en cours de route : son plus bas ne se compare pas aux autres.
  bool get partial => days.first.day.day > 1;
  RankDay? at(int day) {
    for (final d in days) {
      if (d.day.day == day) return d;
    }
    return null;
  }

  /// Le jour montré à l'ouverture : aujourd'hui, sinon le meilleur du mois.
  RankDay get shown => current ? days.last : days.firstWhere((d) => d.level == high);
}

/// Les mois, du plus récent au plus ancien.
List<RankMonth> rankMonths(List<RankDay> days) {
  final out = <RankMonth>[];
  for (final d in days) {
    if (out.isEmpty || out.last.month != d.day.month || out.last.year != d.day.year) out.add(RankMonth(d.day.year, d.day.month, []));
    out.last.days.add(d);
  }
  return out.reversed.toList();
}

/// « Ton plancher monte : 8, puis 11, puis 14 » : le plus bas des trois derniers mois comparables (un mois entamé en
/// route ne compte pas, le mois en cours à partir du 10). Null à moins de deux. Le sens : 1 monte, −1 baisse, 0 ni l'un ni l'autre.
(String, int)? floorTrend(List<RankMonth> months) {
  final lows = [
    for (final m in months)
      if (!m.partial && (!m.current || m.days.length >= 10)) m.low,
  ].take(3).toList().reversed.toList();
  if (lows.length < 2) return null;
  var up = true, down = true;
  for (var i = 1; i < lows.length; i++) {
    if (lows[i] <= lows[i - 1]) up = false;
    if (lows[i] >= lows[i - 1]) down = false;
  }
  final verb = up ? 'Ton plancher monte' : (down ? 'Ton plancher baisse' : 'Ton plancher');
  return ('$verb : ${lows.join(', puis ')}', up ? 1 : (down ? -1 : 0));
}

const _months = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
String monthTitle(RankMonth m) => _months[m.month - 1];
