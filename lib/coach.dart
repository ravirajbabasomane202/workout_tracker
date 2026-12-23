import 'dart:async';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'main.dart';
import 'session.dart';
import 'pose.dart';

typedef L = PoseLandmarkType;

class CoachScreen extends StatefulWidget {
  final Ex ex;
  final DateTime date;
  final int set;
  const CoachScreen(this.ex, this.date, this.set, {super.key});
  @override
  State<CoachScreen> createState() => _CoachState();
}

class _CoachState extends State<CoachScreen> with WidgetsBindingObserver {
  CameraController? cam;
  final detector = PoseDetector(options: PoseDetectorOptions());
  final tts = FlutterTts();
  Timer? clock;
  CameraLensDirection lens = CameraLensDirection.front;
  Pose? pose;
  Size image = const Size(1, 1);
  bool busy = false, muted = false, paused = false, saving = false;
  bool manual = false;
  String message = '';
  int reps = 0, countdown = -1, held = 0, stage = 0; // stage: 0 start, 1 going, 2 returning
  double? smooth;
  double peak = 0;
  DateTime? ready, returned;
  DateTime corrected = DateTime(2000);

  bool get pro => widget.ex.name == 'Biceps Curl';
  final cal = Calibrator(), gate = VoiceGate(), watch = Stopwatch()..start();
  late final engine = RepEngine(Timing.parse(store.kv['timing:${widget.ex.name}']), target);
  Timer? pacer;
  double paceAt = 0;
  double? midX;
  bool lost = false, flagged = false;
  double get now => watch.elapsedMilliseconds / 1000;
  String get level => store.kv['say:level'] ?? 'full';
  double get rate => double.tryParse(store.kv['say:rate'] ?? '') ?? .5;

  void cue(String text, int pr) {
    if (level != 'full') text = text.replaceAll('. Good rep', '');
    if (pr == count && (store.kv['say:secs'] == 'off' || level != 'full')) return;
    if (pr == praise && level != 'full') return;
    if (!gate.allow(text, pr, now, rate)) return;
    if (pr <= fix) flagged = true;
    if (pr != count) setState(() => message = text);
    if (muted) return;
    if (level == 'beeps') { SystemSound.play(SystemSoundType.click); return; }
    tts.stop().then((_) => tts.speak(text));
  }

  void drive(double p) {
    final n = engine.reps.length;
    for (final (text, pr) in engine.update(p, now)) {
      // No praise for a rep that had a correction.
      if (pr == praise && flagged) continue;
      cue(text, pr);
    }
    setState(() => reps = engine.reps.length);
    if (engine.reps.length > n) flagged = false;
    if (reps >= target) { pacer?.cancel(); finish(); }
  }

  final signal = Signal();
  final log = <String>[], faults = <String, double>{};
  Timer? loop;
  String? view;
  double? position, lean;
  double repStart = 0, fps = 0, lastFrame = 0, conf = 0;
  bool debug = false;

  // Fault must last 0.5 s before it is called.
  void check(bool wrong, String m) {
    if (!wrong || engine.phase == Phase.reset) { faults.remove(m); return; }
    if (now - faults.putIfAbsent(m, () => now) < .5 || now - (gate.last[m] ?? -9) < 5) return;
    engine.fault(m);
    cue(m, fix);
  }

  void halt(String why) {
    if (!active) countdown = -1;
    engine.abort();
    position = null;
    lost = true;
    cue(why, safety);
  }

  // Runs every 50 ms, so seconds do not depend on camera frames.
  void step() {
    if (!active || paused || saving || manual || lost) return;
    if (now - signal.seen > .3) return halt('Show your arm');
    if (position != null) drive(position!);
  }

