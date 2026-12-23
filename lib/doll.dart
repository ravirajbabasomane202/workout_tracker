// Exercise demonstrations: pre-rendered 3D image sequences in assets/anim.
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'main.dart';
import 'media.dart';
import 'session.dart';
import 'theme.dart';

class Move {
  final String cue, mistake, slug, main, helpers;
  // d: lowers first, p: held pose, m: sides alternate each rep, n: sides change every 3 reps.
  final String f;
  const Move(this.cue, this.mistake, this.slug, this.main, this.helpers, [this.f = '']);
}

const _press = Move('Keep elbows 45° from your ribs.', 'Bouncing elbows off the floor.', 'floor_press', 'chest', 'triceps, front shoulder');
const _row = Move('Pull elbows toward your hips.', 'Rounding your back.', 'bent_over_row', 'upper back and lats', 'biceps, rear shoulder, forearm');
const _reverse = Move('Lead with the elbows to shoulder level.', 'Swinging your torso.', 'reverse_fly', 'rear shoulder', 'upper back');

const moves = <String, Move>{
  'Dumbbell Floor Press': _press,
  'Floor Press': _press,
  'Dumbbell Squeeze Press': Move('Crush the dumbbells together.', 'Letting them drift apart.', 'squeeze_press', 'chest', 'triceps, front shoulder'),
  'Dumbbell Floor Fly': Move('Keep a soft, fixed elbow bend.', 'Turning it into a press.', 'floor_fly', 'chest', 'front shoulder', 'd'),
  'Push-ups': Move('Hold one line from head to heels.', 'Sagging hips.', 'push_ups', 'chest', 'triceps, front shoulder, abs', 'd'),
  'Overhead Triceps Extension': Move('Point elbows up.', 'Flaring elbows and arching.', 'overhead_triceps', 'triceps', 'forearm', 'd'),
  'Triceps Kickback': Move('Keep the upper arm still.', 'Swinging the whole arm.', 'triceps_kickback', 'triceps', 'rear shoulder'),
  'Biceps Curl': Move('Elbows stay by your sides.', 'Leaning back to lift.', 'biceps_curl', 'biceps brachii', 'brachialis, forearm (brachioradialis), front shoulder'),
  'Hammer Curl': Move('Palms face each other.', 'Elbows drifting forward.', 'hammer_curl', 'brachialis, forearm', 'biceps, front shoulder'),
  'Bent-Over Dumbbell Row': _row,
  'Bent-Over Row': _row,
  'Single-Arm Row': Move('Keep hips and shoulders square.', 'Twisting to lift.', 'single_arm_row', 'upper back and lats', 'biceps, rear shoulder, forearm', 'n'),
  'Reverse Fly': _reverse,
  'Rear Delt Fly': _reverse,
  'Shoulder Press': Move('Brace and press straight up.', 'Arching your lower back.', 'shoulder_press', 'front and side shoulder', 'triceps, upper trapezius'),
  'Lateral Raise': Move('Stop at shoulder height.', 'Shrugging or swinging.', 'lateral_raise', 'side shoulder', 'upper trapezius, front shoulder'),
  'Shrugs': Move('Lift shoulders straight up.', 'Rolling the shoulders.', 'shrugs', 'upper trapezius', 'forearm'),
  'Goblet Squat': Move('Knees follow toes.', 'Heels lifting.', 'goblet_squat', 'quadriceps, glutes', 'hamstrings, abs', 'd'),
  'Dumbbell Squat': Move('Chest up, sit between hips.', 'Knees caving in.', 'dumbbell_squat', 'quadriceps, glutes', 'hamstrings, abs', 'd'),
  'Romanian Deadlift': Move('Push hips back, weights close.', 'Rounding your back.', 'romanian_deadlift', 'hamstrings, glutes', 'lower back, forearm', 'd'),
  'Bulgarian Split Squat': Move('Drop straight down.', 'Pushing off the back foot.', 'bulgarian_split_squat', 'quadriceps, glutes', 'hamstrings, calves', 'dn'),
  'Reverse Lunges': Move('Drive through the front heel.', 'Slamming the back knee.', 'reverse_lunges', 'quadriceps, glutes', 'hamstrings, calves', 'dm'),
  'Calf Raises': Move('Pause high, lower fully.', 'Bouncing.', 'calf_raises', 'calves', ''),
  'Plank': Move('Squeeze glutes, brace abs.', 'Hips sagging or piking.', 'plank', 'abs', 'obliques, glutes, front shoulder', 'p'),
  'Lying Leg Raises': Move('Press lower back down.', 'Back arching off the floor.', 'lying_leg_raises', 'abs', 'quadriceps, obliques'),
  'Russian Twists': Move('Rotate your ribs, not just arms.', 'Rounding the spine.', 'russian_twists', 'obliques', 'abs'),
  'Bird Dog': Move('Keep hips level.', 'Reaching too high and arching.', 'bird_dog', 'glutes, lower back', 'abs, rear shoulder', 'm'),
};

