import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'anatomy.dart';
import 'main.dart';
import 'session.dart';
import 'theme.dart';

class AnatomyPainter extends CustomPainter {
  final double p;
  final int view;
  AnatomyPainter(this.p, this.view);
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.height / 320;
    canvas.translate((size.width - 240 * k) / 2, 0);
    canvas.scale(k);
    final edge = Paint()..color = const Color(0x33200F08)..style = PaintingStyle.stroke..strokeWidth = .5;
    for (final s in curlFigure(p, view)) {
      final path = Path()..addPolygon([for (final (x, y) in s.pts) Offset(x, y)], true);
      final c = Color(s.color);
      final fill = Paint()..shader = ui.Gradient.linear(Offset(s.lit.$1, s.lit.$2), Offset(s.dim.$1, s.dim.$2),
          [c, Color(mix(s.color, 0xFFFFFFFF, .22)), c, Color(mix(s.color, 0xFF000000, .3))], [0, .3, .65, 1]);
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
    }
  }
  @override
  bool shouldRepaint(AnatomyPainter o) => o.p != p || o.view != view;
}

class CurlView extends StatefulWidget {
  const CurlView({super.key});
  @override
  State<CurlView> createState() => _CurlState();
}

class _CurlState extends State<CurlView> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  Duration last = Duration.zero;
  double t = 0;
  bool playing = true, slow = false;
  int view = 1;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((now) {
      final dt = (now - last).inMicroseconds / 1e6;
      last = now;
      if (playing) setState(() => t += dt * (slow ? .5 : 1));
    })..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Same saved timing as the voice coach.
    final timing = Timing.parse(store.kv['timing:Biceps Curl']);
    final phases = [Phase.lift, Phase.hold, Phase.lower, Phase.reset];
    var x = t % phases.fold<int>(0, (a, ph) => a + timing.of(ph));
    var i = 0;
    while (x >= timing.of(phases[i])) {
      x -= timing.of(phases[i]);
      i++;
    }
    final phase = phases[i];
    final count = phase == Phase.lower ? timing.lower - x.floor() : x.floor() + 1;
    final p = Curves.easeInOut.transform(timing.pace(t).clamp(0.0, 1.0));
    Widget key(int color, String label) => Row(children: [Icon(Icons.square, size: 14, color: Color(color)), const SizedBox(width: 6), Expanded(child: Text(label))]);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 4, children: [for (final (n, l) in views.indexed) ChoiceChip(label: Text(l), selected: view == n, onSelected: (_) => setState(() => view = n))]),
      AspectRatio(aspectRatio: .85, child: ColoredBox(color: const Color(0xFF14240F), child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: AnatomyPainter(p, view))))),
      Text('${words[phase]}  $count', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: lime)),
      Wrap(alignment: WrapAlignment.center, children: [
        IconButton(tooltip: playing ? 'Pause' : 'Play', icon: Icon(playing ? Icons.pause : Icons.play_arrow), onPressed: () => setState(() => playing = !playing)),
        IconButton(tooltip: 'Replay', icon: const Icon(Icons.replay), onPressed: () => setState(() { t = 0; playing = true; })),
        FilterChip(label: const Text('0.5x'), selected: slow, onSelected: (v) => setState(() => slow = v)),
      ]),
      const Text('Muscles worked', style: TextStyle(fontWeight: FontWeight.w800)),
      key(mainRed, 'Main: biceps brachii'),
      key(helpRed, 'Helpers: brachialis, forearm (brachioradialis), front shoulder'),
      const Text('A guide to the movement, not a measure of strain.', style: TextStyle(color: muted, fontSize: 12)),
    ]);
  }
}
