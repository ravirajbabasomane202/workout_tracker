import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'main.dart';
import 'session.dart';
import 'theme.dart';

const muscles = ['Chest', 'Back', 'Shoulders', 'Biceps', 'Triceps', 'Legs', 'Glutes', 'Core'];
const hues = [lime, green, orange, red, Color(0xFF4FC3F7), Color(0xFFB39DDB), Color(0xFFFFD54F), Colors.white];

Widget box(String title, Widget child) => panel(Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      child,
    ])));
Widget empty(String s) => SizedBox(height: 90, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.insights, color: muted), Text(s, textAlign: TextAlign.center, style: const TextStyle(color: muted))]));
Widget grow(Widget Function(double) f) => TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 700), curve: Curves.easeOutCubic, builder: (_, v, __) => f(v));
String num1(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

// Grouped bars or smooth lines. Tap a column for exact values.
class Chart extends StatefulWidget {
  final List<String> labels, names;
  final List<List<double?>> data;
  final bool bars;
  final String unit;
  const Chart(this.labels, this.names, this.data, this.unit, {this.bars = false, super.key});
  @override
  State<Chart> createState() => _ChartState();
}

class _ChartState extends State<Chart> {
  int? pick;
  @override
  Widget build(BuildContext context) {
    final n = widget.labels.length;
    final top = widget.data.expand((s) => s).fold<double>(0, (a, v) => max(a, v ?? 0));
    if (n == 0 || top == 0) return empty('Nothing here yet. Finish a set to start.');
    final i = pick != null && pick! < n ? pick! : n - 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${widget.labels[i]}  ${[for (var s = 0; s < widget.data.length; s++) '${widget.names[s]} ${widget.data[s][i] == null ? '-' : num1(widget.data[s][i]!)}'].join(' · ')} ${widget.unit}', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text('Top of chart: ${num1(top)} ${widget.unit}', style: const TextStyle(color: muted, fontSize: 12)),
      LayoutBuilder(builder: (context, c) {
        final step = max(44.0, c.maxWidth / n);
        return SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: GestureDetector(
          onTapUp: (d) => setState(() => pick = (d.localPosition.dx ~/ step).clamp(0, n - 1)),
          child: grow((v) => CustomPaint(size: Size(step * n, 170), painter: _Plot(widget, top, step, i, v))),
        ));
      }),
      if (widget.data.length > 1) Wrap(spacing: 12, children: [for (var s = 0; s < widget.names.length; s++) Text('${const ['●', '■', '┄', '·'][s]} ${widget.names[s]}', style: TextStyle(color: hues[s]))]),
    ]);
  }
}

void text(Canvas c, String s, Offset center) {
  final p = TextPainter(text: TextSpan(text: s, style: const TextStyle(fontSize: 11, color: muted)), textDirection: TextDirection.ltr)..layout();
  p.paint(c, center - Offset(p.width / 2, p.height / 2));
}

class _Plot extends CustomPainter {
  final Chart w;
  final double top, step, v;
  final int pick;
  _Plot(this.w, this.top, this.step, this.pick, this.v);
  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 20;
    double y(double value) => base - value / top * (base - 8) * v;
    canvas.drawRect(Rect.fromLTWH(pick * step, 0, step, base), Paint()..color = pale);
    for (var i = 0; i < w.labels.length; i++) {
      text(canvas, w.labels[i], Offset((i + .5) * step, base + 11));
    }
    for (var s = 0; s < w.data.length; s++) {
      final paint = Paint()..color = hues[s]..strokeWidth = 3;
      Offset? last;
      for (var i = 0; i < w.data[s].length; i++) {
        final value = w.data[s][i];
        if (value == null) continue;
        if (w.bars) {
          final width = step * .7 / w.data.length;
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(i * step + step * .15 + s * width, y(value), i * step + step * .15 + (s + 1) * width - 2, base), const Radius.circular(5)), paint);
          continue;
        }
        final at = Offset((i + .5) * step, y(value));
        if (last != null) {
          final mid = (last.dx + at.dx) / 2;
          final path = Path()..moveTo(last.dx, last.dy)..cubicTo(mid, last.dy, mid, at.dy, at.dx, at.dy);
          canvas.drawPath(path, Paint()..color = hues[s]..strokeWidth = s >= 2 ? 1.5 : 3..style = PaintingStyle.stroke);
        }
        s == 1 ? canvas.drawRect(Rect.fromCircle(center: at, radius: 4), paint) : canvas.drawCircle(at, s >= 2 ? 2 : 4.5, paint);
        last = at;
      }
    }
  }
  @override
  bool shouldRepaint(_Plot o) => true;
}

