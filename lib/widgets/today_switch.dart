import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/widgets/routines_day_view.dart' show kRoutineAccent;

/// Le vert du côté « Aujourd'hui ».
const kTodaySideColor = Color(0xFF27C48F);

/// La bascule « Aujourd'hui | Routines » (2027-01-02, maquette validée) : la liste des routines prend la place de
/// la page au lieu d'ouvrir une feuille. Les deux côtés restent vivants (défilement, recherche), un seul s'affiche.
class TodaySwitch extends StatefulWidget {
  final bool routines;
  final ValueChanged<bool> onChanged;

  /// Routines encore à faire / routines du jour, relues à chaque dessin.
  final ({int left, int total}) Function() count;
  final Widget today;
  final Widget routinesPage;
  const TodaySwitch({
    super.key,
    required this.routines,
    required this.onChanged,
    required this.count,
    required this.today,
    required this.routinesPage,
  });

  @override
  State<TodaySwitch> createState() => _TodaySwitchState();
}

class _TodaySwitchState extends State<TodaySwitch> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 280), value: widget.routines ? 1 : 0);
  late final _v = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);

  /// La liste n'est construite qu'à sa première ouverture, puis elle reste.
  late bool _opened = widget.routines;

  @override
  void didUpdateWidget(TodaySwitch old) {
    super.didUpdateWidget(old);
    if (old.routines == widget.routines) return;
    _opened = _opened || widget.routines;
    FocusManager.instance.primaryFocus?.unfocus();
    final to = widget.routines ? 1.0 : 0.0;
    // Onglet caché ou animations coupées : en place tout de suite.
    if (MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context)) {
      _c.value = to;
    } else {
      _c.animateTo(to);
    }
  }

  @override
  void dispose() {
    _v.dispose();
    _c.dispose();
    super.dispose();
  }

  Widget _side({required bool routines, required Widget child}) {
    final on = widget.routines == routines;
    return AnimatedBuilder(
      animation: _v,
      child: child,
      builder: (_, child) {
        final shown = routines ? _v.value : 1 - _v.value;
        final hidden = shown <= 0 && !on;
        return Offstage(
          offstage: hidden,
          child: TickerMode(
            enabled: !hidden,
            child: IgnorePointer(
              ignoring: !on,
              child: ExcludeSemantics(
                excluding: !on,
                child: Opacity(
                  opacity: shown.clamp(0.0, 1.0),
                  child: FractionalTranslation(
                    translation: Offset((routines ? 1 : -1) * .1 * (1 - shown), 0),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.count();
    return Column(children: [
      if (n.total > 0 || widget.routines)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: _segment(context, n.left, n.total),
        ),
      Expanded(
        child: ClipRect(
          child: Stack(fit: StackFit.expand, children: [
            _side(routines: false, child: widget.today),
            _side(routines: true, child: _opened ? widget.routinesPage : const SizedBox.shrink()),
          ]),
        ),
      ),
    ]);
  }

  Widget _segment(BuildContext context, int left, int total) {
    final cs = Theme.of(context).colorScheme;
    Widget half(bool routines, String label, {String? count}) {
      final on = widget.routines == routines;
      final color = on ? Colors.white : cs.onSurface.withValues(alpha: .65);
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            key: ValueKey(routines ? 'today-side-routines' : 'today-side-today'),
            borderRadius: BorderRadius.circular(12),
            onTap: on ? null : () => widget.onChanged(routines),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(text: label, children: [
                    if (count != null) TextSpan(text: '  $count', style: TextStyle(color: on ? Colors.white : kRoutineAccent)),
                  ]),
                  maxLines: 1,
                  style: TextStyle(fontFamily: kAppFont, fontSize: 14, fontWeight: FontWeight.w800, color: color),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .07), borderRadius: BorderRadius.circular(15)),
      child: Stack(children: [
        // L'indicateur glisse et change de couleur avec la page.
        AnimatedBuilder(
          animation: _v,
          builder: (_, __) => Align(
            alignment: Alignment(_v.value * 2 - 1, 0),
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: Color.lerp(const Color(0xFF1B8A64), const Color(0xFFC2622A), _v.value),
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            half(false, 'Aujourd\'hui'),
            half(true, 'Routines', count: total == 0 ? null : (left == 0 ? '✓' : '$left')),
          ]),
        ),
      ]),
    );
  }
}
