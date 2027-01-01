import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Un seul battement pour tout ce qui bouge pendant un chrono : le reflet des barres horizontales et la soudure de la jauge
/// (demande user 2027-01-01). Il est lu sur l'horloge des images, donc deux écrans sont toujours au même moment.
const kReflectLoop = Duration(milliseconds: 2400);

/// Le temps écoulé, en battements : la partie entière = le numéro du battement, le reste = où il en est (0 → 1).
double reflectBeats() => SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds / kReflectLoop.inMicroseconds;

/// Où est la lumière du reflet au moment [t] du battement : décalage de sa bande, en parts de la largeur de la partie.
double reflectShift(double t) => -.75 + 1.45 * const Cubic(.4, 0, .5, 1).transform((t / kReflectEnd).clamp(0.0, 1.0));
const kReflectEnd = .75, kReflectPeak = .62;

/// La pointe soude de [kWeldFrom] (la lumière du reflet touche le bout de la partie en cours) à [kWeldTo].
const kWeldFrom = .475, kWeldTo = .9;

/// Chaleur du métal (0 → 1) : il rougit vite sous la pointe, puis refroidit jusqu'à la soudure suivante.
double weldHeat(double beats) {
  final loop = kReflectLoop.inMilliseconds / 1000, t = beats - beats.floorToDouble();
  const k = 5.0, cool = 2.4;
  final full = 1 - math.exp(-k * (kWeldTo - kWeldFrom) * loop);
  if (t > kWeldTo) return full * math.exp(-cool * (t - kWeldTo) * loop);
  final left = full * math.exp(-cool * (t + 1 - kWeldTo) * loop);
  return t < kWeldFrom ? left : math.max(left, 1 - math.exp(-k * (t - kWeldFrom) * loop));
}

/// Force de l'arc (0 = éteint) : elle vacille comme un vrai poste à souder.
double weldArc(double beats) {
  final t = beats - beats.floorToDouble();
  if (t < kWeldFrom || t > kWeldTo) return 0;
  final ms = beats * kReflectLoop.inMilliseconds;
  return .62 + .38 * (math.sin(ms * .047) * math.cos(ms * .031)).abs();
}

class _Spark {
  final double birth, life, angle, speed;
  const _Spark(this.birth, this.life, this.angle, this.speed);
}

/// « Le cordon » (maquette validée 2027-01-01) : la pointe de l'aiguille soude le bout de la partie en cours, qui rougit puis
/// reprend sa couleur. Posé par-dessus la jauge, pour qu'elle ne soit pas redessinée à chaque image.
class WeldPainter extends CustomPainter {
  /// L'angle de la pointe, et depuis combien de secondes elle y est (null = elle bouge encore : rien).
  final double angle;
  final double? Function() restingFor;

  /// Longueur de la partie en cours, en radians : la chaleur n'en sort pas.
  final double part;
  final double radius, stroke, centerY;
  WeldPainter({
    required this.angle,
    required this.restingFor,
    required this.part,
    required this.radius,
    required this.stroke,
    required this.centerY,
    required Listenable beat,
  }) : super(repaint: beat);

  static const _count = 72;
  static final _sparks = <int, List<_Spark>>{};

  static List<_Spark> _of(int loop) {
    _sparks.removeWhere((k, _) => (k - loop).abs() > 2);
    return _sparks.putIfAbsent(loop, () {
      final r = math.Random(loop);
      return [
        for (var i = 0; i < _count; i++)
          _Spark(kWeldFrom + (kWeldTo - kWeldFrom) * (i + r.nextDouble()) / _count, .22 + r.nextDouble() * .42,
              math.pi + (r.nextDouble() - .5) * 2.3, .14 + r.nextDouble() * .42),
      ];
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rest = restingFor();
    if (rest == null) return;
    final w = size.width, beats = reflectBeats(), loop = kReflectLoop.inMilliseconds / 1000;
    final c = Offset(w / 2, w * centerY);
    final tip = c + Offset(math.cos(angle), math.sin(angle)) * (w * (radius - stroke / 2));

    // Le cordon : blanc sous la pointe, puis jaune, orange, et la couleur du domaine reprend.
    final heat = weldHeat(beats) * math.min(1, rest / .3);
    final reach = math.min(part, 16 * math.pi / 180);
    if (heat > .02) {
      const n = 18;
      final rect = Rect.fromCircle(center: c, radius: w * radius);
      for (var i = 0; i < n; i++) {
        final q = 1 - i / n, h = q * heat;
        canvas.drawArc(
            rect,
            angle - reach * (i + 1) / n,
            reach / n,
            false,
            Paint()
              ..color = Color.fromRGBO(255, (110 + 135 * h * q).round(), (20 + 210 * h * q * q).round(), h)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * stroke);
      }
    }

    // Les étincelles partent vers le centre et retombent. Aucune n'est née avant l'arrivée de l'aiguille.
    final now = beats.floor();
    for (final l in [now - 1, now]) {
      for (final s in _of(l)) {
        final age = (beats - l - s.birth) * loop;
        if (age < 0 || age >= s.life || age > rest) continue;
        final q = 1 - age / s.life;
        final v = Offset(math.cos(angle + s.angle) * s.speed, math.sin(angle + s.angle) * s.speed - .08);
        final p = tip + (v * age + Offset(0, .55 * age * age)) * w;
        canvas.drawLine(
            p,
            p - (v + Offset(0, 1.1 * age)) * (.045 * w),
            Paint()
              ..color = Color.fromRGBO(255, (120 + 130 * q).round(), (40 + 190 * q * q).round(), math.min(1, q * 1.6))
              ..strokeWidth = math.max(.9, w * .0075 * q)
              ..strokeCap = StrokeCap.round
              ..blendMode = BlendMode.plus);
      }
    }

    final arc = weldArc(beats);
    if (arc == 0) return;
    for (final (size, color, a) in const [(.17, Color(0xFFFF9632), .34), (.085, Color(0xFFFFD68C), .75), (.036, Colors.white, 1.0)]) {
      final glow = Rect.fromCircle(center: tip, radius: w * size);
      canvas.drawCircle(
          tip,
          w * size,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [color.withValues(alpha: a * arc), color.withValues(alpha: 0)]).createShader(glow));
    }
    canvas.drawCircle(tip, w * .013, Paint()..color = Colors.white.withValues(alpha: arc));
  }

  @override
  bool shouldRepaint(covariant WeldPainter o) => o.angle != angle || o.part != part;
}