class _Donut extends CustomPainter {
  final List<int> values;
  final double v;
  _Donut(this.values, this.v);
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold(0, (a, b) => a + b);
    var at = -pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * pi * v;
      if (sweep > 0) canvas.drawArc((Offset.zero & size).deflate(18), at, max(0, sweep - .03), false, Paint()..color = hues[i]..style = PaintingStyle.stroke..strokeWidth = 34);
      at += sweep;
    }
  }
  @override
  bool shouldRepaint(_Donut o) => true;
}

// Simple front (left) and back (right) body on a 200 x 200 grid.
const _spots = <(String, double, double, double, double)>[
  ('Shoulders', 30, 45, 14, 14), ('Shoulders', 70, 45, 14, 14), ('Chest', 50, 55, 28, 18), ('Biceps', 25, 66, 11, 24), ('Biceps', 75, 66, 11, 24), ('Core', 50, 86, 22, 34), ('Legs', 41, 138, 15, 54), ('Legs', 59, 138, 15, 54),
  ('Shoulders', 130, 45, 14, 14), ('Shoulders', 170, 45, 14, 14), ('Back', 150, 66, 30, 40), ('Triceps', 125, 66, 11, 24), ('Triceps', 175, 66, 11, 24), ('Glutes', 150, 104, 30, 20), ('Legs', 141, 144, 15, 44), ('Legs', 159, 144, 15, 44),
];

class _Body extends CustomPainter {
  final Map<String, int> sets;
  final double v;
  _Body(this.sets, this.v);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200, size.height / 200);
    final top = sets.values.fold(1, max);
    for (final x in [50.0, 150.0]) {
      canvas.drawCircle(Offset(x, 22), 12, Paint()..color = pale);
    }
    for (final (m, x, y, w, h) in _spots) {
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: w, height: h), const Radius.circular(9));
      final k = (sets[m] ?? 0) / top * v;
      canvas.drawRRect(r, Paint()..color = Color.lerp(pale, lime, k)!);
      canvas.drawRRect(r, Paint()..color = muted..style = PaintingStyle.stroke..strokeWidth = .6);
    }
    text(canvas, 'Front', const Offset(50, 188));
    text(canvas, 'Back', const Offset(150, 188));
  }
  @override
  bool shouldRepaint(_Body o) => true;
}

class ProgressView extends StatefulWidget {
  const ProgressView({super.key});
  @override
  State<ProgressView> createState() => _ProgressState();
}

class _ProgressState extends State<ProgressView> {
  int range = 7;
  String? exercise, note;

