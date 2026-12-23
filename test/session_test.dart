import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/session.dart';
import 'package:workout_tracker/pose.dart';

RepEngine run(double Function(double) pos, double secs) {
  final e = RepEngine(const Timing(), 12);
  for (var i = 0; i <= secs * 10; i++) { e.update(pos(i / 10), i / 10); }
  return e;
}

void main() {
  const t = Timing();
  test('paced reps count', () => expect(run(t.pace, 21).reps.length, 3));
  test('short range is rejected', () {
    final e = run((x) => t.pace(x) * .7, 14);
    expect(e.reps, isEmpty);
    expect(e.mistakes.keys, contains('Go higher'));
  });
  test('fast reps are flagged', () => expect(run((x) => t.pace(x * 3), 7).mistakes.keys, contains('Slow down')));
  test('durations are measured', () {
    final r = run(t.pace, 7).reps.single;
    expect(r.lift, closeTo(1.5, .4));
    expect(r.lower, closeTo(3, .6));
  });
  test('timing parse', () {
    expect('${Timing.parse('3,2,4,1')}', '3,2,4,1');
    expect('${Timing.parse('x')}', '2,1,3,1');
  });
  test('voice never queues, repeats fixes after 5 s', () {
    final g = VoiceGate();
    expect(g.allow('Slow down', fix, 0), true);
    expect(g.allow('1', count, .1), false);
    expect(g.allow('Slow down', fix, 3), false);
    expect(g.allow('Slow down', fix, 5), true);
  });
  test('two practice reps calibrate', () {
    final c = Calibrator();
    for (final a in [160, 100, 50, 100, 160, 100, 50, 100, 160]) { c.add(a.toDouble()); }
    expect(c.done, true);
    expect(c.to, 50);
  });
  test('jitter does not add reps', () => expect(run((x) => t.pace(x) + (((x * 20).round().isEven) ? .03 : -.03), 21).reps.length, 3));
  test('short gap bridged, long gap is null', () {
    final s = Signal()..add(160, 0);
    expect(s.add(null, .2), 160);
    expect(s.add(20, .25), 160);
    expect(s.add(null, .5), null);
  });
  test('rest is enforced', () {
    final e = run(t.pace, 5.7);
    expect(e.reps.length, 1);
    for (final at in [5.8, 5.95, 6.1]) { e.update(.5, at); }
    expect(e.phase, Phase.reset);
  });
}