// 40 s per side.
const stretches = <Move>[
  Move('Chest: open arms back.', 'Arching your back.', 'stretch1', 'chest', 'front shoulder', 'p'),
  Move('Shoulder: draw arm across chest.', 'Shrugging.', 'stretch2', 'rear shoulder', 'upper back', 'p'),
  Move('Triceps: hand down your back.', 'Pushing your head forward.', 'stretch3', 'triceps', 'upper back', 'p'),
  Move('Hamstring: hinge over front leg.', 'Rounding your back.', 'stretch4', 'hamstrings', 'lower back', 'p'),
  Move('Quad: heel to glute; hold support if needed.', 'Knee drifting out.', 'stretch5', 'quadriceps', '', 'p'),
  Move('Hip flexor: tuck pelvis, shift forward.', 'Arching your back.', 'stretch6', 'front of hip and thigh', 'glutes', 'p'),
  Move('Calf: press back heel down.', 'Back heel lifting.', 'stretch7', 'calves', 'hamstrings', 'p'),
];

int _defaultView(String name) {
  if (name == 'Russian Twists') return 3;
  return const ['Lateral Raise', 'Shoulder Press', 'Shrugs', 'Reverse Fly', 'Rear Delt Fly'].contains(name) ? 0 : 1;
}

// Still preview for cards.
class DollThumb extends StatelessWidget {
  final String name;
  final bool weights;
  const DollThumb(this.name, this.weights, {super.key});
  @override
  Widget build(BuildContext context) {
    final m = moves[name] ?? stretches.first;
    final (count, _) = media[m.slug]!;
    return ColoredBox(color: bg, child: Center(child: Image.asset(frame(m.slug, 3, (.7 * (count - 1)).round()), fit: BoxFit.contain, cacheWidth: 360)));
  }
}

String frame(String slug, int view, int i) => 'assets/anim/$slug/${view}_${i.toString().padLeft(2, '0')}.webp';

class DollView extends StatefulWidget {
  final String name;
  final bool weights;
  const DollView(this.name, this.weights, {super.key});
  @override
  State<DollView> createState() => _DollState();
}

