// Layered 2D figure on a 3D joint rig. Pure Dart, 240 x 320 canvas.
import 'dart:math';

class Shape {
  final List<(double, double)> pts;
  final int color;
  final double depth;
  final (double, double) lit, dim; // gradient axis, lit side first
  Shape(this.pts, this.color, this.depth, this.lit, this.dim);
}

// Rounds a control polygon (Catmull-Rom).
List<(double, double)> soft(List<(double, double)> p) {
  final n = p.length;
  double f(double a, double b, double c, double d, double t) => .5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
  return [
    for (var i = 0; i < n; i++)
      for (final t in const [0.0, .25, .5, .75])
        (f(p[(i - 1 + n) % n].$1, p[i].$1, p[(i + 1) % n].$1, p[(i + 2) % n].$1, t), f(p[(i - 1 + n) % n].$2, p[i].$2, p[(i + 1) % n].$2, p[(i + 2) % n].$2, t))
  ];
}

const views = ['Front', 'Side', 'Back', '45°'];
const _yaw = [0.0, pi / 2, pi, pi / 4];
const skin = 0xFFC68A66, shorts = 0xFF2B3A4A, hair = 0xFF2E1F17, mainRed = 0xFFF0442E, helpRed = 0xFFFF8A80;

int mix(int a, int b, double t) {
  var out = 0xFF000000;
  for (final s in [16, 8, 0]) {
    out |= (((a >> s) & 255) + ((((b >> s) & 255) - ((a >> s) & 255)) * t)).round() << s;
  }
  return out;
}

typedef P = (double, double, double);
P add(P a, P b) => (a.$1 + b.$1, a.$2 + b.$2, a.$3 + b.$3);
P lerp(P a, P b, double t) => (a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t, a.$3 + (b.$3 - a.$3) * t);

