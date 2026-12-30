import 'dart:math' as math;

/// Blocs à glisser (2026-12-30) : ce qui se passe quand un bloc arrive quelque part dans la journée. Les autres
/// se poussent vers le bas, un bloc fixe (rendez-vous, séance, nuit, déjà fait) ne bouge jamais et se contourne.

const kDragSnapMin = 15;
const _dayEnd = 24 * 60;

class PushSpan {
  final String id;
  final int start, dur;
  final bool fixed;
  const PushSpan(this.id, this.start, this.dur, {this.fixed = false});
  int get end => start + dur;
  PushSpan at(int s) => PushSpan(id, s, dur, fixed: fixed);
  bool hits(PushSpan o) => start < o.end && o.start < end;
}

class PushPlan {
  /// Où le bloc tenu se pose, et sa durée.
  final int start, dur;

  /// Les autres blocs qui changent d'heure : id → nouveau début.
  final Map<String, int> moved;
  const PushPlan(this.start, this.dur, this.moved);
}

int snapDrag(num min) => (min / kDragSnapMin).round() * kDragSnapMin;

/// La première minute où l'on peut encore poser : maintenant, au quart d'heure suivant.
int snapUp(int min) => (min + kDragSnapMin - 1) ~/ kDragSnapMin * kDragSnapMin;

PushSpan? _hit(Iterable<PushSpan> l, PushSpan b) {
  PushSpan? first;
  for (final o in l) {
    if (b.hits(o) && (first == null || o.start < first.start)) first = o;
  }
  return first;
}

/// Pose [held] parmi [others]. Null = pas de place (rien ne bouge). [stretch] : le début du bloc tenu est gardé, sa
/// fin s'arrête au bloc fixe suivant.
PushPlan? pushDay(List<PushSpan> others, PushSpan held, {int from = 0, bool stretch = false}) {
  final fixed = [for (final o in others) if (o.fixed) o];
  final soft = [for (final o in others) if (!o.fixed) o]..sort((a, b) => a.start.compareTo(b.start));
  var m = held;
  if (stretch) {
    var end = math.min(m.end, _dayEnd);
    for (final f in fixed) {
      if (f.start > m.start) end = math.min(end, f.start);
    }
    // Un reste d'un quart d'heure au plus peut tenir entre deux rendez-vous.
    m = PushSpan(m.id, m.start, math.max(end - m.start, math.min(kDragSnapMin, held.dur)));
  } else {
    if (m.start < from) m = m.at(from);
    if (m.end > _dayEnd) m = m.at(_dayEnd - m.dur);
    if (m.start < from) return null;
    // Lâché sur la moitié basse d'un bloc : il passe après lui, sinon il prend sa place.
    for (final b in soft) {
      if (m.start > b.start && m.start < b.end && m.start * 2 >= b.start * 2 + b.dur) {
        m = m.at(b.end);
        break;
      }
    }
    for (var i = 0; i < 6; i++) {
      final o = _hit(fixed, m);
      if (o == null) break;
      final up = o.start - m.dur;
      final before = m.start * 2 + m.dur < o.start * 2 + o.dur && up >= from && _hit(fixed, m.at(up)) == null;
      m = m.at(before ? up : o.end);
    }
    if (m.end > _dayEnd || _hit(fixed, m) != null) return null;
  }
  return _pushSoft(soft, fixed, m);
}

/// [m] est posé : les autres se poussent. Null si l'un d'eux sort de la journée.
PushPlan? _pushSoft(List<PushSpan> soft, List<PushSpan> fixed, PushSpan m) {
  // Seul un bloc touché par le bloc tenu, ou par un bloc déjà poussé, se pousse : deux blocs posés en parallèle le
  // restent tant que rien n'arrive sur eux.
  final moved = <String, int>{};
  final placed = [m];
  for (final b in soft) {
    var s = b;
    if (_hit(placed, s) == null) continue;
    while (true) {
      final o = _hit([...placed, ...fixed], s);
      if (o == null) break;
      s = s.at(o.end);
    }
    if (s.end > _dayEnd) return null;
    moved[b.id] = s.start;
    placed.add(s);
  }
  return PushPlan(m.start, m.dur, moved);
}

/// Le premier trou d'au moins [dur] minutes : dans la journée active d'abord ([open] → [close]), puis jusqu'à minuit.
int? firstFree(List<PushSpan> blocks, int dur, {int from = 0, required int open, required int close}) {
  int? search(int a, int z) {
    var s = snapUp(math.max(a, from));
    while (s + dur <= z) {
      final o = _hit(blocks, PushSpan('', s, dur));
      if (o == null) return s;
      s = snapUp(o.end);
    }
    return null;
  }

  return search(open, close) ?? search(math.max(open, from), _dayEnd);
}

/// Un trou de la liste (« 45 min libre ») reçoit un bloc : il s'y pose au début, raccourci s'il est trop long. Rien ne
/// se pousse. [others] = la journée sans le bloc tenu, dont la place compte alors comme libre.
PushPlan? dropInGap(List<PushSpan> others, ({int start, int end}) gap, int dur, {int from = 0}) {
  var a = from, z = _dayEnd;
  for (final o in others) {
    if (o.end <= gap.start) a = math.max(a, o.end);
    if (o.start >= gap.end) z = math.min(z, o.start);
  }
  if (z - a < math.min(kDragSnapMin, dur)) return null;
  if (dur >= z - a) return PushPlan(a, z - a, const {});
  return PushPlan(gap.start.clamp(a, z - dur), dur, const {});
}

/// Lâché entre deux lignes de la liste, avant ou après [targetId]. [spans] = toute la journée, bloc tenu compris s'il
/// y est déjà. Descendre un bloc derrière ceux qui le suivent de près les fait remonter à sa place ; sinon il se pose
/// là et les blocs souples suivants se poussent. Null = pas de place.
PushPlan? dropBeside(List<PushSpan> spans, PushSpan held, String targetId, {required bool after, int from = 0}) {
  final others = [for (final s in spans) if (s.id != held.id) s]..sort((a, b) => a.start.compareTo(b.start));
  final was = [for (final s in spans) if (s.id == held.id) s].firstOrNull;
  var i = others.indexWhere((s) => s.id == targetId);
  if (i < 0) return null;
  // « Avant C » juste derrière B = « après B » : une seule ligne d'insertion, un seul résultat.
  if (!after && i > 0 && others[i - 1].end == others[i].start) {
    i--;
    after = true;
  }
  final o = others[i];
  if (was != null && after && o.start > was.start) {
    final mid = [for (final s in others) if (s.start > was.start && s.start <= o.start) s];
    var end = was.end;
    var tight = true;
    for (final s in mid) {
      if (s.fixed || s.start != end) tight = false;
      end = s.end;
    }
    if (tight) {
      final m = PushSpan(held.id, end - held.dur, held.dur);
      return PushPlan(m.start, m.dur, {for (final s in mid) s.id: s.start - held.dur});
    }
  }
  final m = PushSpan(held.id, after ? o.end : o.start, held.dur);
  final fixed = [for (final s in others) if (s.fixed) s];
  if (m.start < from || m.end > _dayEnd || _hit(fixed, m) != null) return null;
  return _pushSoft([for (final s in others) if (!s.fixed) s], fixed, m);
}