class _DollState extends State<DollView> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  Duration last = Duration.zero;
  double t = 0;
  bool playing = true, slow = false;
  late int view = _defaultView(widget.name);
  String loading = '', ready = '';

  @override
  void initState() {
    super.initState();
    ticker = createTicker((now) {
      final dt = (now - last).inMicroseconds / 1e6;
      last = now;
      // The clock waits until the frames are in memory.
      if (playing && ready == loading) setState(() => t += dt * (slow ? .5 : 1));
    })..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  ImageProvider picture(String slug, int i) => ResizeImage(AssetImage(frame(slug, view, i)), width: 600);

  // Decode every frame of the current view before showing it, so nothing flickers.
  void preload(String slug) {
    final wanted = '$slug/$view';
    if (wanted == loading) return;
    loading = wanted;
    final count = media[slug]!.$1;
    Future.wait([for (var i = 0; i < count; i++) precacheImage(picture(slug, i), context)]).then((_) {
      if (mounted && loading == wanted) setState(() => ready = wanted);
    });
  }

  @override
  Widget build(BuildContext context) {
    final guided = widget.name == 'Stretching';
    final found = moves[widget.name];
    if (!guided && found == null) return const SizedBox();
    final step = (t ~/ 40) % 14;
    final m = guided ? stretches[step ~/ 2] : found!;
    final hold = m.f.contains('p');
    final down = m.f.contains('d');

    // Same saved timing as the voice coach.
    final timing = Timing.parse(store.kv['timing:${widget.name}']);
    final lift = ('Lift', timing.lift.toDouble(), 0.0, 1.0);
    final lower = ('Lower slowly', timing.lower.toDouble(), 1.0, 0.0);
    final phases = hold
        ? [('Hold', guided ? 40.0 : 60.0, 0.0, 1.0)]
        : [
            down ? ('Lower slowly', timing.lower.toDouble(), 0.0, 1.0) : lift,
            ('Hold', timing.hold.toDouble(), 1.0, 1.0),
            down ? ('Lift', timing.lift.toDouble(), 1.0, 0.0) : lower,
            ('Reset', timing.reset.toDouble(), 0.0, 0.0),
          ];
    final cycle = phases.fold(0.0, (a, p) => a + p.$2);
    var local = t % cycle;
    var i = 0;
    while (local >= phases[i].$2) {
      local -= phases[i].$2;
      i++;
    }
    final (label, secs, from, to) = phases[i];
    final rep = t ~/ cycle;
    final swap = guided ? step.isOdd : m.f.contains('m') ? rep.isOdd : m.f.contains('n') && (rep ~/ 3).isOdd;
    final v = hold ? (1 - cos(t * pi / 2.5)) / 2 : from + (to - from) * Curves.easeInOut.transform(local / secs);
    final count = label == 'Lower slowly' ? secs.toInt() - local.floor() : local.floor() + 1;
    final breath = hold ? 'Breathe steadily' : label == 'Lift' ? 'Exhale' : label == 'Lower slowly' ? 'Inhale' : 'Breathe';
    void next() => setState(() { playing = false; t += secs - local + .001; });

    preload(m.slug);
    final (frames, ratio) = media[m.slug]!;
    final at = v.clamp(0.0, 1.0) * (frames - 1);
    final a = at.floor(), b = at.ceil();
    // With few frames, a short dissolve between neighbours; 30 frames need none.
    final mix = frames >= 30 ? (at - a).roundToDouble() : ((at - a - .3) / .4).clamp(0.0, 1.0);
    // Slight breathing, anchored at the feet.
    final chest = 1 + .004 * sin(t * 2 * pi / 4);
    // The other side is shown as a mirror image where that reads naturally.
    final mirror = swap && (guided || view == 0 || view == 2);

    Widget shot(int index, double opacity) => Image(image: picture(m.slug, index), fit: BoxFit.contain, gaplessPlayback: true, opacity: AlwaysStoppedAnimation(opacity));
    Widget legend(Color color, String text) => Row(children: [Icon(Icons.square, size: 14, color: color), const SizedBox(width: 6), Expanded(child: Text(text))]);

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 4, children: [for (final (n, l) in ['Front', 'Side', 'Back', '45°'].indexed) ChoiceChip(label: Text(l), selected: view == n, onSelected: (_) => setState(() => view = n))]),
      AspectRatio(
        aspectRatio: ratio,
        child: ColoredBox(
          color: bg,
          child: ready != loading
              ? const Center(child: CircularProgressIndicator())
              : RepaintBoundary(
                  child: Transform.flip(
                    flipX: mirror,
                    child: Transform.scale(
                      scaleY: chest,
                      alignment: Alignment.bottomCenter,
                      child: Stack(fit: StackFit.expand, children: [shot(a, 1), if (mix > 0) shot(b, mix)]),
                    ),
                  ),
                ),
        ),
      ),
      Text(
        hold ? 'Hold ${local.floor()} s${guided ? ' of 40, ${swap ? 'left' : 'right'} side, ${step + 1}/14' : ''}' : '$label  $count, rep ${rep + 1}. $breath',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: lime),
      ),
      if (hold) Text(breath, textAlign: TextAlign.center),
      if (m.f.contains('m') || m.f.contains('n')) const Text('Train both sides.', textAlign: TextAlign.center),
      Wrap(alignment: WrapAlignment.center, children: [
        IconButton(tooltip: playing ? 'Pause' : 'Play', icon: Icon(playing ? Icons.pause : Icons.play_arrow), onPressed: () => setState(() => playing = !playing)),
        IconButton(tooltip: 'Next phase', icon: const Icon(Icons.skip_next), onPressed: next),
        IconButton(tooltip: 'Replay', icon: const Icon(Icons.replay), onPressed: () => setState(() { t = 0; playing = true; })),
        FilterChip(label: const Text('0.5x'), selected: slow, onSelected: (x) => setState(() => slow = x)),
      ]),
      Text('Form: ${m.cue}'),
      Text('Avoid: ${m.mistake}'),
      const SizedBox(height: 8),
      const Text('Muscles worked', style: TextStyle(fontWeight: FontWeight.w800)),
      legend(red, 'Main: ${m.main}'),
      if (m.helpers.isNotEmpty) legend(const Color(0xFFFF8A80), 'Helpers: ${m.helpers}'),
      const Text('A guide to the movement, not a measure of strain.', style: TextStyle(color: muted, fontSize: 12)),
    ]);
  }
}