// p is 0 (arms straight) to 1 (curled).
List<Shape> curlFigure(double p, int view) {
  final c = cos(_yaw[view]), s = sin(_yaw[view]);
  (double, double) at(P v) => (120 + v.$1 * c + v.$3 * s, 312 - v.$2);
  double deep(P v) => v.$3 * c - v.$1 * s;
  final out = <Shape>[];
  void shape(List<(double, double)> pts, int color, double d, {bool round = true}) {
    final xs = [for (final e in pts) e.$1], ys = [for (final e in pts) e.$2];
    final l = xs.reduce(min), r = xs.reduce(max), t = ys.reduce(min), b = ys.reduce(max);
    out.add(Shape(round ? soft(pts) : pts, color, d, (l, t + (b - t) * .3), (r, t + (b - t) * .55)));
  }
  void poly(List<P> pts, int color, double d, {bool round = true}) => shape([for (final v in pts) at(v)], color, d, round: round);

  // Muscle from a to b: radius at start, belly and end; peak sets where the belly sits.
  void limb(P a, P b, double r0, double mid, double r1, int color, double bias, [double peak = .45]) {
    final (ax, ay) = at(a);
    final (bx, by) = at(b);
    final len = sqrt(pow(bx - ax, 2) + pow(by - ay, 2));
    final ux = len < .5 ? 0.0 : (bx - ax) / len, uy = len < .5 ? 1.0 : (by - ay) / len;
    final left = <(double, double)>[], right = <(double, double)>[];
    for (final (t, r) in [(0.0, r0), (peak * .5, (r0 + mid) * .53), (peak, mid), ((1 + peak) / 2, (mid + r1) * .5), (1.0, r1)]) {
      final x = ax + (bx - ax) * t, y = ay + (by - ay) * t;
      left.add((x - uy * r, y + ux * r));
      right.add((x + uy * r, y - ux * r));
    }
    shape([(ax - ux * r0 * .7, ay - uy * r0 * .7), ...left, (bx + ux * r1 * .7, by + uy * r1 * .7), ...right.reversed], color, (deep(a) + deep(b)) / 2 + bias);
  }

  // Torso: height, half width, front depth, back depth.
  void body(List<(double, double, double, double)> rings, int color, double d) {
    double edge(double w, double z) => sqrt(pow(w * c, 2) + pow(z * s, 2));
    shape([
      for (final (h, w, fz, bz) in rings) (120 - edge(w, s >= 0 ? bz : fz), 312 - h),
      for (final (h, w, fz, bz) in rings.reversed) (120 + edge(w, s >= 0 ? fz : bz), 312 - h),
    ], color, d);
  }
  body(const [(150, 19, 10, 13), (166, 17, 10, 9), (180, 16, 10, 8), (200, 21, 13, 11), (218, 29, 15, 13), (232, 31, 11, 12), (241, 16, 7, 9), (246, 7, 5, 6)], skin, 0);
  body(const [(128, 19, 10, 12), (140, 21, 12, 15), (152, 20, 12, 15), (164, 17.5, 11, 10)], shorts, 3);
  body(const [(160, 18, 11.5, 10.5), (165, 17.5, 11, 10)], 0xFF11161C, 3.2);
  limb((0, 238, 0), (0, 259, 2), 9, 7.5, 8, skin, .2);

  if (c > -.1) {
    for (final m in [-1.0, 1.0]) {
      P q(double x, double h, double z) => (m * x, h, z);
      poly([q(1.5, 232, 11), q(14, 234, 11), q(27, 227, 8), q(24, 215, 12), q(12, 208, 15), q(1.5, 212, 14)], skin, 8);
      for (final (h, w) in const [(203.0, 9.0), (192.0, 8.5), (181.0, 8.0), (169.0, 7.0)]) {
        poly([q(1.2, h + 4, 12), q(w, h + 4.5, 11), q(w, h - 4, 11), q(1.2, h - 5, 12)], skin, 7);
      }
      poly([q(11, 205, 12), q(21, 208, 9), q(16, 185, 9), q(15, 168, 8), q(10, 176, 11)], skin, 6);
      limb(q(3, 238, 9), q(22, 236, 6), 1.2, 2, 1.2, skin, 9);
    }
  }
  if (c < -.1) {
    for (final m in [-1.0, 1.0]) {
      P q(double x, double h, double z) => (m * x, h, -z);
      poly([q(1, 252, 6), q(8, 241, 9), q(24, 232, 11), q(8, 222, 14), q(1, 196, 12)], skin, 8);
      poly([q(9, 222, 13), q(22, 228, 13), q(28, 220, 9), q(14, 212, 14)], skin, 9);
      poly([q(3, 198, 12), q(14, 212, 13), q(27, 214, 8), q(17, 192, 11), q(4, 172, 10)], skin, 7);
      limb(q(4, 196, 10), q(5, 166, 8), 1.5, 3, 1.5, skin, 8);
      limb(q(9, 156, 13), q(10, 138, 14), 7, 9.5, 5, shorts, 8);
    }
  }

  // Head: jaw, ear, hair and face.
  body(const [(252, 5, 8, 2), (257, 9, 11, 7), (266, 11.5, 11, 11), (278, 11.5, 11, 12), (286, 7, 7, 8)], skin, 14);
  if (c > -.1) {
    body(const [(275, 12, 9, 13), (284, 11.5, 11, 13), (291, 6, 6, 8)], hair, 15);
    for (final m in [-1.0, 1.0]) {
      if (s > .5 && m < 0) continue;
      final x = m * 4.6;
      limb((x - 2.6, 273.5, 11), (x + 2.6, 273.5, 11), .7, 1.1, .7, hair, 16);
      limb((x - 1.5, 270, 11), (x + 1.5, 270, 11), 1, 1.4, 1, 0xFF3A2A22, 16);
    }
    limb((0, 271, 11), (0, 263, 13.5), 1, 1.3, 2, skin, 16, .8);
    limb((-3.5, 257.5, 11), (3.5, 257.5, 11), .6, 1.5, .6, 0xFF9C5A50, 16);
  } else {
    body(const [(262, 11, 3, 12), (274, 12, 10, 13), (285, 11.5, 11, 13), (291, 6, 6, 8)], hair, 15);
  }
  limb((-11.5 * c.sign, 270, -1), (-11.5 * c.sign, 263, -1), 2.2, 2.8, 1.6, skin, s > .5 ? 24 : 1);

  for (final m in [-1.0, 1.0]) {
    P q(double x, double h, double z) => (m * x, h, z);
    final hip = q(11, 146, 0), knee = q(13, 84, 1), ankle = q(14, 17, -1);
    limb(hip, knee, 10, 11.5, 6, skin, -.3);
    limb(q(16, 112, 2), q(16, 90, 3), 2, 6, 3, skin, .1);
    limb(q(9, 106, 4), q(10, 88, 4), 1.5, 5, 3, skin, .2, .7);
    limb(hip, lerp(hip, knee, .5), 11.5, 11.5, 9, shorts, 2.5);
    limb(q(13, 87, 4), q(13, 80, 4), 3.5, 4.5, 3, skin, .3);
    limb(knee, ankle, 6, 6.5, 3.2, skin, -.2, .3);
    limb(q(14, 76, -3), q(14, 36, -2), 3, 8, 2, skin, c < 0 ? 4 : -.4, .3);
    limb(ankle, q(14, 24, -1), 4.2, 4.5, 4, 0xFFE8ECEF, .4);
    limb(q(14, 10, -5), q(15, 7, 17), 7, 6.5, 4.5, 0xFFD5DBE0, .5);
    limb(q(14, 3, -7), q(15, 3, 19), 2.5, 3, 2.5, 0xFF39424C, .6);

    final effort = .3 + .7 * p;
    final main = mix(skin, mainRed, effort), help = mix(skin, helpRed, effort);
    final sh = q(31, 227, 0), el = q(37, 180, 1);
    final a = (8 + 130 * p) * pi / 180;
    P along(double t, double side, double front) => add(lerp(sh, el, t), (m * side, 0, front));
    final wr = add(el, (m * 3, -40 * cos(a), 40 * sin(a)));
    final face = c * 7, front = c > -.1 ? max(face, 2.5) : face;
    limb(sh, el, 7.5, 7, 4.8, skin, 0);
    limb(along(.1, 0, -4), along(.9, 0, -2), 3, 7 - p, 2.5, skin, -face, .4);
    limb(along(.2, -.5, 3.5), along(.94 - .15 * p, 0, 3), 2.8, 6 + 4.2 * p, 2.2, main, front, .55);
    limb(along(.55, 4, 1), along(1, 1, 0), 2.2, 4, 2, help, 1.5);
    limb(add(sh, (0, 6, -1)), along(.4, 2, 0), 5.5, 9.5, 1.5, skin, 3.2, .35);
    limb(add(sh, (0, 3, 6)), along(.34, 0, 4), 3.5, 4.8, 1.2, help, face + 3.5, .35);
    limb(el, wr, 5, 6.8, 3, help, 1, .28);
    limb(add(el, (m * 3, 2, 1)), lerp(el, wr, .7), 3, 4.6, 1.5, help, 1.3, .35);
    final hand = lerp(el, wr, 1.17);
    limb(wr, hand, 3.2, 4.8, 3.8, skin, 2, .7);
    limb(add(hand, (-12, 0, 0)), add(hand, (12, 0, 0)), 1.8, 1.8, 1.8, 0xFFAEB7C0, 2.5);
    for (final e in [-12.0, -8.5, 8.5, 12.0]) {
      final big = e.abs() < 10 ? 8.5 : 6.8;
      final hex = [for (var k = 0; k < 6; k++) add(hand, (e, big * cos(k * pi / 3), big * sin(k * pi / 3)))];
      final slab = [add(hand, (e - 1.8, big, 0)), add(hand, (e + 1.8, big, 0)), add(hand, (e + 1.8, -big, 0)), add(hand, (e - 1.8, -big, 0))];
      poly(s.abs() > .9 ? hex : slab, 0xFF59636E, 4 - e * s / 20, round: false);
    }
    for (final x in [-3.6, -1.2, 1.2, 3.6]) {
      limb(add(hand, (x, 3, 1.5)), add(hand, (x, -1.5, 3.5)), 1.2, 1.35, 1.1, skin, 5 + (c < 0 ? -4 : 0));
    }
    limb(lerp(wr, hand, .4), add(hand, (-m * 4, 1, 4)), 1.9, 1.8, 1.2, skin, 5.2);
  }
  out.sort((a, b) => a.depth.compareTo(b.depth));
  return out;
}
