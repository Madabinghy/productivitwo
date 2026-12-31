import 'dart:math' as math;

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName, isRestName;

/// Les 7 derniers jours glissants (maquette validée 2026-11-11 « Jauge des 168 heures ») : la fenêtre est
/// toujours maintenant − 168 h → maintenant, minute par minute. Une minute n'est comptée qu'une fois :
/// sommeil d'abord (sieste comprise), puis détente (2026-11-18 : les activités des domaines de nature Détente),
/// puis les heures ACTIVES, en deux côtés depuis le 2026-12-29 (maquette validée « Heures actives, projets et
/// bien-être ») : bien-être (ce qu'on fait pour soi, repas et douche compris) puis projets, le reste. Ce qui n'est
/// couvert par aucun chrono est « dans le flou ».
const kWeekHoursMin = 168 * 60;

/// « À fond » : tout le temps d'ici demain à la même heure, sauf la nuit ([WeekHours.sleepAheadMin]).
const kFullDayMin = 24 * 60;

/// La nuit retirée de « Demain à fond » (demande user 2026-12-12 : personne n'est actif 24 h) : la durée de
/// sommeil prévue, à l'heure SUPÉRIEURE (6 h 30 → 7 h), pour un chiffre rond. Les repas ne sont pas retirés.
int sleepAheadOf(int nightMin) => nightMin <= 0 ? 0 : (((nightMin + 59) ~/ 60) * 60).clamp(0, kFullDayMin);

class WeekHours {
  /// Les heures actives, projets ET bien-être : c'est ce total qui compte pour le rang.
  final int activeMin;
  /// La part de [activeMin] passée pour soi (bien-être) ; le reste va aux projets ([projectMin]).
  final int wellMin;
  final int sleepMin;
  /// Temps de détente (loisirs, jeux, repos choisi) : jamais compté comme actif.
  final int leisureMin;
  /// Heures actives des 168 h d'avant (maintenant − 336 h → maintenant − 168 h).
  final int prevActiveMin;
  final int prevLeisureMin;
  /// Heures actives des 24 premières heures de la fenêtre : elles en sortent d'ici demain à la même heure.
  final int leavingMin;
  /// Minutes actives par jour calendaire, du plus ancien (en partie dans la fenêtre) à aujourd'hui.
  final List<int> dayActive;
  /// Minutes de bien-être par jour calendaire (part de [dayActive]), mêmes jours ; vide = aucune.
  final List<int> dayWell;
  /// Minutes de détente par jour calendaire, mêmes jours que [dayActive].
  final List<int> dayLeisure;
  final List<DateTime> days;
  /// Ce qui tourne maintenant (l'aiguille) et ce qui tournait il y a 7 jours à la même minute (le triangle) :
  /// la minute qui sort de la fenêtre, et celle qui la remplace.
  final HoursKind nowKind, pastKind;
  final String? nowName, pastName;
  /// La nuit d'ici demain à la même heure, en heures pleines ([sleepAheadOf]) : « à fond » ne la compte pas.
  /// 0 = pas de nuit connue (24 h pleines, comme avant).
  final int sleepAheadMin;
  /// Le domaine qui pèse le plus dans chaque partie (id), et sa couleur ARGB : la partie se dessine à la couleur que
  /// l'utilisateur a choisie (demande user 2026-12-30). Absent = la couleur d'origine de la partie.
  final Map<HoursKind, String> topDomain;
  final Map<HoursKind, int> kindColors;
  const WeekHours({
    required this.activeMin,
    required this.sleepMin,
    required this.prevActiveMin,
    required this.leavingMin,
    required this.dayActive,
    required this.days,
    this.wellMin = 0,
    this.dayWell = const [],
    this.leisureMin = 0,
    this.prevLeisureMin = 0,
    this.dayLeisure = const [],
    this.nowKind = HoursKind.free,
    this.pastKind = HoursKind.free,
    this.nowName,
    this.pastName,
    this.sleepAheadMin = 0,
    this.topDomain = const {},
    this.kindColors = const {},
  });
  int get trackedMin => activeMin + leisureMin + sleepMin;
  int get projectMin => activeMin - wellMin;
  int get untrackedMin => (kWeekHoursMin - trackedMin).clamp(0, kWeekHoursMin);
  int get deltaMin => activeMin - prevActiveMin;
  /// Les heures actives demain à la même heure si rien n'est fait d'ici là : les 24 premières heures de la fenêtre
  /// sont sorties.
  int get tomorrowActiveMin => (activeMin - leavingMin).clamp(0, activeMin);
  /// La part du vert qui reste demain (0 = tout sort, 1 = rien ne sort) : au-delà, il est foncé sur le cadran.
  double get tomorrowShare => activeMin <= 0 ? 1 : tomorrowActiveMin / activeMin;
  /// Ce qu'on peut faire d'actif d'ici demain à la même heure en y allant à fond : 24 h moins la nuit.
  int get fullDayMin => (kFullDayMin - sleepAheadMin).clamp(0, kFullDayMin);
  /// Les heures actives demain à la même heure en y allant à fond (maquette validée 2026-11-20 ; depuis le
  /// 2026-12-12 sans la nuit) : les 24 premières heures de la fenêtre sont sorties, [fullDayMin] sont entrées.
  /// Un plafond.
  int get fullTomorrowActiveMin => math.min(kWeekHoursMin, tomorrowActiveMin + fullDayMin);
  /// Ce que le vert gagne d'ici demain à fond (jamais négatif : s'il sort plus qu'il ne peut entrer, rien).
  int get fullGainMin => math.max(0, fullTomorrowActiveMin - activeMin);
  /// Moyenne d'heures actives par jour sur la fenêtre.
  double get perDayMin => activeMin / 7;
  /// Le jour le plus actif de la fenêtre (index dans [days]), -1 si rien.
  int get bestDay {
    var best = -1;
    for (var i = 0; i < dayActive.length; i++) {
      if (dayActive[i] > 0 && (best < 0 || dayActive[i] > dayActive[best])) best = i;
    }
    return best;
  }
}

