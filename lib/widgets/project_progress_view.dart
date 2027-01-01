import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/palier_colors.dart';
import 'package:productivitwo_v1/utils/progress_bricks.dart';
import 'package:productivitwo_v1/utils/project_progress.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart' show kBLine, kBSurface;
import 'package:productivitwo_v1/widgets/fiche.dart';
import 'package:productivitwo_v1/widgets/progress_bricks.dart';

const _kDays = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

bool _still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

Color doneItemColor(DoneItem x, List<Domain> domains, {String? Function(Project p)? domainOf}) =>
    domainColor(x.project != null ? (domainOf?.call(x.project!) ?? x.project!.domainId) : x.owner?.domainId, domains) ?? kPalierGreen;

/// Le mur de la semaine, en tête de Projets : une colonne par jour, une brique par action faite, à la couleur de son
/// domaine. Une brique qu'on vient de gagner se pose sous les yeux, une fois la page revenue au premier plan.
class WeekWallCard extends StatefulWidget {
  final List<WallDay> wall;
  final List<Domain> domains;
  final String? Function(Project p)? domainOf;
  final VoidCallback onTap;
  /// « 9 h 30 de Rénovation » : ce qui est fait au chrono sans être coché.
  final String? spent;
  const WeekWallCard({super.key, required this.wall, required this.domains, required this.onTap, this.domainOf, this.spent});

  @override
  State<WeekWallCard> createState() => _WeekWallCardState();
}