  void curl() {
    final t = now;
    if (lastFrame > 0) fps = fps * .9 + .1 / max(.001, t - lastFrame);
    lastFrame = t;
    double seen(List<L> ids) => ids.map((i) => point(i)?.likelihood ?? 0).reduce(min);
    const left = [L.leftShoulder, L.leftElbow, L.leftWrist, L.leftHip], right = [L.rightShoulder, L.rightElbow, L.rightWrist, L.rightHip];
    final useLeft = seen(left) >= seen(right);
    final ids = useLeft ? left : right;
    conf = seen(ids);
    if (conf == 0) {
      if (t - signal.seen > .3) halt(point(ids[3]) == null ? 'Show your hips' : 'Show your arm');
      return;
    }
    final [s, el, w, h] = [for (final i in ids) point(i)!];
    final torso = max(1.0, sqrt(pow(s.x - h.x, 2) + pow(s.y - h.y, 2)));
    if (torso > image.height * .45) return halt('Step back');
    if (torso < image.height * .15) return halt('Come closer');
    final ls = point(L.leftShoulder), rs = point(L.rightShoulder);
    final width = ls == null || rs == null ? 0.0 : (ls.x - rs.x).abs() / torso;
    final facing = width < .4 ? 'side' : width > .6 ? 'front' : null;
    if (view == null) {
      if (facing == null) return halt('Turn sideways');
      view = facing;
      final saved = (store.kv['cal:${widget.ex.name}:$view'] ?? '').split(',').map(double.tryParse).toList();
      if (saved.length == 2 && !saved.contains(null)) {
        cal.tops.addAll([saved[0]!, saved[0]!]);
        cal.lows.addAll([saved[1]!, saved[1]!]);
      }
    } else if (facing != null && facing != view) {
      return halt(view == 'side' ? 'Turn sideways' : 'Face the phone');
    }
    final a = signal.add(angle([s, el, w]), t);
    if (a == null) return;
    if (lost) { lost = false; cue('Resume', phaseCue); }
    if (!cal.done) {
      if (cal.add(a)) {
        if (t - repStart < 1.5) {
          cal.tops.removeLast();
          cal.lows.removeLast();
          say('Slower please');
        } else {
          say(cal.done ? 'Good. Get ready' : 'Once more');
          if (cal.done) store.put('cal:${widget.ex.name}:$view', '${cal.from},${cal.to}');
        }
        repStart = t;
      }
      return;
    }
    if (countdown < 0) countdown = 4; // the next tick says 3
    position = (a - cal.from) / (cal.to - cal.from);
    log.add('${t.toStringAsFixed(2)},${signal.raw!.round()},${a.round()},${position!.toStringAsFixed(2)},${engine.phase.name},${conf.toStringAsFixed(2)}');
    if (log.length > 3000) log.removeAt(0);
    if (!active) return;
    final back = atan2((s.x - h.x).abs(), (s.y - h.y).abs()) * 180 / pi;
    if (engine.phase == Phase.reset) lean = back;
    check(lean != null && (back - lean!).abs() > 10, 'Stop swinging');
    if (view == 'side') {
      check((el.x - s.x).abs() > torso * .3, 'Elbow forward');
    } else if (point(L.leftElbow) != null && point(L.rightElbow) != null && point(L.leftWrist) != null && point(L.rightWrist) != null) {
      check((point(L.leftElbow)!.x - ls!.x).abs() > torso * .35 || (point(L.rightElbow)!.x - rs!.x).abs() > torso * .35, 'Elbows still');
      check((angle([ls!, point(L.leftElbow)!, point(L.leftWrist)!]) - angle([rs!, point(L.rightElbow)!, point(L.rightWrist)!])).abs() > 25, 'Even arms');
    }
  }