/// « 30 min » sous une heure, « 3 h » au-delà (arrondi à l'heure) : une petite
/// durée ne s'affiche jamais « 0 h » ni « 1 h ».
String spanLabel(int min) => min <= 0 ? '0 h' : (min < 60 ? '$min min' : '${(min / 60).round()} h');

/// Une durée à la minute : « 45 min », « 12 h », « 12 h 27 ».
String spanExact(int min) {
  if (min < 60) return '${min < 0 ? 0 : min} min';
  final m = min % 60;
  return m == 0 ? '${min ~/ 60} h' : '${min ~/ 60} h ${m.toString().padLeft(2, '0')}';
}

/// « 55 h actives · −12 h 27 » : où sera le vert demain à la même heure si rien n'est fait, et ce qui sort d'ici là.
String hoursTomorrowLabel(WeekHours h) =>
    h.leavingMin > 0 ? '${spanLabel(h.tomorrowActiveMin)} actives · −${spanExact(h.leavingMin)}' : '${spanLabel(h.activeMin)} actives · rien ne sort';

/// « 79 h actives · +11 h 33 » : où sera le vert demain à la même heure en y allant à fond, et ce qu'il gagne d'ici là.
String hoursFullLabel(WeekHours h) => '${spanLabel(h.fullTomorrowActiveMin)} actives · +${spanExact(h.fullGainMin)}';

/// Les morceaux du compteur en part du cadran : projets · bien-être · détente ·
/// sommeil · libre. Un morceau non nul n'est jamais dessiné plus petit
/// que [minFrac] (3° sur 240) ; le temps libre absorbe la différence. Seul le
/// dessin a un plancher : les totaux affichés restent exacts.
List<double> gaugeFractions(WeekHours h, {double minFrac = 3 / 240}) {
  final out = [
    for (final m in [h.projectMin, h.wellMin, h.leisureMin, h.sleepMin])
      m <= 0 ? 0.0 : (m / kWeekHoursMin < minFrac ? minFrac : m / kWeekHoursMin),
  ];
  final used = out.fold<double>(0, (a, b) => a + b);
  if (used >= 1) return [for (final f in out) f / used, 0.0];
  return [...out, 1 - used];
}

/// Le cadran : un arc de 240° qui part en bas à gauche (angles en radians, sens des aiguilles d'une montre).
const kGaugeStart = 150 * math.pi / 180;
const kGaugeSweep = 240 * math.pi / 180;
const _gaugeGap = 1.3 * math.pi / 180;

/// Un morceau plein du cadran : sa catégorie, son début, sa longueur dessinée ([len], joint retiré) et sa part ([sweep]).
class GaugeArc {
  final HoursKind kind;
  final double start, len, sweep;
  const GaugeArc(this.kind, this.start, this.len, this.sweep);
}