class _WeekWallCardState extends State<WeekWallCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  Set<String> _known = const {};
  Set<String> _falling = const {};
  Set<String> _waiting = const {};

  Set<String> get _ids => {for (final d in widget.wall) for (final x in d.items) x.action.id};

  @override
  void initState() {
    super.initState();
    _known = _ids;
  }

  @override
  void didUpdateWidget(WeekWallCard old) {
    super.didUpdateWidget(old);
    final ids = _ids;
    // Seulement ce qui vient d'être fait : changer de filtre ou recevoir la liste ne fait rien tomber.
    final recent = DateTime.now().subtract(const Duration(minutes: 3));
    final fresh = {
      for (final x in widget.wall.last.items)
        if (!_known.contains(x.action.id) && x.at.isAfter(recent)) x.action.id,
    };
    _known = ids;
    _waiting = {..._waiting, ...fresh}.intersection(ids);
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  void _start() {
    if (_waiting.isEmpty || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _falling = _waiting;
    _waiting = const {};
    if (_still(context)) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final text3 = cs.onSurface.withValues(alpha: .55);
    final n = widget.wall.fold<int>(0, (s, d) => s + d.items.length);
    final today = widget.wall.last.items.length;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Material(
        color: dark ? kBSurface : cs.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: dark ? kBLine : cs.outlineVariant.withValues(alpha: .4)),
        ),
        child: InkWell(
          key: const ValueKey('week-wall'),
          borderRadius: BorderRadius.circular(16),
          onTap: n == 0 ? null : widget.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text('$n', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text('action${n > 1 ? 's' : ''} en 7 jours',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
                if (today > 0)
                  Text('+$today aujourd\'hui', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kPalierGreen)),
              ]),
              if (widget.spent != null) ...[
                const SizedBox(height: 8),
                Text(widget.spent!, key: const ValueKey('week-spent'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1.25)),
                Text('Le temps passé compte aussi, pas seulement les coches', style: TextStyle(fontSize: 12.5, color: text3)),
              ],
              const SizedBox(height: 10),
              SizedBox(
                height: 62,
                width: double.infinity,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => CustomPaint(
                    painter: _WallPainter(
                      days: [
                        for (final d in widget.wall)
                          [for (final x in d.items) (id: x.action.id, color: doneItemColor(x, widget.domains, domainOf: widget.domainOf))],
                      ],
                      hidden: _waiting,
                      falling: _falling,
                      t: _c.value,
                      floor: cs.onSurface.withValues(alpha: .14),
                      next: cs.onSurface.withValues(alpha: .38),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Row(children: [
                for (final d in widget.wall)
                  Expanded(
                    child: Text(d.today ? 'auj.' : _kDays[d.day.weekday - 1],
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, fontWeight: d.today ? FontWeight.w800 : FontWeight.w500, color: d.today ? cs.onSurface : text3)),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _WallPainter extends CustomPainter {
  final List<List<({String id, Color color})>> days;
  final Set<String> hidden, falling;
  final double t;
  final Color floor, next;
  _WallPainter({required this.days, required this.hidden, required this.falling, required this.t, required this.floor, required this.next});

  @override
  void paint(Canvas canvas, Size size) {
    final col = size.width / days.length;
    final w = col - 8;
    final top = days.fold<int>(1, (m, d) => d.length > m ? d.length : m) + 1;
    // Une grosse journée tient toujours : les briques et leurs joints s'affinent.
    final pitch = (size.height - 3) / top;
    final gap = pitch > 5 ? 2.0 : pitch * .35;
    final h = (pitch - gap).clamp(.5, 9.0);
    final base = size.height - 2;
    for (var i = 0; i < days.length; i++) {
      final x = i * col + 4;
      canvas.drawRect(Rect.fromLTWH(x, base, w, 2), Paint()..color = floor);
      final items = days[i].where((b) => !hidden.contains(b.id)).toList();
      for (var k = 0; k < items.length; k++) {
        final b = items[k];
        var y = base - (k + 1) * (h + gap);
        var glow = 0.0;
        if (falling.contains(b.id) && t < 1) {
          // Elle tombe, puis s'allume en touchant le mur.
          final fall = Curves.easeIn.transform((t / .45).clamp(0, 1));
          y = -h + (y + h) * fall;
          glow = t < .45 ? 0 : 1 - (t - .45) / .55;
        }
        final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(h < 4 ? 1 : 2.5));
        if (glow > 0) {
          canvas.drawRRect(rr.inflate(3 * glow), Paint()
            ..color = b.color.withValues(alpha: .8 * glow)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
        }
        canvas.drawRRect(rr, Paint()..color = Color.lerp(b.color, Colors.white, .75 * glow)!);
      }
      // Aujourd'hui : la place de la prochaine brique.
      if (i == days.length - 1) {
        final y = base - (items.length + 1) * (h + gap);
        final path = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + .5, y, w - 1, h), const Radius.circular(2.5)));
        final pen = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = next;
        for (final m in path.computeMetrics()) {
          for (var s = 0.0; s < m.length; s += 6) {
            canvas.drawPath(m.extractPath(s, s + 3), pen);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_WallPainter o) => true;
}

/// La rangée de briques d'un projet qui se remplit sous les yeux : ce qui a avancé depuis le dernier affichage se
/// pose avec une lumière, une fois la page revenue au premier plan. Un recul (annulation) est immédiat.
class LiveBricks extends StatefulWidget {
  final BrickRow row;
  const LiveBricks({super.key, required this.row});

  @override
  State<LiveBricks> createState() => _LiveBricksState();
}

class _LiveBricksState extends State<LiveBricks> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100), value: 1);
  late BrickRow _from = widget.row;
  bool _pending = false;

  static bool _grew(BrickRow a, BrickRow b) {
    final fills = {for (final x in a.bricks) x.id: x.fill};
    return b.bricks.any((x) => fills[x.id] != null && x.fill > fills[x.id]! + .001);
  }

  @override
  void didUpdateWidget(LiveBricks old) {
    super.didUpdateWidget(old);
    if (_pending) {
      _pending = _grew(_from, widget.row);
    } else if (_grew(old.row, widget.row)) {
      _from = old.row;
      _pending = true;
    }
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  void _start() {
    if (!_pending || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _pending = false;
    if (_still(context)) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          if (!_pending && _c.value >= 1) return ProgressBricks(row: widget.row);
          final t = _pending ? 0.0 : _c.value;
          final k = Curves.easeInOutCubic.transform((t / .7).clamp(0, 1));
          final light = t <= 0 ? 0.0 : (t < .7 ? 1.0 : (1 - t) / .3);
          final old = {for (final b in _from.bricks) b.id: b};
          final glow = <int, double>{};
          final bricks = <Brick>[];
          for (var i = 0; i < widget.row.bricks.length; i++) {
            final b = widget.row.bricks[i];
            final a = old[b.id];
            if (a == null || b.fill <= a.fill + .001) {
              bricks.add(b);
              continue;
            }
            glow[i] = light;
            bricks.add(k >= 1
                ? b
                : Brick(
                    id: b.id,
                    title: b.title,
                    // Elle avance en vert, même si la tâche était en retard.
                    state: t <= 0 ? a.state : BrickState.started,
                    fill: a.fill + (b.fill - a.fill) * k,
                    done: a.done,
                    total: a.total));
          }
          return ProgressBricks(row: BrickRow(bricks: bricks, expected: widget.row.expected), glow: glow);
        },
      );
}

/// Ce que contient le mur, jour par jour, le plus récent d'abord.
Future<void> showWeekDone(BuildContext context, List<WallDay> wall, List<Domain> domains, {String? Function(Project p)? domainOf}) =>
    showFiche<void>(context, builder: (ctx, scroll) => WeekDoneList(wall: wall, domains: domains, scroll: scroll, domainOf: domainOf));

class WeekDoneList extends StatelessWidget {
  final List<WallDay> wall;
  final List<Domain> domains;
  final ScrollController? scroll;
  final String? Function(Project p)? domainOf;
  const WeekDoneList({super.key, required this.wall, required this.domains, this.scroll, this.domainOf});

  @override
  Widget build(BuildContext context) {
    final text3 = Theme.of(context).colorScheme.onSurface.withValues(alpha: .55);
    final n = wall.fold<int>(0, (s, d) => s + d.items.length);
    String two(int v) => v.toString().padLeft(2, '0');
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        FicheHeader(title: 'Ce que tu as fait', chip: '$n en 7 jours', chipColor: kPalierGreen),
        for (final d in wall.reversed)
          if (d.items.isNotEmpty) ...[
            FicheTitle('${d.today ? 'AUJOURD\'HUI' : '${_kDays[d.day.weekday - 1].toUpperCase()} ${d.day}'} · ${d.items.length}'),
            for (final x in d.items.reversed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 16,
                    height: 9,
                    margin: const EdgeInsets.only(top: 5, right: 10),
                    decoration: BoxDecoration(color: doneItemColor(x, domains, domainOf: domainOf), borderRadius: BorderRadius.circular(2.5)),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.action.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      Text(x.project?.title ?? x.owner?.name ?? '',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: text3)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Text('${two(x.at.hour)}:${two(x.at.minute)}', style: TextStyle(fontSize: 12, color: text3)),
                ]),
              ),
          ],
      ],
    );
  }
}

/// La première action de « Pour aujourd'hui » : son titre en entier et un vrai bouton. « Commencer » ouvre la page
/// focus, le chrono ne part jamais tout seul.
class LeadActionCard extends StatelessWidget {
  final String title;
  final String sub;
  final String? chip;
  final Color? chipColor;
  final bool running;
  final VoidCallback onStart;
  final VoidCallback onDone;
  const LeadActionCard(
      {super.key, required this.title, required this.sub, required this.onStart, required this.onDone, this.chip, this.chipColor, this.running = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text3 = cs.onSurface.withValues(alpha: .6);
    return Material(
      color: cs.brightness == Brightness.dark ? kBSurface : cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: cs.primary.withValues(alpha: .55), width: 1.2)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.2)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: sub),
                if (chip != null) TextSpan(text: '  $chip', style: TextStyle(color: chipColor, fontWeight: FontWeight.w700)),
              ]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: text3),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('lead-start'),
                  onPressed: onStart,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 46), textStyle: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w800)),
                  icon: Icon(running ? Icons.timer_outlined : Icons.play_arrow_rounded, size: 20),
                  label: Text(running ? 'Reprendre' : 'Commencer'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const ValueKey('lead-done'),
                onPressed: onDone,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: TextStyle(fontFamily: kAppFont, fontSize: 14, fontWeight: FontWeight.w700)),
                child: const Text('C\'est fait'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