  String short(String d) => '${int.parse(d.substring(8))}/${int.parse(d.substring(5, 7))}';

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: content()));

  List<Widget> content() {
    final all = store.sets.where((r) => (r['n'] as int) > 0).toList();
    final first = all.isEmpty ? today : DateTime.parse(all.first['date'] as String);
    final days = range > 0 ? range : DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(first.year, first.month, first.day)).inDays + 1;
    final dates = [for (var i = days - 1; i >= 0; i--) shift(today, -i)];
    final rows = all.where((r) => (r['date'] as String).compareTo(key(dates.first)) >= 0).toList();
    final ex = {for (final d in plan) for (final e in d) e.name: e};

    final perDay = <String, int>{};
    final perMuscle = <String, int>{};
    final best = <String, (double, int)>{};
    for (final r in rows) {
      final name = r['ex'] as String, kg = r['kg'] as double, reps = r['reps'] as int;
      perDay[r['date'] as String] = (perDay[r['date']] ?? 0) + 1;
      final m = ex[name]?.muscle;
      if (m != null) perMuscle[m] = (perMuscle[m] ?? 0) + 1;
      final b = best[name];
      if (b == null || kg > b.$1 || (kg == b.$1 && reps > b.$2)) best[name] = (kg, reps);
    }

    final mon = shift(today, 1 - today.weekday);
    final weekSets = all.where((r) => (r['date'] as String).compareTo(key(mon)) >= 0).length;
    final planned = plan.expand((d) => d).fold<int>(0, (a, e) => a + e.sets);
    final workouts = [for (var i = 0; i < 6; i++) shift(mon, i)].where(store.complete).length;
    final (streak, longest) = store.streaks();
    Widget ring(String label, int a, int b) => Expanded(child: Column(children: [
          SizedBox(width: 78, height: 78, child: Stack(fit: StackFit.expand, children: [
            grow((v) => CircularProgressIndicator(strokeWidth: 8, value: b == 0 ? 0 : (a / b).clamp(0.0, 1.0) * v)),
            Center(child: FittedBox(child: Padding(padding: const EdgeInsets.all(10), child: Text('$a/$b', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))))),
          ])),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(color: muted)),
        ]));

    // Reps per week, against the same length of time before it.
    final weeks = (days / 7).ceil();
    final now = List<double?>.filled(weeks, 0), before = List<double?>.filled(weeks, 0);
    for (final r in all) {
      final d = DateTime.parse(r['date'] as String);
      final ago = DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
      final list = ago < days ? now : ago < days * 2 ? before : null;
      if (list == null) continue;
      final w = weeks - 1 - (ago % days) ~/ 7;
      list[w] = list[w]! + (r['reps'] as int);
    }

    final names = best.keys.toList()..sort();
    final name = names.contains(exercise) ? exercise : names.firstOrNull;
    final kgByDay = <String, double>{};
    for (final r in rows.where((r) => r['ex'] == name)) {
      kgByDay[r['date'] as String] = max(kgByDay[r['date']] ?? 0, r['kg'] as double);
    }
    final weights = store.kv.keys.where((k) => k.startsWith('bw:') && k.substring(3).compareTo(key(dates.first)) >= 0).toList()..sort();
    final tempo = store.kv.keys.where((k) => k.startsWith('sum:') && k.contains(':Biceps Curl:') && k.split(':')[1].compareTo(key(dates.first)) >= 0).toList()..sort();
    final target = Timing.parse(store.kv['timing:Biceps Curl']);
    List<double?> part(int i) => [for (final k in tempo) double.tryParse(store.kv[k]!.split(',')[i])];
    final shares = [for (final m in muscles) perMuscle[m] ?? 0];
    final total = shares.fold(0, (a, b) => a + b);
    final records = best.entries.toList()..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final heaviest = records.isEmpty ? 0.0 : records.first.value.$1;

    // Heatmap starts on a Monday.
    final start = shift(dates.first, 1 - dates.first.weekday);
    final cells = <DateTime>[for (var d = start; !d.isAfter(today); d = shift(d, 1)) d];
    (String, String, Color) status(DateTime d) {
      if (store.complete(d)) return ('✓', 'completed', green);
      if (all.any((r) => r['date'] == key(d))) return ('◐', 'partly done', orange);
      if (d.weekday == 7) return ('–', 'rest', pale);
      if (d.isBefore(today) && all.isNotEmpty && !d.isBefore(first)) return ('×', 'missed', const Color(0xFF7A2A22));
      return ('', 'no record', surface);
    }

    return [
      Wrap(spacing: 8, children: [for (final (v, l) in [(7, '7 days'), (30, '30 days'), (90, '3 months'), (0, 'All')]) ChoiceChip(label: Text(l), selected: range == v, onSelected: (_) => setState(() => range = v))]),
      box('This week', Row(children: [ring('Workouts', workouts, 6), ring('Sets', weekSets, planned), ring('Streak, days', streak, longest)])),
      box('Sets per day', Chart([for (final d in dates) short(key(d))], const ['Sets'], [[for (final d in dates) (perDay[key(d)] ?? 0).toDouble()]], 'sets', bars: true)),
      box('Sets by muscle', total == 0 ? empty('No sets in this period.') : Column(children: [
        GestureDetector(
          onTapUp: (d) {
            var turn = (atan2(d.localPosition.dy - 90, d.localPosition.dx - 90) + pi / 2) % (2 * pi) / (2 * pi) * total;
            var i = 0;
            while (i < 7 && turn >= shares[i]) { turn -= shares[i]; i++; }
            setState(() => note = '${muscles[i]}: ${shares[i]} sets');
          },
          child: grow((v) => CustomPaint(size: const Size(180, 180), painter: _Donut(shares, v))),
        ),
        if (note != null) Text(note!, style: const TextStyle(fontWeight: FontWeight.w700)),
        Wrap(spacing: 12, children: [for (var i = 0; i < 8; i++) if (shares[i] > 0) Text('● ${muscles[i]} ${(shares[i] * 100 / total).round()}%', style: TextStyle(color: hues[i]))]),
      ])),
      box('Best weight (kg)', name == null ? empty('Log a set to see your weights.') : Column(children: [
        DropdownButton<String>(isExpanded: true, value: name, items: [for (final n in names) DropdownMenuItem(value: n, child: Text(n))], onChanged: (v) => setState(() => exercise = v)),
        Chart([for (final d in kgByDay.keys) short(d)], const ['Best'], [kgByDay.values.toList()], 'kg'),
      ])),
      box('Reps per week', Chart([for (var i = 0; i < weeks; i++) 'W${i + 1}'], [ 'Now', if (range > 0) 'Before'], [now, if (range > 0) before], 'reps', bars: true)),
      box('Calendar', Column(children: [
        GridView.count(crossAxisCount: 7, shrinkWrap: true, padding: EdgeInsets.zero, physics: const NeverScrollableScrollPhysics(), children: [
          for (final n in dayNames) Center(child: Text(n.substring(0, 2), style: const TextStyle(color: muted))),
          for (final d in cells) Semantics(label: '${key(d)} ${status(d).$2}', button: true, child: InkWell(onTap: () => openDay(context, d), child: Container(margin: const EdgeInsets.all(2), alignment: Alignment.center, decoration: BoxDecoration(color: status(d).$3, borderRadius: BorderRadius.circular(8)), child: FittedBox(child: Text('${d.day} ${status(d).$1}'))))),
        ]),
        const Text('✓ done  ◐ partly  × missed  – rest', style: TextStyle(color: muted)),
      ])),
      box('Muscles trained (sets)', Column(children: [
        AspectRatio(aspectRatio: 1, child: grow((v) => CustomPaint(painter: _Body(perMuscle, v)))),
        Wrap(spacing: 8, children: [for (final m in muscles) Chip(label: Text('$m ${perMuscle[m] ?? 0}'))]),
      ])),
      box('Body weight (kg)', Column(children: [
        Chart([for (final k in weights) short(k.substring(3))], const ['Weight'], [[for (final k in weights) double.tryParse(store.kv[k]!)]], 'kg'),
        OutlinedButton.icon(icon: const Icon(Icons.add), label: const Text('Add weight'), onPressed: () => ask(context, 'Weight today (kg)', 'bw:${key(today)}')),
      ])),
      box('Curl tempo (seconds per set)', Chart([for (final k in tempo) short(k.split(':')[1])], const ['Lift', 'Lower', 'Lift target', 'Lower target'], [part(0), part(1), [for (final _ in tempo) target.lift.toDouble()], [for (final _ in tempo) target.lower.toDouble()]], 's')),
      box('Personal records', records.isEmpty ? empty('Your records will appear here.') : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final e in records) ...[
          Text('${e.key}: ${num1(e.value.$1)} kg × ${e.value.$2}'),
          Padding(padding: const EdgeInsets.only(bottom: 10, top: 4), child: grow((v) => LinearProgressIndicator(minHeight: 10, borderRadius: BorderRadius.circular(5), value: heaviest == 0 ? 0 : e.value.$1 / heaviest * v))),
        ],
      ])),
    ];
  }
}