  Widget guide() {
    final color = message == words[engine.phase] ? const {Phase.lift: Colors.blue, Phase.hold: Colors.orange, Phase.lower: Colors.green, Phase.reset: Colors.blueGrey}[engine.phase]! : gate.current <= fix ? Colors.red : Colors.blueGrey;
    final total = max(1, engine.timing.of(engine.phase));
    return Column(children: [
      if (debug) Text('$view ${signal.raw?.round()}° ${position == null ? '-' : (position! * 100).round()}% ${engine.phase.name} conf ${conf.toStringAsFixed(2)} ${fps.round()} fps'),
      FittedBox(child: Text(countdown > 0 ? '$countdown' : message.toUpperCase(), maxLines: 1, style: TextStyle(fontSize: 64, fontWeight: FontWeight.w900, color: color))),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        SizedBox(width: 110, height: 110, child: Stack(fit: StackFit.expand, children: [
          CircularProgressIndicator(strokeWidth: 12, color: color, value: (engine.second / total).clamp(0.0, 1.0)),
          Center(child: Text('${engine.shown}', style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w900))),
        ])),
        Text('$reps / $target', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900)),
      ]),
    ]);
  }

  Future<void> options() async {
    setState(() { paused = true; engine.abort(); });
    final t = TextEditingController(text: '${engine.timing}');
    await showDialog<void>(context: context, builder: (c) => StatefulBuilder(builder: (c, redraw) {
      Future<void> set(String k, String v) async { await store.put(k, v); redraw(() {}); }
      return AlertDialog(title: const Text('Coach settings'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: t, decoration: const InputDecoration(labelText: 'Lift,hold,lower,reset (next set)')),
        SwitchListTile(title: const Text('Count seconds'), value: store.kv['say:secs'] != 'off', onChanged: (v) => set('say:secs', v ? 'on' : 'off')),
        DropdownButton<String>(value: level, items: [for (final v in ['full', 'short', 'beeps']) DropdownMenuItem(value: v, child: Text(v))], onChanged: (v) => set('say:level', v!)),
        Slider(min: .3, max: .8, value: rate, label: 'Speech speed', onChanged: (v) async { await set('say:rate', '$v'); await tts.setSpeechRate(v); }),
        SwitchListTile(title: const Text('Debug numbers'), value: debug, onChanged: (v) => redraw(() => debug = v)),
        TextButton(onPressed: () async {
          cal.tops.clear(); cal.lows.clear(); cal.top = null; cal.low = null; view = null; countdown = -1;
          for (final v in ['side', 'front']) { await store.put('cal:${widget.ex.name}:$v', ''); }
        }, child: const Text('Recalibrate')),
        TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: 'time,raw,smooth,progress,phase,confidence\n${log.join('\n')}')), child: const Text('Copy test log')),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))]);
    }));
    await store.put('timing:${widget.ex.name}', '${Timing.parse(t.text)}');
    if (mounted) setState(() => paused = false);
  }

  String get kind => const {
    'Biceps Curl': 'curl', 'Hammer Curl': 'curl', 'Shoulder Press': 'press', 'Goblet Squat': 'squat', 'Dumbbell Squat': 'squat',
    'Dumbbell Floor Press': 'floor', 'Floor Press': 'floor', 'Dumbbell Squeeze Press': 'floor', 'Dumbbell Floor Fly': 'fly', 'Push-ups': 'pushup',
    'Overhead Triceps Extension': 'overhead', 'Triceps Kickback': 'kickback', 'Bent-Over Dumbbell Row': 'row', 'Bent-Over Row': 'row', 'Single-Arm Row': 'row',
    'Reverse Fly': 'reverse', 'Rear Delt Fly': 'reverse', 'Lateral Raise': 'lateral', 'Shrugs': 'shrug', 'Calf Raises': 'calf', 'Romanian Deadlift': 'rdl',
    'Bulgarian Split Squat': 'lunge', 'Reverse Lunges': 'lunge', 'Lying Leg Raises': 'leg', 'Russian Twists': 'twist', 'Bird Dog': 'bird', 'Plank': 'plank',
  }[widget.ex.name] ?? 'stretch';
  bool get side => const ['floor', 'pushup', 'overhead', 'kickback', 'row', 'rdl', 'lunge', 'leg', 'bird', 'plank'].contains(kind);
  bool get beta => const ['fly', 'shrug', 'calf', 'twist', 'bird', 'reverse'].contains(kind);
  bool get fullBody => !const ['fly', 'twist', 'stretch'].contains(kind);
  String get placing => kind == 'fly' || kind == 'twist' ? 'Put the phone at your feet, facing you' : side ? 'Turn sideways to the phone, whole body in view' : 'Face the phone, 2 to 3 metres away';
  bool holding = false;
  double? base;
  bool get timed => widget.ex.reps.contains('sec') || widget.ex.reps.contains('min');
  bool get active => countdown == 0;
  int get target => int.parse(RegExp(r'\d+').allMatches(widget.ex.reps).last[0]!) * (widget.ex.reps.contains('min') ? 60 : 1);

  void say(String text, {bool voice = true}) {
    if (!mounted) return;
    setState(() => message = text);
    if (voice && !muted) tts.speak(text);
  }

  // One correction at a time, at least 4 s apart.
  void correct(String text) {
    if (DateTime.now().difference(corrected).inSeconds < 4) return;
    corrected = DateTime.now();
    say(text);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    clock = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    tts.setSpeechRate(rate);
    openCamera();
    if (pro) loop = Timer.periodic(const Duration(milliseconds: 50), (_) => step());
  }

  void tick() {
    if (paused || saving) return;
    if (countdown > 0) {
      countdown--;
      say(countdown == 0 ? 'Start' : '$countdown');
    } else if (active && timed && (manual || holding)) {
      setState(() => held++);
      if (held % 10 == 0) say('Keep breathing');
      if (held == target) finish();
    }
  }

  Future<void> openCamera() async {
    try {
      final all = await availableCameras();
      final c = CameraController(all.firstWhere((x) => x.lensDirection == lens, orElse: () => all.first),
          ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.nv21);
      cam = c;
      await c.initialize();
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted || cam != c) return;
      await c.startImageStream((frame) => process(frame, c.description));
      if (pro) return say('${widget.ex.name}. Set ${widget.set} of ${widget.ex.sets}. $target reps. ${widget.ex.kg.round()} kilos. Stand tall, elbows at sides, side on to the phone. Then do two practice reps.');
      say(beta ? '$placing. This count is beta, check it' : placing);
    } catch (_) {
      say('Camera unavailable. Allow camera access in Settings, or count manually.', voice: false);
    }
  }

  Future<void> closeCamera() async {
    final c = cam;
    cam = null;
    pose = null;
    if (mounted) setState(() {});
    await c?.dispose();
  }

  Uint8List nv21(CameraImage f) {
    if (f.planes.length == 1) return f.planes.first.bytes;
    final w = f.width, h = f.height, out = Uint8List(w * h * 3 ~/ 2);
    final y = f.planes[0], u = f.planes[1], v = f.planes[2];
    for (var r = 0; r < h; r++) {
      out.setRange(r * w, r * w + w, y.bytes, r * y.bytesPerRow);
    }
    var i = w * h;
    for (var r = 0; r < h ~/ 2; r++) {
      for (var c = 0; c < w ~/ 2; c++) {
        final at = r * u.bytesPerRow + c * (u.bytesPerPixel ?? 1);
        out[i++] = v.bytes[at];
        out[i++] = u.bytes[at];
      }
    }
    return out;
  }

  Future<void> process(CameraImage f, CameraDescription d) async {
    if (busy || paused || saving) return;
    busy = true;
    try {
      final rotation = InputImageRotationValue.fromRawValue(d.sensorOrientation)!;
      final found = await detector.processImage(InputImage.fromBytes(
          bytes: nv21(f),
          metadata: InputImageMetadata(size: Size(f.width.toDouble(), f.height.toDouble()), rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: f.width)));
      if (!mounted || paused || saving || manual) return;
      final turned = d.sensorOrientation % 180 != 0;
      image = turned ? Size(f.height.toDouble(), f.width.toDouble()) : Size(f.width.toDouble(), f.height.toDouble());
      setState(() => pose = found.isEmpty ? null : found.first);
      track();
    } catch (_) {
      say('Could not read the camera. Use manual counting.', voice: false);
    } finally {
      busy = false;
    }
  }

  PoseLandmark? point(L t) {
    final p = pose?.landmarks[t];
    if (p == null || p.likelihood < .6 || p.x < 0 || p.x > image.width || p.y < 0 || p.y > image.height) return null;
    return p;
  }

  // Value for each visible side of the body; null if neither (side view) or not both (front view).
  double? sides(List<L> left, List<L> right, double Function(List<PoseLandmark>) f, [double Function(double, double)? pick]) {
    final found = <double>[];
    for (final set in [left, right]) {
      final pts = [for (final t in set) point(t)];
      if (!pts.contains(null)) found.add(f([for (final p in pts) p!]));
    }
    if (found.isEmpty || (!side && found.length < 2)) return null;
    if (found.length == 1) return found.first;
    return pick == null ? (found[0] + found[1]) / 2 : pick(found[0], found[1]);
  }

  double angle(List<PoseLandmark> p) {
    final d = (atan2(p[0].y - p[1].y, p[0].x - p[1].x) - atan2(p[2].y - p[1].y, p[2].x - p[1].x)).abs() * 180 / pi;
    return d > 180 ? 360 - d : d;
  }

  double? joint(L a, L b, L c, L d, L e, L f, [double Function(double, double)? pick]) => sides([a, b, c], [d, e, f], angle, pick);
  double? elbow([double Function(double, double)? pick]) => joint(L.leftShoulder, L.leftElbow, L.leftWrist, L.rightShoulder, L.rightElbow, L.rightWrist, pick);
  double? hips(L end, L other) => joint(L.leftShoulder, L.leftHip, end, L.rightShoulder, L.rightHip, other);

  // (value now, value at start, value at end of the rep)
  (double?, double, double) measure() {
    final ls = point(L.leftShoulder), rs = point(L.rightShoulder), lw = point(L.leftWrist), rw = point(L.rightWrist);
    final lh = point(L.leftHip), rh = point(L.rightHip), nose = point(L.nose);
    final wide = ls == null || rs == null ? null : max(1.0, (ls.x - rs.x).abs());
    double? spread() => wide == null || lw == null || rw == null ? null : (lw.x - rw.x).abs() / wide;
    switch (kind) {
      case 'curl': return (elbow(), 150, 65);
      case 'press': return (elbow(), 95, 155);
      case 'squat': return (sides([L.leftHip, L.leftKnee, L.leftAnkle], [L.rightHip, L.rightKnee, L.rightAnkle], (p) => (p[1].y - p[0].y) / max(1, p[2].y - p[1].y)), .9, .35);
      case 'floor': return (elbow(), 95, 155);
      case 'pushup': return (elbow(), 155, 95);
      case 'overhead': return (elbow(), 150, 80);
      case 'kickback': return (elbow(min), 95, 150);
      case 'row': return (elbow(min), 155, 100);
      case 'fly': return (spread(), .7, 2.2);
      case 'reverse': return (spread(), 1.0, 2.3);
      case 'lateral': return (joint(L.leftHip, L.leftShoulder, L.leftElbow, L.rightHip, L.rightShoulder, L.rightElbow), 20, 80);
      // Small movements are compared with where you stood at the start.
      case 'shrug': return (wide == null || nose == null ? null : (nose.y - ls!.y) / wide, base ?? 0, (base ?? 0) + .12);
      case 'calf': return (lh == null || ls == null ? null : lh.y / max(1, lh.y - ls.y), base ?? 0, (base ?? 0) - .1);
      case 'rdl': return (hips(L.leftKnee, L.rightKnee), 165, 110);
      case 'lunge': return (joint(L.leftHip, L.leftKnee, L.leftAnkle, L.rightHip, L.rightKnee, L.rightAnkle, min), 160, 105);
      case 'leg': return (hips(L.leftAnkle, L.rightAnkle), 160, 110);
      case 'twist': return (wide == null || lw == null || rw == null || lh == null || rh == null ? null : ((lw.x + rw.x) - (lh.x + rh.x)) / 2 / wide, -.4, .4);
      case 'bird': return (joint(L.leftHip, L.leftShoulder, L.leftWrist, L.rightHip, L.rightShoulder, L.rightWrist, max), 95, 150);
      case 'plank': return (hips(L.leftAnkle, L.rightAnkle), 0, 180);
      default: return (ls == null && rs == null ? null : 1, 0, 1);
    }
  }

  void track() {
    if (pro) return curl();
    holding = false;
    String? problem;
    if (pose == null) {
      problem = 'Step into the frame and check the lighting';
    } else if (fullBody && point(L.leftAnkle) == null && point(L.rightAnkle) == null) {
      problem = 'Move back until I can see your feet';
    } else if (fullBody && point(L.nose) == null) {
      problem = 'Move the phone until I can see your head';
    } else if (measure().$1 == null) {
      problem = placing;
    }
    if (problem != null) {
      // Lost tracking: drop the half-finished rep so nothing is guessed.
      stage = 0; smooth = null; ready = null; base = null;
      if (!active) countdown = -1;
      correct(problem);
      return;
    }
    if (countdown < 0) {
      ready ??= DateTime.now();
      if (DateTime.now().difference(ready!).inMilliseconds > 1500) {
        countdown = 3;
        say('3');
      }
    }
    if (!active) return;
    if (kind == 'stretch') {
      holding = true;
    } else if (kind == 'plank') {
      holding = measure().$1! > 155;
      if (!holding) correct('Keep your body in a straight line');
    } else {
      count();
    }
  }

  void count() {
    final press = kind == 'press';
    // Arms hanging down are not a press.
    if (press && (point(L.leftWrist)!.y > point(L.leftElbow)!.y || point(L.rightWrist)!.y > point(L.rightElbow)!.y)) {
      stage = 0; smooth = null;
      return correct('Bring the dumbbells to your shoulders');
    }
    if (kind == 'shrug' || kind == 'calf') base ??= measure().$1;
    final (value, from, to) = measure();
    final raw = (value! - from) / (to - from);
    smooth = smooth == null ? raw : smooth! * .6 + raw * .4;
    final p = smooth!;
    final now = DateTime.now();
    final lowers = const ['squat', 'pushup', 'overhead', 'rdl', 'lunge', 'fly'].contains(kind);
    final out = lowers ? 'Lower, inhale' : 'Lift, exhale';
    final back = lowers ? 'Lift, exhale' : 'Lower, inhale';

    if (stage == 0 && p > .25) {
      stage = 1; peak = p; say(out);
    } else if (stage == 1) {
      peak = max(peak, p);
      if (p >= .9) {
        stage = 2; returned = now; say('Hold');
      } else if (p < .1) {
        stage = 0;
        if (peak > .4) correct(lowers ? 'Go lower' : 'Go a little further');
      }
    } else if (stage == 2) {
      if (p < .75 && message == 'Hold') {
        returned = now; say(back);
      } else if (p <= .15) {
        stage = 0;
        reps++;
        final fast = now.difference(returned!).inMilliseconds < 1500;
        say(fast ? '$reps. Slow down on the way back' : '$reps');
        if (reps >= target) finish();
      }
    }

    double width(L a, L b) => (point(a)!.x - point(b)!.x).abs();
    if (kind == 'squat' && p > .5 && width(L.leftKnee, L.rightKnee) < width(L.leftAnkle, L.rightAnkle) * .8) correct('Push your knees out');
    if (kind == 'curl') {
      final torso = width(L.leftShoulder, L.rightShoulder);
      if (width(L.leftElbow, L.leftShoulder) > torso * .5 || width(L.rightElbow, L.rightShoulder) > torso * .5) correct('Keep elbows still');
    }
  }

  Future<void> finish() async {
    if (saving) return;
    saving = true;
    var note = '';
    if (pro && engine.reps.isNotEmpty) {
      final (up, down, best, top, tip) = engine.summary();
      note = 'Lift ${up.toStringAsFixed(1)} s, lower ${down.toStringAsFixed(1)} s\nBest rep: $best\nTop mistake: $top\nNext set: $tip';
      say('Set complete');
    }
    final r = TextEditingController(text: '${timed ? (widget.ex.reps.contains('min') ? max(1, held ~/ 60) : held) : reps}');
    final w = TextEditingController(text: '${widget.ex.kg}');
    final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (c) => AlertDialog(
      title: Text('Save set ${widget.set}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: r, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: timed ? 'Time' : 'Reps')),
        if (note.isNotEmpty) Text('$note\n${widget.set < widget.ex.sets ? 'Up next: set ${widget.set + 1}' : 'Last set'}'),
        const SizedBox(height: 8),
        TextField(controller: w, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'kg')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        FilledButton(onPressed: () {
          final n = int.tryParse(r.text), kg = double.tryParse(w.text);
          if (n != null && n > 0 && n <= 1000 && kg != null && kg >= 0 && kg <= 100) Navigator.pop(c, true);
        }, child: const Text('Save')),
      ],
    ));
    if (ok != true) { saving = false; return; }
    await store.save(widget.date, widget.ex.name, widget.set, int.parse(r.text), double.parse(w.text));
    if (note.isNotEmpty) {
      final (up, down, _, top, _) = engine.summary();
      await store.put('sum:${key(widget.date)}:${widget.ex.name}:${widget.set}', '${up.toStringAsFixed(1)},${down.toStringAsFixed(1)},$top');
    }
    say(widget.set < widget.ex.sets ? 'Set saved. Rest, then set ${widget.set + 1}' : 'Exercise complete');
    if (mounted) Navigator.pop(context, true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (manual) return;
    if (state == AppLifecycleState.inactive && cam?.value.isInitialized == true) closeCamera();
    if (state == AppLifecycleState.resumed && cam == null) openCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    pacer?.cancel();
    loop?.cancel();
    tts.stop();
    cam?.dispose();
    detector.close();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = cam;
    return Scaffold(
      appBar: AppBar(title: Text(widget.ex.name), actions: [
        if (pro) IconButton(tooltip: 'Coach settings', icon: const Icon(Icons.tune), onPressed: options),
        IconButton(tooltip: muted ? 'Unmute' : 'Mute', icon: Icon(muted ? Icons.volume_off : Icons.volume_up), onPressed: () { setState(() => muted = !muted); tts.stop(); }),
        if (!manual) IconButton(tooltip: 'Switch camera', icon: const Icon(Icons.cameraswitch), onPressed: () async {
          lens = lens == CameraLensDirection.front ? CameraLensDirection.back : CameraLensDirection.front;
          countdown = -1; stage = 0; ready = null; smooth = null; base = null;
          await closeCamera();
          await openCamera();
        }),
      ]),
      body: SafeArea(child: Column(children: [
        Text('Set ${widget.set} of ${widget.ex.sets}. Target ${widget.ex.reps}'),
        if (pro) guide() else ...[
        Text(timed ? '${held}s' : '$reps', style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(countdown > 0 ? '$countdown' : message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
        ],
        Expanded(child: manual && pro
            ? const Center(child: Text('Follow the voice'))
            : manual
            ? Center(child: timed ? const Icon(Icons.timer, size: 96) : FilledButton.icon(icon: const Icon(Icons.add), label: const Text('Rep'), onPressed: () { if (paused) return; setState(() => reps++); say('$reps'); }))
            : c != null && c.value.isInitialized
                ? Center(child: CameraPreview(c, child: CustomPaint(painter: _Skeleton(pose, image, c.description.lensDirection == CameraLensDirection.front, !active))))
                : const Center(child: CircularProgressIndicator())),
        const Text('Guidance only, not medical advice. Video is not saved.', style: TextStyle(fontSize: 12)),
        if (!manual) TextButton(onPressed: () { closeCamera(); setState(() { manual = true; countdown = 0; }); if (pro) { engine.abort(); pacer?.cancel(); paceAt = 0; pacer = Timer.periodic(const Duration(milliseconds: 100), (_) { if (!paused && !saving) { drive(engine.timing.pace(paceAt)); paceAt += .1; } }); return; } say(timed ? 'Timer running. Keep breathing' : 'Manual counting. Tap plus after each rep'); }, child: const Text('Count manually')),
        Wrap(spacing: 8, children: [
          OutlinedButton(onPressed: () => setState(() { paused = !paused; engine.abort(); paceAt = 0; stage = 0; smooth = null; tts.stop(); }), child: Text(paused ? 'Resume' : 'Pause')),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Stop')),
          FilledButton(onPressed: finish, child: const Text('Finish set')),
        ]),
      ])),
    );
  }
}

class _Skeleton extends CustomPainter {
  final Pose? pose;
  final Size image;
  final bool mirror, outline;
  _Skeleton(this.pose, this.image, this.mirror, this.outline);

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = Colors.white70..strokeWidth = 3..style = PaintingStyle.stroke;
    if (outline) {
      final w = size.width, h = size.height;
      canvas.drawCircle(Offset(w / 2, h * .16), h * .06, pen);
      canvas.drawRRect(RRect.fromLTRBR(w * .34, h * .23, w * .66, h * .55, const Radius.circular(30)), pen);
      for (final x in [.42, .58]) { canvas.drawLine(Offset(w * x, h * .55), Offset(w * x, h * .93), pen); }
    }
    Offset? at(L t) {
      final p = pose?.landmarks[t];
      if (p == null || p.likelihood < .6) return null;
      final x = p.x / image.width * size.width;
      return Offset(mirror ? size.width - x : x, p.y / image.height * size.height);
    }
    pen..color = Colors.greenAccent..strokeWidth = 4;
    const bones = [
      (L.leftShoulder, L.rightShoulder), (L.leftHip, L.rightHip),
      (L.leftShoulder, L.leftElbow), (L.leftElbow, L.leftWrist), (L.rightShoulder, L.rightElbow), (L.rightElbow, L.rightWrist),
      (L.leftShoulder, L.leftHip), (L.rightShoulder, L.rightHip),
      (L.leftHip, L.leftKnee), (L.leftKnee, L.leftAnkle), (L.rightHip, L.rightKnee), (L.rightKnee, L.rightAnkle),
    ];
    for (final (a, b) in bones) {
      final p = at(a), q = at(b);
      if (p != null && q != null) canvas.drawLine(p, q, pen);
    }
  }

  @override
  bool shouldRepaint(_Skeleton old) => true;
}
