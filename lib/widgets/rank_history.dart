import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_history.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kHoursActive, kHoursLoss, kRankGold;

/// Le rang de chaque fin de journée, plus doré quand il est haut (rang 5 et moins = éteint).
const _dim = Color(0xFF33301F);
const _frozenBlue = Color(0xFF7FB6FF);
Color rankTint(int level) => Color.lerp(_dim, kRankGold, ((level - 5) / 20).clamp(0.0, 1.0))!;

/// L'historique des rangs (maquette validée 2026-12-21) : le plancher en tête, le calendrier d'un mois, puis une
/// ligne par mois.
class RankHistory extends StatefulWidget {
  final AppLogic logic;
  final WeekHours h;

  /// Tests : l'heure à la place de l'horloge.
  final DateTime? now;
  const RankHistory({super.key, required this.logic, required this.h, this.now});

  @override
  State<RankHistory> createState() => _RankHistoryState();
}

class _RankHistoryState extends State<RankHistory> with AutomaticKeepAliveClientMixin {
  /// Gardé quand on défile jusqu'aux rangs : le mois ouvert ne se perd pas, rien n'est recalculé.
  @override
  bool get wantKeepAlive => true;

  // Une seule fois par ouverture : jusqu'à 400 jours de chronos.
  late final (List<RankMonth>, Map<DateTime, int>) _data = rankHistoryNow(widget.logic, widget.h, widget.now ?? DateTime.now());
  int _month = 0;
  DateTime? _picked;

