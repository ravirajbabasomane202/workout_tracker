// Shared timing, cues and rep logic. Pure Dart. Times are in seconds.
enum Phase { reset, lift, hold, lower }

const words = {Phase.reset: 'Reset', Phase.lift: 'Lift', Phase.hold: 'Hold', Phase.lower: 'Lower slowly'};
const safety = 0, fix = 1, phaseCue = 2, count = 3, praise = 4;

class Timing {
  final int lift, hold, lower, reset;
  const Timing([this.lift = 2, this.hold = 1, this.lower = 3, this.reset = 1]);
  static Timing parse(String? s) {
    final v = (s ?? '').split(',').map((e) => int.tryParse(e.trim()) ?? -1).toList();
    return v.length == 4 && v.every((n) => n >= 0 && n <= 10) && v[0] > 0 && v[2] > 0 ? Timing(v[0], v[1], v[2], v[3]) : const Timing();
  }
  int of(Phase p) => [reset, lift, hold, lower][p.index];
  @override
  String toString() => '$lift,$hold,$lower,$reset';
  // Position (0 start, 1 top) at time t, for manual pacing.
  double pace(double t) {
    final x = t % (lift + hold + lower + reset);
    if (x < lift) return x / lift;
    if (x < lift + hold) return 1;
    return x < lift + hold + lower ? 1 - (x - lift - hold) / lower : 0;
  }
}

// Drops messages instead of queueing; only a higher priority interrupts.
class VoiceGate {
  double until = 0;
  int current = 9;
  final last = <String, double>{};
  bool allow(String text, int pr, double t, [double rate = .5]) {
    if (pr <= fix && t - (last[text] ?? -9) < 5) return false;
    // A new phase word replaces an old one.
    if (t < until && (pr > current || (pr == current && pr != phaseCue))) return false;
    last[text] = t;
    current = pr;
    until = t + text.split(' ').length * .2 / rate + .1;
    return true;
  }
}

// Learns top and bottom elbow angles from two practice reps.
class Calibrator {
  double? top, low;
  final tops = <double>[], lows = <double>[];
  bool get done => lows.length >= 2;
  double get from => tops.reduce((a, b) => a + b) / tops.length;
  double get to => lows.reduce((a, b) => a + b) / lows.length;
  // True when a practice rep completes.
  bool add(double a) {
    if (done) return false;
    if (low == null) {
      if (top == null || a > top!) top = a;
      if (top! - a > 40) low = a;
    } else {
      if (a < low!) low = a;
      if (a > top! - 20 && top! - low! > 60) {
        tops.add(top!);
        lows.add(low!);
        top = a;
        low = null;
        return true;
      }
    }
    return false;
  }
}

class Rep {
  final double lift, lower;
  Rep(this.lift, this.lower);
}

class RepEngine {
  final Timing timing;
  final int target;
  RepEngine(this.timing, this.target);
  Phase phase = Phase.reset;
  int second = 0;
  final reps = <Rep>[];
  final mistakes = <String, int>{};
  double since = -10, lifted = 0, edge = 0, prev = 0, prevT = 0;
  double? onset, topAt;
  bool held = false, dirty = false, prompted = false;

  int get shown => phase == Phase.lower ? (timing.lower - second).clamp(0, 10) : second;
  void abort() { phase = Phase.reset; second = 0; onset = null; topAt = null; }
  void mistake(String m) => mistakes[m] = (mistakes[m] ?? 0) + 1;
  void fault(String m) { dirty = true; mistake(m); }

  // Call from a steady timer with the latest position (0 start, 1 end).
  List<(String, int)> update(double p, double t) {
    final out = <(String, int)>[];
    final speed = t > prevT ? (p - prev).abs() / (t - prevT) : 9.0;
    prev = p; prevT = t;
    void go(Phase next, double from, {bool speak = true}) {
      phase = next; since = from; second = 0; edge = p; onset = null;
      if (speak) out.add((words[next]!, phaseCue));
    }
    void bad(String m) { fault(m); out.add((m, fix)); }
    switch (phase) {
      case Phase.reset:
        if (t - since < timing.reset - .2 || p <= .08) { onset = null; break; }
        onset ??= t;
        if (p > .15 && t - onset! >= .15) { held = false; dirty = false; topAt = null; go(Phase.lift, onset!); }
      case Phase.lift:
        if (p > edge) edge = p;
        if (p >= .9) {
          if (topAt == null) {
            topAt = t;
            lifted = (t - since) / .85;
            if (lifted < timing.lift - .5) bad('Slow down');
          }
          if (speed < .25 && t - topAt! >= .1) { prompted = false; go(Phase.hold, topAt!); }
        } else if (topAt != null && p < .8) {
          go(Phase.lower, t);
        } else if (topAt == null && (p < edge - .2 || p < .08)) {
          bad('Go higher'); abort();
        }
      case Phase.hold:
        final el = t - since;
        if (el >= timing.hold - .3) held = true;
        if (el >= timing.hold && !prompted) { prompted = true; out.add((words[Phase.lower]!, phaseCue)); }
        if (p >= .95) { onset = null; } else { onset ??= t; }
        if (p < .85 && t - onset! >= .15) go(Phase.lower, onset!, speak: !prompted);
      case Phase.lower:
        if (p < edge) edge = p;
        if (p <= .12) {
          final down = (t - since) / .85;
          if (!held) {
            bad('Hold longer');
          } else {
            reps.add(Rep(lifted, down));
            final n = reps.length, left = target - n;
            final fast = down < timing.lower - .5;
            if (fast) fault('Slow down');
            final note = fast ? '. Slow down' : left == 0 ? '' : left == 1 ? '. Last one' : left == 2 ? '. Two more' : n == target ~/ 2 ? '. Halfway' : dirty ? '' : '. Good rep';
            out.add(('$n$note', phaseCue));
          }
          phase = Phase.reset; since = t; second = 0; onset = null;
        } else if (p > edge + .25) {
          bad('Go lower'); abort();
        }
    }
    final s = (t - since).floor();
    if (phase != Phase.reset && s > second && s <= timing.of(phase)) {
      second = s;
      out.add(('${phase == Phase.lower ? timing.lower - s + 1 : s}', count));
    }
    return out;
  }

  // lift average, lower average, best rep number, top mistake, tip
  (double, double, int, String, String) summary() {
    double avg(double Function(Rep) f) => reps.isEmpty ? 0 : reps.fold<double>(0, (a, r) => a + f(r)) / reps.length;
    double off(Rep r) => (r.lift - timing.lift).abs() + (r.lower - timing.lower).abs();
    var best = 0;
    for (var i = 1; i < reps.length; i++) { if (off(reps[i]) < off(reps[best])) best = i; }
    final top = mistakes.isEmpty ? 'None' : mistakes.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    const tips = {'Slow down': 'Count each second fully', 'Go higher': 'Curl all the way up', 'Go lower': 'Straighten arms at bottom', 'Hold longer': 'Pause one full second', 'Elbow forward': 'Keep elbow by ribs', 'Even arms': 'Move both arms together', 'Elbows still': 'Pin elbows to sides', 'Stop swinging': 'Try a lighter weight'};
    return (avg((r) => r.lift), avg((r) => r.lower), reps.isEmpty ? 0 : best + 1, top, tips[top] ?? 'Keep this tempo');
  }
}