/// Où tout se pose sur le cadran. Depuis le 2026-12-30 (demande user), la jauge dit TOUT le temps tracé sur 168 h :
/// sans chrono, l'aiguille retombe où les heures actives en seront demain ([idleAt]) ; un chrono qui tourne l'amène au bout de SA partie ([needleAt]),
/// pour qu'elle tombe toujours sur une valeur qui se lit (retour user : au milieu, elle ne disait rien).
/// Les deux barres dessous donnent le détail.
/// [marks] : le bout de chaque partie, où se pose le triangle de ce qui tournait il y a 7 jours (rien de tracé : absent).
class GaugeLayout {
  /// Dans l'ordre du cadran : sommeil, détente, bien-être, projets (les morceaux vides sont absents).
  final List<GaugeArc> arcs;
  /// [activeStart] / [activeLen] : les heures actives entières, bien-être puis projets.
  final double activeStart, activeLen, trackedEnd;
  /// Là où les heures actives s'arrêteront demain si rien n'est fait : au-delà, elles sont foncées.
  final double idleAt;
  /// L'aiguille : le bout de la partie qui tourne ; sans chrono, là où les heures actives retombent demain ([idleAt]).
  final double needleAt;
  final Map<HoursKind, double> marks;
  const GaugeLayout({
    required this.arcs,
    required this.activeStart,
    required this.activeLen,
    required this.trackedEnd,
    required this.idleAt,
    required this.needleAt,
    required this.marks,
  });
  double get end => kGaugeStart + kGaugeSweep;
  double get activeEnd => activeStart + activeLen;
}

GaugeLayout gaugeLayout(WeekHours h) {
  final f = gaugeFractions(h);
  const kinds = [HoursKind.active, HoursKind.well, HoursKind.leisure, HoursKind.sleep];
  final arcs = <GaugeArc>[];
  final marks = <HoursKind, double>{};
  var a = kGaugeStart;
  double? from;
  var activeLen = 0.0;
  // Le socle d'abord : sommeil, détente, puis les heures actives (bien-être, projets).
  for (final i in const [3, 2, 1, 0]) {
    final sweep = kGaugeSweep * f[i];
    if (sweep <= 0) continue;
    final len = sweep > _gaugeGap * 2.3 ? sweep - _gaugeGap : sweep;
    marks[kinds[i]] = a + len;
    arcs.add(GaugeArc(kinds[i], a, len, sweep));
    if (i <= 1) {
      from ??= a;
      activeLen = a + len - from;
    }
    a += sweep;
  }
  final trackedEnd = a;
  final activeStart = from ?? trackedEnd;
  final idleAt = activeStart + activeLen * h.tomorrowShare;
  // Rien ne tourne : l'aiguille retombe là où les heures actives s'arrêteront demain si rien n'est fait.
  final last = arcs.isEmpty ? kGaugeStart : arcs.last.start + arcs.last.len;
  final needleAt = h.nowKind == HoursKind.free && activeLen > 0 ? idleAt : marks[h.nowKind] ?? last;
  return GaugeLayout(arcs: arcs, activeStart: activeStart, activeLen: activeLen, trackedEnd: trackedEnd, idleAt: idleAt, needleAt: needleAt, marks: marks);
}

/// Ce qu'une minute contient, du plus faible au plus fort : une minute couverte par deux chronos prend le plus fort.
/// [active] = les projets, [well] = le bien-être : les deux sont des heures actives ([isActiveKind]).
enum HoursKind { free, active, well, leisure, sleep }

bool isActiveKind(HoursKind k) => k == HoursKind.active || k == HoursKind.well;

int _rank(HoursKind k) => HoursKind.values.indexOf(k);

/// Les besoins de base (repas, douche…) comptent toujours dans le bien-être ; une sieste est du sommeil.
/// Le côté d'une activité, comme la jauge le compte (détente et bien-être déjà rangés par l'app).
HoursKind hoursKindOfActivity(Activity a, Set<String> leisureIds, Set<String> wellIds) => _kindOf(
    Session(id: '', activityId: a.id, startAt: DateTime(2000)), {a.id: a}, leisureIds, wellIds);

HoursKind _kindOf(Session s, Map<String, Activity> byId, Set<String> leisureIds, Set<String> wellIds) {
  final name = byId[s.activityId]?.name;
  if (isRestName(name)) return HoursKind.sleep;
  if (isBasicNeedName(name)) return HoursKind.well;
  if (leisureIds.contains(s.activityId)) return HoursKind.leisure;
  return wellIds.contains(s.activityId) ? HoursKind.well : HoursKind.active;
}