  void _open(int i) => setState(() {
        _month = i;
        _picked = null;
      });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final (months, active) = _data;
    if (months.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final top = widget.logic.hoursRankTop;
    final m = months[_month];
    final sel = _picked == null ? m.shown : m.at(_picked!.day) ?? m.shown;
    final trend = floorTrend(months);

    Widget cell(int day) {
      final d = m.at(day);
      final text = d == null ? cs.onSurface.withValues(alpha: .25) : (d.level > 13 || d.frozen ? const Color(0xFF1C1503) : Colors.white);
      final label = Positioned(left: 4, top: 2, child: Text('$day', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 9.5, height: 1.2, fontWeight: FontWeight.w600, color: text.withValues(alpha: d == null ? .25 : .75))));
      final on = d != null && d.day == sel.day;
      return Semantics(
        button: d != null,
        selected: on,
        label: d == null ? '$day' : '$day ${monthTitle(m)}, rang ${d.level}',
        child: ExcludeSemantics(
          child: Material(
            color: d == null ? cs.onSurface.withValues(alpha: .03) : (d.frozen ? _frozenBlue : rankTint(d.level)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9), side: on ? BorderSide(color: cs.onSurface, width: 2.5) : BorderSide.none),
            child: InkWell(
              key: ValueKey('rank-cal-$day'),
              borderRadius: BorderRadius.circular(9),
              onTap: d == null ? null : () => setState(() => _picked = d.day),
              child: SizedBox(
                height: 44,
                child: Stack(children: [
                  label,
                  if (d != null)
                    Center(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text('${d.level}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 15.5, height: 1.1, fontWeight: FontWeight.w800, color: text)))),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    final offset = DateTime(m.year, m.month, 1).weekday - 1;
    final count = DateTime(m.year, m.month + 1, 0).day;
    final rows = (offset + count + 6) ~/ 7;

    Widget line(int i) {
      final x = months[i];
      final sub = x.current ? 'en cours' : (x.partial ? 'dès le ${x.days.first.day.day}' : 'moy. ${x.mean.round()}');
      return Material(
        color: i == _month ? cs.onSurface.withValues(alpha: .07) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('rank-month-$i'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _open(i),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: Row(children: [
              SizedBox(
                width: 88,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(monthTitle(x), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
                  Text(sub, style: TextStyle(fontSize: 12, color: mute)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  label: 'du rang ${x.low} au rang ${x.high}, moyenne ${x.mean.round()}',
                  child: SizedBox(height: 36, child: CustomPaint(painter: _RangePainter(x.low, x.high, x.mean, cs.onSurface, Theme.of(context).textTheme.bodyMedium?.fontFamily))),
                ),
              ),
            ]),
          ),
        ),
      );
    }

    Widget arrow(String key, IconData icon, String tip, VoidCallback? go) => IconButton(key: ValueKey(key), tooltip: tip, onPressed: go, icon: Icon(icon));

    return Container(
      key: const ValueKey('rank-history'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withValues(alpha: .1)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('TES MOIS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: kRankGold)),
        if (trend != null) ...[
          const SizedBox(height: 6),
          Text(trend.$1,
              key: const ValueKey('rank-floor'),
              style: TextStyle(fontSize: 16.5, height: 1.25, fontWeight: FontWeight.w800, color: trend.$2 > 0 ? kHoursActive : (trend.$2 < 0 ? kHoursLoss : cs.onSurface))),
          const SizedBox(height: 2),
          Text('Le rang le plus bas du mois dit ton vrai standard.', style: TextStyle(fontSize: 12.5, color: mute)),
        ],
        Row(children: [
          arrow('rank-month-prev', Icons.chevron_left_rounded, 'Mois précédent', _month < months.length - 1 ? () => _open(_month + 1) : null),
          Expanded(child: Text('${monthTitle(m)} ${m.year}', key: const ValueKey('rank-month-title'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
          arrow('rank-month-next', Icons.chevron_right_rounded, 'Mois suivant', _month > 0 ? () => _open(_month - 1) : null),
        ]),
        Row(children: [
          for (final l in const ['L', 'M', 'M', 'J', 'V', 'S', 'D']) Expanded(child: Text(l, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: mute))),
        ]),
        const SizedBox(height: 4),
        for (var r = 0; r < rows; r++)
          Row(children: [
            for (var c = 0; c < 7; c++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: () {
                    final day = r * 7 + c - offset + 1;
                    return day < 1 || day > count ? const SizedBox(height: 44) : cell(day);
                  }(),
                ),
              ),
          ]),
        const SizedBox(height: 8),
        Text('${rankDayLabel(sel)} · ${rankLevelLine(sel.level, top)}${sel.frozen ? ' · figé ❄' : ''}', key: const ValueKey('rank-cal-line'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        Text('${spanExact(active[sel.day] ?? 0)} actives ${sel.today ? 'aujourd\'hui' : 'ce jour-là'}', key: const ValueKey('rank-cal-active'), style: TextStyle(fontSize: 13, color: mute)),
        const SizedBox(height: 14),
        Divider(height: 1, color: cs.onSurface.withValues(alpha: .1)),
        const SizedBox(height: 10),
        Text('Le plus bas, la moyenne (trait blanc) et le plus haut. Touche un mois pour l\'ouvrir.', style: TextStyle(fontSize: 12.5, color: mute)),
        const SizedBox(height: 4),
        for (var i = 0; i < months.length; i++) line(i),
      ]),
    );
  }
}

const _wd = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
String rankDayLabel(RankDay d) => d.today ? 'Aujourd\'hui' : '${_wd[d.day.weekday - 1]} ${d.day.day}';
String rankLevelLine(int level, int? top) => level == 0 || rankUnlocked(level, top) ? 'rang $level, ${rankName(level)}' : 'rang $level';

/// Du plus bas au plus haut sur l'échelle 0 → 25, trait blanc = la moyenne.
class _RangePainter extends CustomPainter {
  final int low, high;
  final double mean;
  final Color ink;
  final String? font;
  _RangePainter(this.low, this.high, this.mean, this.ink, this.font);

  @override
  void paint(Canvas canvas, Size size) {
    double x(num l) => 8 + (size.width - 16) * l / kRankMax;
    canvas.drawRRect(RRect.fromLTRBR(x(low) - 5, 21, x(high) + 5, 31, const Radius.circular(5)), Paint()..color = const Color(0xFFA58D50));
    canvas.drawRRect(RRect.fromLTRBR(x(mean) - 1.5, 17, x(mean) + 1.5, 35, const Radius.circular(2)), Paint()..color = ink);
    TextPainter label(int l, Color c) =>
        TextPainter(text: TextSpan(text: '$l', style: TextStyle(fontFamily: font, fontSize: 13, height: 1.1, fontWeight: FontWeight.w800, color: c)), textDirection: TextDirection.ltr)..layout();
    final a = label(low, kHoursActive), b = label(high, ink);
    var ax = x(low) - a.width / 2, bx = x(high) - b.width / 2;
    // Un mois étroit : les deux chiffres s'écartent au lieu de se chevaucher.
    final miss = ax + a.width + 6 - bx;
    if (low != high && miss > 0) {
      ax -= miss / 2;
      bx += miss / 2;
    }
    a.paint(canvas, Offset(ax, 0));
    if (low != high) b.paint(canvas, Offset(bx.clamp(0, size.width - b.width).toDouble(), 0));
  }

  @override
  bool shouldRepaint(covariant _RangePainter o) => o.low != low || o.high != high || o.mean != mean || o.ink != ink;
}
