import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/duration_fmt.dart';
import 'package:productivitwo_v1/utils/objective_trajectory.dart';

/// Un objectif dont l'échéance est passée attend une décision : atteint,
/// continuer ou archiver. Fonctions pures.

bool isObjectiveEnded(StrategicObjective o, DateTime now) {
  final end = o.endDate;
  if (o.status != 'active' || end == null) return false;
  return DateTime(now.year, now.month, now.day).isAfter(DateTime(end.year, end.month, end.day));
}

/// Les objectifs à conclure, le plus anciennement fini d'abord.
List<StrategicObjective> endedObjectives(List<StrategicObjective> all, DateTime now) =>
    all.where((o) => isObjectiveEnded(o, now)).toList()..sort((a, b) => a.endDate!.compareTo(b.endDate!));

class ObjectivePath {
  /// Part du chemin parcourue entre le départ et la cible (null = pas de métrique ou pas de relevé).
  final int? pct;
  final bool reached;

  /// « 90 → 86,5 kg · cible 84 kg ».
  final String? metricLine;

  /// « 42h investies sur 48h visées ».
  final String? timeLine;
  const ObjectivePath({this.pct, this.reached = false, this.metricLine, this.timeLine});

  String get headline => reached
      ? 'Cible atteinte'
      : pct != null
          ? '$pct % du chemin parcouru'
          : timeLine != null
              ? 'Le temps que tu y as mis'
              : 'Arrivé à son terme';
}

String metricValueLabel(double v, String? unit) {
  final n = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
  return unit == null || unit.isEmpty ? n : '$n $unit';
}

/// Ce que l'objectif a donné, arrêté au soir de son échéance pour le temps.
ObjectivePath objectivePath(StrategicObjective o, List<Session> sessions, DateTime now) {
  int? pct;
  var reached = false;
  String? metricLine;
  final m = o.metric;
  final last = latestReading(o);
  if (m != null && last != null) {
    final span = m.targetValue - m.startValue;
    final ratio = span == 0 ? (last.value == m.targetValue ? 1.0 : 0.0) : (last.value - m.startValue) / span;
    reached = ratio >= 1;
    pct = (ratio.clamp(0.0, 1.0) * 100).floor();
    metricLine =
        '${metricValueLabel(m.startValue, null)} → ${metricValueLabel(last.value, m.unit)} · cible ${metricValueLabel(m.targetValue, m.unit)}';
  }
  String? timeLine;
  if (o.timeCommitments.isNotEmpty) {
    final end = o.endDate;
    var until = now;
    if (end != null) {
      final close = DateTime(end.year, end.month, end.day + 1);
      if (close.isBefore(now)) until = close;
    }
    final start = objectiveStart(o);
    final done = committedMinutesSince(o, sessions, start, until);
    final total = expectedMinutesAt(o, start, until, until);
    if (done > 0) timeLine = '${fmtMin(done)} investies${total > 0 ? ' sur ${fmtMin(total)} visées' : ''}';
  }
  return ObjectivePath(pct: pct, reached: reached, metricLine: metricLine, timeLine: timeLine);
}

/// « À ce rythme » : le jour où la métrique touche sa cible si elle continue
/// comme depuis le départ. Null si elle n'avance pas vers la cible, si elle y
/// est déjà, ou si l'on a moins de [minDays] jours de recul.
DateTime? projectedTargetDay(StrategicObjective o, {int minDays = 7, int maxDays = 730}) {
  final m = o.metric;
  final last = latestReading(o);
  final at = last == null ? null : DateTime.tryParse(last.date);
  if (m == null || last == null || at == null) return null;
  final start = objectiveStart(o);
  final days = DateTime.utc(at.year, at.month, at.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  final span = m.targetValue - m.startValue;
  if (days < minDays || span == 0) return null;
  final ratio = (last.value - m.startValue) / span;
  if (ratio <= 0 || ratio >= 1) return null;
  final total = (days / ratio).ceil();
  if (total - days > maxDays) return null;
  return DateTime(start.year, start.month, start.day + total);
}