/// Ce qui tourne à l'instant [at] : la catégorie la plus forte parmi les chronos qui le couvrent, et son activité.
/// [running] : seul un chrono encore ouvert compte (ce qu'on fait maintenant).
(HoursKind, String?) _momentAt(DateTime at, List<Session> sessions, Map<String, Activity> byId, Set<String> leisureIds, Set<String> wellIds, DateTime now,
    {bool running = false}) {
  var kind = HoursKind.free;
  String? name;
  for (final s in sessions) {
    if (s.deleted || s.startAt.isAfter(at)) continue;
    if (running ? s.endAt != null : !(s.endAt ?? now).isAfter(at)) continue;
    final k = _kindOf(s, byId, leisureIds, wellIds);
    if (_rank(k) > _rank(kind)) {
      kind = k;
      name = byId[s.activityId]?.name;
    }
  }
  return (kind, name);
}

const _kindLabels = {
  HoursKind.free: 'Rien de tracé',
  HoursKind.active: 'Projets',
  HoursKind.leisure: 'Détente',
  HoursKind.well: 'Bien-être',
  HoursKind.sleep: 'Sommeil',
};

String hoursKindLabel(HoursKind k) => _kindLabels[k]!;

/// « Détente · Jeux vidéo » ; le nom de l'activité n'est pas répété quand il dit la même chose (« Sommeil »).
String hoursMomentLabel(HoursKind k, String? name, {bool now = false}) {
  if (k == HoursKind.free) return now ? 'aucun chrono' : 'rien de tracé';
  final label = hoursKindLabel(k);
  final n = name?.trim() ?? '';
  return n.isEmpty || n.toLowerCase() == label.toLowerCase() ? label : '$label · $n';
}

/// Ce qui tournait il y a 7 jours, en court pour la tuile d'Aujourd'hui : le nom de l'activité, sinon la nature
/// (« Sommeil »), sinon « rien ».
String hoursPastShort(WeekHours h) {
  if (h.pastKind == HoursKind.free) return 'rien';
  final n = h.pastName?.trim() ?? '';
  return n.isEmpty ? hoursKindLabel(h.pastKind) : n;
}

/// Remplit [cells] (une case par minute depuis [from]) avec la catégorie la plus forte de chaque minute ; [who] (même
/// taille) retient l'activité qui l'a remportée.
void _paint(List<HoursKind> cells, DateTime from, List<Session> sessions, Map<String, Activity> byId, Set<String> leisureIds, DateTime now,
    [Set<String> wellIds = const {}, List<String?>? who]) {
  final to = from.add(Duration(minutes: cells.length));
  for (final s in sessions) {
    if (s.deleted) continue;
    final end = s.endAt ?? now;
    if (!end.isAfter(from) || !s.startAt.isBefore(to)) continue;
    final kind = _kindOf(s, byId, leisureIds, wellIds);
    final i0 = s.startAt.isBefore(from) ? 0 : s.startAt.difference(from).inMinutes;
    final i1 = (end.isAfter(to) ? cells.length : end.difference(from).inMinutes).clamp(0, cells.length);
    for (var i = i0; i < i1; i++) {
      if (_rank(kind) <= _rank(cells[i])) continue;
      cells[i] = kind;
      if (who != null) who[i] = s.activityId;
    }
  }
}

