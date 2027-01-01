import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'weld.dart';

/// Les deux effets calmes, DANS la bande de la partie en cours (maquette validée 2027-01-01) : des bulles remontent la partie
/// sommeil ([bubbles]), une lampe à lave dérive dans la partie détente. Aucune étincelle : la soudure reste aux heures actives.
/// Posé par-dessus la jauge, sur la même horloge que la soudure.
class CalmPainter extends CustomPainter {
  final bool bubbles;
  final Color color;

  /// La partie en cours, en radians ; [cap] = elle commence le cadran, donc elle a le bout arrondi.
  final double start, len;
  final bool cap;

  /// Depuis combien de secondes l'aiguille est arrivée (null = elle bouge encore : rien).
  final double? Function() restingFor;
  final double radius, stroke, centerY;
  CalmPainter({
    required this.bubbles,
    required this.color,
    required this.start,
    required this.len,
    required this.cap,
    required this.restingFor,
    required this.radius,
    required this.stroke,
    required this.centerY,
    required Listenable beat,
  }) : super(repaint: beat);

  /// Un tirage fixe par numéro : deux jauges à l'écran montrent les mêmes bulles.
  static double _rnd(num i) {
    final x = math.sin(i * 127.1) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rest = restingFor();
    if (rest == null || len <= 0) return;
    final w = size.width, st = w * stroke, r = w * radius;
    final c = Offset(w / 2, w * centerY);
    final secs = reflectBeats() * kReflectLoop.inMilliseconds / 1000;
    final end = start + len;
    Offset at(double q, double a) => c + Offset(math.cos(a), math.sin(a)) * q;

    var shape = Path()
      ..arcTo(Rect.fromCircle(center: c, radius: r + st / 2), start, len, true)
      ..arcTo(Rect.fromCircle(center: c, radius: r - st / 2), end, -len, false)
      ..close();
    if (cap) shape = Path.combine(PathOperation.union, shape, Path()..addOval(Rect.fromCircle(center: at(r, start), radius: st / 2)));
    final area = shape.getBounds();
    canvas.save();
    canvas.clipPath(shape);
    // L'effet arrive en douceur une fois l'aiguille posée.
    canvas.saveLayer(area, Paint()..color = Colors.white.withValues(alpha: math.min(1, rest / .8)));
    canvas.drawRect(area, Paint()..color = Color.lerp(color, Colors.black, .72)!.withValues(alpha: .4));
    // Combien de fois l'épaisseur de la bande tient dans sa longueur : une petite partie a peu de gouttes.
    final room = len * radius / stroke;
    bubbles ? _bubbles(canvas, secs, room, st, r, at) : _lava(canvas, secs, room, st, r, at);
    canvas.restore();
    canvas.restore();
  }

  void _bubbles(Canvas canvas, double secs, double room, double st, double r, Offset Function(double, double) at) {
    final n = (room * 3).round().clamp(4, 22);
    final light = Color.lerp(color, Colors.white, .65)!;
    for (var i = 0; i < n; i++) {
      final f = secs / (7 + 6 * _rnd(i + 3)) + _rnd(i), lap = f.floorToDouble(), q = f - lap;
      final z = (lap % 1000) * 20 + i;
      final size = st * (.1 + .2 * math.pow(_rnd(z), 1.6)) * (.75 + .25 * q);
      final p = at(r + st * ((_rnd(z + .5) - .5) * .55 + .07 * math.sin(q * 16 + i)), start - .1 + (len + .14) * q);
      final a = math.min(1.0, q * 9);
      canvas.drawCircle(
          p,
          size,
          Paint()
            ..shader = RadialGradient(center: const Alignment(-.3, -.35), radius: .68, colors: [
              Colors.white.withValues(alpha: .65 * a),
              light.withValues(alpha: .35 * a),
              Colors.white.withValues(alpha: .92 * a),
            ], stops: const [0, .6, 1]).createShader(Rect.fromCircle(center: p, radius: size)));
    }
  }

  void _lava(Canvas canvas, double secs, double room, double st, double r, Offset Function(double, double) at) {
    final n = (room * 2.2).round().clamp(2, 7);
    // Sur une partie courte, des gouttes plus petites : sinon elles la couvrent et on ne voit plus rien bouger.
    final small = (.5 + room * .1).clamp(.5, 1.0);
    final glow = [
      Color.lerp(color, const Color(0xFFFFF2D8), .88)!.withValues(alpha: .98),
      Color.lerp(color, const Color(0xFFFFD9A8), .55)!.withValues(alpha: .9),
      color.withValues(alpha: 0),
    ];
    for (var i = 0; i < n; i++) {
      final q = .5 + .5 * math.sin(secs / (8.8 + 6.4 * _rnd(i)) * 2 * math.pi + i * 2.1);
      final a = start + len * (.04 + .92 * q), size = st * (.3 + .24 * _rnd(i + 5)) * 1.35 * small;
      final p = at(r + st * .17 * math.sin(secs * .5 + i * 1.9), a);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + math.pi / 2);
      canvas.scale(1.25 + .35 * math.cos(secs * .8 + i), 1);
      canvas.drawCircle(
          Offset.zero,
          size,
          Paint()..shader = RadialGradient(colors: glow, stops: const [0, .55, 1]).createShader(Rect.fromCircle(center: Offset.zero, radius: size)));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CalmPainter o) =>
      o.bubbles != bubbles || o.color != color || o.start != start || o.len != len || o.cap != cap;
}