// ---------- Daily reminder, Monday to Saturday ----------
final notifications = FlutterLocalNotificationsPlugin();

Future<void> initReminders() async {
  tzdata.initializeTimeZones();
  await notifications.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
}

Future<void> setReminder(TimeOfDay? time) async {
  await notifications.cancelAll();
  if (time != null) {
    final android = notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (await android?.requestNotificationsPermission() == false) throw Exception('denied');
    final now = DateTime.now();
    for (var weekday = 1; weekday <= 6; weekday++) {
      var at = DateTime(now.year, now.month, now.day + (weekday - now.weekday) % 7, time.hour, time.minute);
      if (!at.isAfter(now)) at = DateTime(at.year, at.month, at.day + 7, time.hour, time.minute);
      // Scheduled as a UTC instant: correct where clocks never change, such as India.
      await notifications.zonedSchedule(weekday, 'Workout time', titles[weekday - 1], tz.TZDateTime.from(at, tz.UTC),
          const NotificationDetails(android: AndroidNotificationDetails('workout', 'Workout reminders', importance: Importance.high, priority: Priority.high)),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime);
    }
  }
  await store.put('remind', time == null ? '' : '${time.hour}:${time.minute}');
}

Widget reminderTile(BuildContext c) {
  final saved = (store.kv['remind'] ?? '').split(':');
  final time = saved.length == 2 ? TimeOfDay(hour: int.parse(saved[0]), minute: int.parse(saved[1])) : null;
  Future<void> apply(TimeOfDay? t) async {
    try {
      await setReminder(t);
    } catch (_) {
      messenger.currentState?.showSnackBar(const SnackBar(content: Text('Could not set the reminder. Allow notifications in Settings.')));
    }
  }
  return panel(ListTile(
    leading: const Icon(Icons.notifications, color: blue),
    title: const Text('Workout reminder'),
    subtitle: Text(time == null ? 'Off. Tap to choose a time' : '${time.format(c)}, Monday to Saturday'),
    trailing: time == null ? null : IconButton(tooltip: 'Turn off', icon: const Icon(Icons.close), onPressed: () => apply(null)),
    onTap: () async {
      final t = await showTimePicker(context: c, initialTime: time ?? const TimeOfDay(hour: 7, minute: 0));
      if (t != null) await apply(t);
    },
  ));
}