/// [leisureIds] = les activités de détente (`leisureActivityIds`, `utils/leisure.dart`), [wellIds] = celles du
/// bien-être (`wellActivityIds`, `utils/active_sides.dart`), [domainColors] = la couleur de chaque domaine : sans elle,
/// les parties gardent leur couleur d'origine.
WeekHours weekHours({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  Set<String> leisureIds = const {},
  Set<String> wellIds = const {},
  int sleepAheadMin = 0,
  Map<String, int> domainColors = const {},
}) {
  final byId = {for (final a in activities) a.id: a};
  final nowMin = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  final start = nowMin.subtract(const Duration(minutes: kWeekHoursMin));
  final prevStart = start.subtract(const Duration(minutes: kWeekHoursMin));
  final cells = List<HoursKind>.filled(kWeekHoursMin * 2, HoursKind.free);
  final who = List<String?>.filled(cells.length, null);
  _paint(cells, prevStart, sessions, byId, leisureIds, now, wellIds, who);
  final weights = <HoursKind, Map<String, int>>{};
  var active = 0, leisure = 0, well = 0, sleep = 0, prev = 0, prevLeisure = 0, leaving = 0;
  for (var i = 0; i < kWeekHoursMin; i++) {
    if (isActiveKind(cells[i])) prev++;
    if (cells[i] == HoursKind.leisure) prevLeisure++;
  }
  final today = DateTime(now.year, now.month, now.day);
  final days = [for (var i = 7; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
  final dayActive = List<int>.filled(days.length, 0);
  final dayWell = List<int>.filled(days.length, 0);
  final dayLeisure = List<int>.filled(days.length, 0);
  for (var i = 0; i < kWeekHoursMin; i++) {
    final k = cells[kWeekHoursMin + i];
    if (k == HoursKind.free) continue;
    final dom = byId[who[kWeekHoursMin + i]]?.domainId;
    if (domainColors.containsKey(dom)) {
      final w = weights[k] ??= {};
      w[dom!] = (w[dom] ?? 0) + 1;
    }
    if (k == HoursKind.sleep) {
      sleep++;
    } else {
      final t = start.add(Duration(minutes: i));
      final d = DateTime(t.year, t.month, t.day);
      final idx = days.indexWhere((x) => x == d);
      if (k == HoursKind.leisure) {
        leisure++;
        if (idx >= 0) dayLeisure[idx]++;
      } else {
        active++;
        if (i < 24 * 60) leaving++;
        if (idx >= 0) dayActive[idx]++;
        if (k == HoursKind.well) {
          well++;
          if (idx >= 0) dayWell[idx]++;
        }
      }
    }
  }
  final (nowKind, nowName) = _momentAt(now, sessions, byId, leisureIds, wellIds, now, running: true);
  final (pastKind, pastName) = _momentAt(now.subtract(const Duration(minutes: kWeekHoursMin)), sessions, byId, leisureIds, wellIds, now);
  final top = {
    for (final e in weights.entries) e.key: e.value.entries.reduce((a, b) => b.value > a.value ? b : a).key,
  };
  return WeekHours(
    topDomain: top,
    kindColors: {for (final e in top.entries) e.key: domainColors[e.value]!},
    nowKind: nowKind,
    nowName: nowName,
    pastKind: pastKind,
    pastName: pastName,
    activeMin: active,
    wellMin: well,
    dayWell: dayWell,
    sleepMin: sleep,
    prevActiveMin: prev,
    leavingMin: leaving,
    dayActive: dayActive,
    days: days,
    leisureMin: leisure,
    prevLeisureMin: prevLeisure,
    dayLeisure: dayLeisure,
    sleepAheadMin: sleepAheadMin.clamp(0, kFullDayMin),
  );
}

/// Les heures actives de la fenêtre de 168 h qui finit à chacun des [ends] (un instant après [now] est ramené à
/// [now]). Une seule passe sur les chronos : sert à la progression du rang jour par jour.
List<int> activeMinAt({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  required List<DateTime> ends,
  Set<String> leisureIds = const {},
}) {
  if (ends.isEmpty) return const [];
  DateTime trunc(DateTime t) => DateTime(t.year, t.month, t.day, t.hour, t.minute);
  final nowMin = trunc(now);
  final stops = [for (final e in ends) e.isAfter(nowMin) ? nowMin : trunc(e)];
  var first = stops.first, last = stops.first;
  for (final e in stops) {
    if (e.isBefore(first)) first = e;
    if (e.isAfter(last)) last = e;
  }
  final from = first.subtract(const Duration(minutes: kWeekHoursMin));
  final n = last.difference(from).inMinutes;
  final cells = List<HoursKind>.filled(n, HoursKind.free);
  _paint(cells, from, sessions, {for (final a in activities) a.id: a}, leisureIds, now);
  final sum = List<int>.filled(n + 1, 0);
  for (var i = 0; i < n; i++) {
    sum[i + 1] = sum[i] + (isActiveKind(cells[i]) ? 1 : 0);
  }
  return [
    for (final e in stops) sum[e.difference(from).inMinutes.clamp(kWeekHoursMin, n)] - sum[e.difference(from).inMinutes.clamp(kWeekHoursMin, n) - kWeekHoursMin],
  ];
}

/// Les heures actives entre chaque paire d'instants consécutifs de [cuts] (croissants), et ce qui en est allé au
/// bien-être ; rien après [now].
List<(int active, int well)> activeSplitBetween({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  required List<DateTime> cuts,
  Set<String> leisureIds = const {},
  Set<String> wellIds = const {},
}) {
  if (cuts.length < 2) return const [];
  final from = cuts.first;
  final n = cuts.last.difference(from).inMinutes;
  final cells = List<HoursKind>.filled(n, HoursKind.free);
  _paint(cells, from, sessions, {for (final a in activities) a.id: a}, leisureIds, now, wellIds);
  return [
    for (var k = 0; k + 1 < cuts.length; k++)
      () {
        var active = 0, well = 0;
        for (var i = cuts[k].difference(from).inMinutes; i < cuts[k + 1].difference(from).inMinutes; i++) {
          if (isActiveKind(cells[i])) active++;
          if (cells[i] == HoursKind.well) well++;
        }
        return (active, well);
      }(),
  ];
}

/// Les heures actives (projets et bien-être) entre chaque paire d'instants consécutifs de [cuts].
List<int> activeMinBetween({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  required List<DateTime> cuts,
  Set<String> leisureIds = const {},
}) =>
    [for (final x in activeSplitBetween(sessions: sessions, activities: activities, now: now, cuts: cuts, leisureIds: leisureIds)) x.$1];

/// Les minutes de détente entre [from] et [now] (la journée vécue), une minute comptée une fois comme dans la jauge.
int leisureMinSince(DateTime from, {required List<Session> sessions, required List<Activity> activities, required DateTime now, Set<String> leisureIds = const {}}) {
  final n = now.difference(from).inMinutes;
  if (n <= 0) return 0;
  final cells = List<HoursKind>.filled(n, HoursKind.free);
  _paint(cells, from, sessions, {for (final a in activities) a.id: a}, leisureIds, now);
  return cells.where((k) => k == HoursKind.leisure).length;
}

/// Les minutes chronométrées de chaque domaine sur les 168 dernières heures, repos et besoins de base à part (ils ont
/// toujours le même côté) : l'écran « Ce qui compte pour toi ».
Map<String, int> activeMinByDomain({required List<Session> sessions, required List<Activity> activities, required DateTime now}) {
  final byId = {for (final a in activities) a.id: a};
  final from = now.subtract(const Duration(minutes: kWeekHoursMin));
  final out = <String, int>{};
  for (final s in sessions) {
    final a = byId[s.activityId];
    final d = a?.domainId;
    if (s.deleted || d == null || isBasicNeedName(a!.name)) continue;
    final start = s.startAt.isBefore(from) ? from : s.startAt;
    final end = s.endAt == null || s.endAt!.isAfter(now) ? now : s.endAt!;
    if (end.isAfter(start)) out[d] = (out[d] ?? 0) + end.difference(start).inMinutes;
  }
  return out;
}

/// Le record : la meilleure fenêtre de 168 h jamais tenue (heures actives), cherchée sur [days] jours au plus.
/// `(minutes actives, fin de la fenêtre)` ; `(0, null)` sans rien d'actif. Sert à la carte du sommet des rangs.
(int, DateTime?) bestActiveWindow({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  Set<String> leisureIds = const {},
  int days = 370,
}) {
  final nowMin = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  DateTime? first;
  for (final s in sessions) {
    if (s.deleted) continue;
    if (first == null || s.startAt.isBefore(first)) first = s.startAt;
  }
  if (first == null || !first.isBefore(nowMin)) return (0, null);
  final floor = nowMin.subtract(Duration(days: days));
  final from = first.isBefore(floor) ? floor : DateTime(first.year, first.month, first.day, first.hour, first.minute);
  final n = nowMin.difference(from).inMinutes;
  if (n <= 0) return (0, null);
  final cells = List<HoursKind>.filled(n, HoursKind.free);
  _paint(cells, from, sessions, {for (final a in activities) a.id: a}, leisureIds, now);
  var sum = 0, best = 0, bestEnd = -1;
  for (var i = 0; i < n; i++) {
    if (isActiveKind(cells[i])) sum++;
    if (i >= kWeekHoursMin && isActiveKind(cells[i - kWeekHoursMin])) sum--;
    if (sum > best) {
      best = sum;
      bestEnd = i;
    }
  }
  return best == 0 ? (0, null) : (best, from.add(Duration(minutes: bestEnd + 1)));
}
