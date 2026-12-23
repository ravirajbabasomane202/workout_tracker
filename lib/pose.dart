// Signal cleaning. Pure Dart, times in seconds.
import 'dart:math';

class OneEuro {
  final double minCutoff, beta;
  OneEuro([this.minCutoff = 1.5, this.beta = .02]);
  double? x, t;
  double dx = 0;
  double _a(double cutoff, double dt) => 1 / (1 + 1 / (2 * pi * cutoff * dt));
  double add(double v, double now) {
    if (x == null || now <= t!) {
      t = now;
      return x ??= v;
    }
    final dt = now - t!;
    t = now;
    dx += _a(1, dt) * ((v - x!) / dt - dx);
    return x = x! + _a(minCutoff + beta * dx.abs(), dt) * (v - x!);
  }
}

// One joint angle: ignores jumps, bridges gaps up to 0.3 s, then gives null.
class Signal {
  var _f = OneEuro();
  double? raw;
  double seen = -9;
  double? add(double? v, double now) {
    final fresh = now - seen > .3;
    if (v != null && (fresh || (v - raw!).abs() < 45)) {
      if (fresh) _f = OneEuro();
      raw = v;
      seen = now;
      return _f.add(v, now);
    }
    return fresh ? null : _f.x;
  }
}
