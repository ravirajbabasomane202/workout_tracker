import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'doll.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'theme.dart';
import 'coach.dart';
import 'progress.dart';
import 'home.dart';

// ---------- Plan ----------
class Ex {
  final String name, muscle, reps, cue;
  final int sets;
  final double kg;
  const Ex(this.name, this.muscle, this.sets, this.reps, this.cue, [this.kg = 10]);
}

const press = 'Elbows about 45° from the body; press up without bouncing off the floor.';
const row = 'Hinge at the hips, flat back, pull elbows toward your hips.';
const rdl = 'Soft knees, push hips back, keep the weights close and back flat.';
const curl = 'Keep elbows by your sides and lower slowly.';
const push = 'Body in a straight line, chest toward the floor.';
const floor = Ex('Dumbbell Floor Press', 'Chest', 4, '8-12', press);
const hammer = Ex('Hammer Curl', 'Biceps', 3, '10-12', curl);

const titles = ['Chest + Triceps', 'Back + Biceps', 'Legs + Glutes', 'Core + Active Recovery', 'Shoulders + Upper Body', 'Full Body Strength', 'Complete Rest'];
const dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const plan = <List<Ex>>[
  [floor, Ex('Dumbbell Squeeze Press', 'Chest', 3, '10-12', 'Press the dumbbells together throughout.'), Ex('Dumbbell Floor Fly', 'Chest', 3, '10-12', 'Slight elbow bend; open slowly until arms touch the floor.'), Ex('Overhead Triceps Extension', 'Triceps', 3, '10-12', 'Elbows point up; lower behind the head with control.'), Ex('Triceps Kickback', 'Triceps', 2, '12-15', 'Upper arm still; straighten the elbow fully.')],
  [Ex('Bent-Over Dumbbell Row', 'Back', 4, '8-12', row), Ex('Single-Arm Row', 'Back', 3, '10 each', row), Ex('Reverse Fly', 'Back', 3, '12', 'Hinge forward and open arms wide; no swinging.'), Ex('Biceps Curl', 'Biceps', 3, '8-12', curl), hammer],
  [Ex('Goblet Squat', 'Legs', 4, '10-12', 'Hold one weight at the chest; knees follow toes.'), Ex('Romanian Deadlift', 'Glutes', 4, '10', rdl), Ex('Bulgarian Split Squat', 'Legs', 3, '8 each leg', 'Rear foot raised; drop straight down.'), Ex('Reverse Lunges', 'Glutes', 2, '10 each leg', 'Step back, lower softly, drive through the front foot.'), Ex('Calf Raises', 'Legs', 3, '15-20', 'Pause at the top, lower fully.')],
  [Ex('Plank', 'Core', 3, '40-60 sec', 'Brace abs and glutes; do not let hips sag.', 0), Ex('Lying Leg Raises', 'Core', 3, '12', 'Lower back stays pressed down.', 0), Ex('Russian Twists', 'Core', 3, '20', 'Rotate from the torso, not just the arms.', 0), Ex('Bird Dog', 'Core', 3, '10 each side', 'Extend opposite arm and leg; hips level.', 0), Ex('Stretching', 'Cardio and recovery', 1, '10 min', 'Gentle holds with steady breathing.', 0)],
  [Ex('Shoulder Press', 'Shoulders', 4, '8-10', 'Brace and press overhead without arching.'), Ex('Lateral Raise', 'Shoulders', 3, '12-15', 'Raise to shoulder height, elbows soft.'), Ex('Rear Delt Fly', 'Shoulders', 3, '12', 'Hinge and lead with the elbows.'), Ex('Shrugs', 'Back', 3, '12-15', 'Lift shoulders straight up; no rolling.'), Ex('Push-ups', 'Chest', 2, '10-15', push, 0)],
  [Ex('Dumbbell Squat', 'Legs', 3, '12', 'Chest up, sit between the hips.'), Ex('Floor Press', 'Chest', 3, '10', press), Ex('Bent-Over Row', 'Back', 3, '10', row), Ex('Romanian Deadlift', 'Glutes', 3, '12', rdl), Ex('Hammer Curl', 'Biceps', 2, '12', curl), Ex('Push-ups', 'Chest', 2, '10-15', push, 0)],
  [],
];

// ---------- Data ----------
String key(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime get today { final n = DateTime.now(); return DateTime(n.year, n.month, n.day); }
DateTime shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

class Store extends ChangeNotifier {
  late Database db;
  List<Map<String, Object?>> sets = [];
  Map<String, String> kv = {};

  Future<void> open() async {
    db = await openDatabase(p.join(await getDatabasesPath(), 'workout.db'), version: 1, onCreate: (d, _) async {
      await d.execute('CREATE TABLE sets(date TEXT, ex TEXT, n INTEGER, reps INTEGER, kg REAL, at TEXT, PRIMARY KEY(date,ex,n))');
      await d.execute('CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT)');
    });
    await load();
  }

  Future<void> load() async {
    sets = await db.query('sets', orderBy: 'date, at');
    kv = {for (final r in await db.query('kv')) r['k'] as String: r['v'] as String};
    notifyListeners();
  }

  Future<void> put(String k, String v) async {
    await db.insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    await load();
  }

  // n = 0 marks a skipped exercise
  Future<void> save(DateTime d, String ex, int n, int reps, double kg) async {
    // A record: more weight than ever, or more reps at this weight or heavier.
    final old = sets.where((r) => r['ex'] == ex && (r['n'] as int) > 0 && !(r['date'] == key(d) && r['n'] == n)).toList();
    final heavier = old.isNotEmpty && old.every((r) => kg > (r['kg'] as double));
    final same = old.where((r) => (r['kg'] as double) >= kg);
    final more = same.isNotEmpty && same.every((r) => reps > (r['reps'] as int));
    await db.insert('sets', {'date': key(d), 'ex': ex, 'n': n, 'reps': reps, 'kg': kg, 'at': DateTime.now().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.replace);
    await load();
    if (n > 0 && (heavier || more)) {
      messenger.currentState?.showSnackBar(SnackBar(backgroundColor: navy, content: Text('New personal best: $ex, $kg kg × $reps')));
    }
  }

  Future<void> remove(DateTime d, String ex, int n) async {
    await db.delete('sets', where: 'date=? AND ex=? AND n=?', whereArgs: [key(d), ex, n]);
    await load();
  }

  Future<void> reset() async { await db.delete('sets'); await load(); }

  Map<String, Object?>? find(DateTime d, String ex, int n) {
    for (final r in sets) {
      if (r['date'] == key(d) && r['ex'] == ex && r['n'] == n) return r;
    }
    return null;
  }

  int count(DateTime d, Ex e) => sets.where((r) => r['date'] == key(d) && r['ex'] == e.name && (r['n'] as int) > 0).length;
  bool done(DateTime d, Ex e) => count(d, e) >= e.sets;
  List<Ex> day(DateTime d) => plan[d.weekday - 1];
  int doneEx(DateTime d) => day(d).where((e) => done(d, e)).length;
  bool complete(DateTime d) => day(d).isNotEmpty && doneEx(d) > 0 && day(d).every((e) => done(d, e) || find(d, e.name, 0) != null);

  double weekProgress() {
    final mon = shift(today, 1 - today.weekday);
    var got = 0, all = 0;
    for (var i = 0; i < 6; i++) {
      for (final e in plan[i]) { all += e.sets; got += count(shift(mon, i), e); }
    }
    return got / all;
  }

  // Consecutive completed training days; Sundays don't break the streak.
  (int, int) streaks() {
    if (sets.isEmpty) return (0, 0);
    var run = 0, best = 0;
    for (var d = DateTime.parse(sets.first['date'] as String); !d.isAfter(today); d = shift(d, 1)) {
      if (complete(d)) { run++; if (run > best) best = run; }
      else if (d.weekday != 7 && d != today) { run = 0; }
    }
    return (run, best);
  }
}

final store = Store();
final messenger = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.open();
  try {
    await initReminders();
  } catch (_) {} // the app still opens without reminders
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    scaffoldMessengerKey: messenger,
    home: const Shell(),
  ));
}

// ---------- Screens ----------
void openDay(BuildContext c, DateTime d) => Navigator.push(c, MaterialPageRoute(builder: (_) => DayScreen(d)));
Widget card(String title, String sub, {Widget? trail, VoidCallback? tap}) => panel(ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(sub, style: const TextStyle(color: muted)), trailing: trail, onTap: tap));
Widget head(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text(s, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink)));

Future<void> ask(BuildContext c, String label, String k) async {
  final t = TextEditingController(text: store.kv[k]);
  final v = await showDialog<String>(context: c, builder: (c) => AlertDialog(
    title: Text(label),
    content: TextField(controller: t, keyboardType: TextInputType.number, autofocus: true),
    actions: [TextButton(onPressed: () => Navigator.pop(c, t.text), child: const Text('Save'))],
  ));
  if (v == null) return;
  final n = double.tryParse(v);
  if (n != null && n >= 0 && n <= 500) {
    await store.put(k, v);
  } else if (c.mounted) {
    ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('Enter a number from 0 to 500')));
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 1;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) {
    return glow(Scaffold(
      backgroundColor: Colors.transparent,
      appBar: tab == 1 ? null : AppBar(title: Text(tab == 0 ? 'Workout' : 'Progress')),
      // Progress is built only when open, so its charts animate each time.
      body: SafeArea(child: switch (tab) { 0 => ListView(padding: const EdgeInsets.all(16), children: workouts(context)), 1 => const HomeView(), _ => const ProgressView() }),
      bottomNavigationBar: NavBar(tab, (i) => setState(() => tab = i)),
    ));
  });

  List<Widget> week(BuildContext c) {
    final mon = shift(today, 1 - today.weekday);
    return [for (var i = 0; i < 7; i++) () {
      final d = shift(mon, i);
      final status = i == 6 ? 'Rest day' : store.complete(d) ? 'Completed' : d.isBefore(today) ? 'Missed, tap to log' : 'Pending';
      final list = plan[i], ok = store.complete(d), missed = d.isBefore(today) && !ok && i != 6;
      return panel(color: d == today ? pale : surface, ListTile(
        leading: Icon(i == 6 ? Icons.hotel : ok ? Icons.check_circle : missed ? Icons.error_outline : Icons.fitness_center, color: ok ? green : missed ? Colors.orange : blue),
        title: Text(titles[i], style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(i == 6 ? '${dayNames[i]}: $status' : '${dayNames[i]}: ${list.length} exercises, $status\n${list.map((e) => e.muscle).toSet().join(', ')}'),
          if (list.isNotEmpty) LinearProgressIndicator(value: store.doneEx(d) / list.length, color: ok ? green : blue),
        ]),
        onTap: () => openDay(c, d),
      ));
    }()];
  }

  List<Widget> workouts(BuildContext c) => [
    OutlinedButton.icon(icon: const Icon(Icons.calendar_month), label: const Text('Open any date'), onPressed: () async {
      final d = await showDatePicker(context: c, initialDate: today, firstDate: DateTime(2025), lastDate: today);
      if (d != null && c.mounted) openDay(c, d);
    }),
    ...week(c),
    head('Exercise library'),
    ...library(c),
  ];

  List<Widget> library(BuildContext c) {
    final all = {for (final d in plan) for (final e in d) e.name: e}.values;
    return [for (final m in ['Chest', 'Back', 'Shoulders', 'Biceps', 'Triceps', 'Legs', 'Glutes', 'Core', 'Cardio and recovery']) ...[
      head(m),
      for (final e in all.where((e) => e.muscle == m)) card(e.name, '${e.sets} × ${e.reps}, ${e.kg > 0 ? 'dumbbells' : 'bodyweight'}\n${e.cue}', trail: const Icon(Icons.play_circle, color: blue), tap: () => showDialog(context: c, builder: (_) => AlertDialog(title: Text(e.name), content: SizedBox(width: 320, child: SingleChildScrollView(child: DollView(e.name, e.kg > 0)))))),
    ]];
  }
}

class DayScreen extends StatefulWidget {
  final DateTime date;
  const DayScreen(this.date, {super.key});
  @override
  State<DayScreen> createState() => _DayState();
}

class _DayState extends State<DayScreen> {
  Timer? timer;
  final voice = FlutterTts();
  String upNext = 'Next set';
  int coached = 0;
  DateTime? end; // wall-clock end, so backgrounding doesn't stall the timer
  int get rest => int.tryParse(store.kv['rest'] ?? '') ?? 90;
  int get left => end == null ? 0 : (end!.difference(DateTime.now()).inMilliseconds / 1000).ceil();

  void start() {
    timer?.cancel();
    end = DateTime.now().add(Duration(seconds: rest));
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (left <= 0) { t.cancel(); end = null; HapticFeedback.vibrate(); }
      if (left == 10) voice.speak('10 seconds, get ready');
      if (mounted) setState(() {});
    });
    setState(() {});
  }

  @override
  void dispose() { timer?.cancel(); super.dispose(); }

  String previous(Ex e) {
    final old = store.sets.where((r) => r['ex'] == e.name && (r['n'] as int) > 0 && (r['date'] as String).compareTo(key(widget.date)) < 0).toList();
    if (old.isEmpty) return 'No previous record';
    final last = old.where((r) => r['date'] == old.last['date']).toList()..sort((a, b) => (a['n'] as int).compareTo(b['n'] as int));
    return 'Last (${old.last['date']}): ${last.map((r) => '${r['reps']}@${r['kg']}kg').join(', ')}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) {
    final d = widget.date, list = store.day(d), future = d.isAfter(today);
    return Scaffold(
      appBar: AppBar(title: Text(titles[d.weekday - 1])),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        if (list.isEmpty) card('Rest day', 'No heavy workout. Optional walking, and sleep 7-9 hours.'),
        if (future) const Text('Upcoming: you can log this on the day.'),
        if (list.isNotEmpty) () {
          final total = list.fold<int>(0, (a, e) => a + e.sets), got = list.fold<int>(0, (a, e) => a + store.count(d, e));
          final v = (got / total).clamp(0.0, 1.0);
          return panel(Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${key(d)}: $got of $total sets (${(v * 100).round()}%)', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: v, minHeight: 8),
          ])));
        }(),
        for (final e in list) panel(ExpansionTile(
          key: PageStorageKey(e.name),
          leading: Icon(store.done(d, e) ? Icons.check_circle : Icons.fitness_center, color: store.done(d, e) ? green : blue),
          title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${e.muscle}, ${e.sets} × ${e.reps}. ${store.done(d, e) ? 'Completed' : store.find(d, e.name, 0) != null ? 'Skipped' : '${store.count(d, e)}/${e.sets} sets'}'),
          childrenPadding: const EdgeInsets.all(12),
          // Own bucket, so text fields don't read the tile's open/closed flag as a scroll offset.
          children: [PageStorage(bucket: PageStorageBucket(), child: Column(children: [
            Container(decoration: BoxDecoration(color: pale, borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.all(8), child: DollView(e.name, e.kg > 0)),
            Text('${e.cue}\n${previous(e)}'),
            if (!future) ...[
              if (!store.done(d, e)) FilledButton.icon(icon: const Icon(Icons.videocam), label: const Text('Start with camera'), onPressed: () async {
                var n = 1;
                while (store.find(d, e.name, n) != null) { n++; }
                timer?.cancel();
                end = null;
                final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CoachScreen(e, d, n)));
                if (saved == true && mounted) { coached++; start(); upNext = n < e.sets ? '${e.name}, set ${n + 1}' : 'Next exercise'; Future.delayed(const Duration(seconds: 3), () { if (mounted && left > 10) voice.speak('Rest. Next: $upNext'); }); }
              }),
              for (var n = 1; n <= e.sets; n++) SetRow(key: ValueKey('${e.name}$n-$coached'), d, e, n, start),
              TextButton(
                onPressed: () => store.find(d, e.name, 0) == null ? store.save(d, e.name, 0, 0, 0) : store.remove(d, e.name, 0),
                child: Text(store.find(d, e.name, 0) == null ? 'Skip exercise' : 'Undo skip')),
            ],
          ]))],
        )),
      ]),
      bottomNavigationBar: SafeArea(child: Container(color: surface, padding: const EdgeInsets.all(12), child: Row(children: [
        SizedBox(width: 72, height: 72, child: Stack(fit: StackFit.expand, children: [
          CircularProgressIndicator(strokeWidth: 7, value: left > 0 ? (left / rest).clamp(0.0, 1.0) : 1),
          Center(child: Text('${left > 0 ? left : rest}s', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
        ])),
        const Spacer(),
        PopupMenuButton<int>(icon: const Icon(Icons.tune), onSelected: (v) async {
          if (v == 0) { await ask(context, 'Rest seconds', 'rest'); } else { await store.put('rest', '$v'); }
        }, itemBuilder: (_) => [for (final v in [60, 90, 120, 180]) PopupMenuItem(value: v, child: Text('$v s')), const PopupMenuItem(value: 0, child: Text('Custom'))]),
        FilledButton(onPressed: left > 0 ? () => setState(() { timer?.cancel(); end = null; }) : start, child: Text(left > 0 ? 'Stop' : 'Start rest')),
      ]))),
    );
  });
}

class SetRow extends StatefulWidget {
  final DateTime d;
  final Ex e;
  final int n;
  final VoidCallback onDone;
  const SetRow(this.d, this.e, this.n, this.onDone, {super.key});
  @override
  State<SetRow> createState() => _SetState();
}

class _SetState extends State<SetRow> {
  late final saved = store.find(widget.d, widget.e.name, widget.n);
  late final reps = TextEditingController(text: '${saved?['reps'] ?? ''}');
  late final kg = TextEditingController(text: '${saved?['kg'] ?? widget.e.kg}');

  @override
  void dispose() { reps.dispose(); kg.dispose(); super.dispose(); }

  Widget field(TextEditingController c, String label, bool on) => Expanded(child: Padding(padding: const EdgeInsets.all(4), child: TextField(controller: c, enabled: on, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()))));

  @override
  Widget build(BuildContext context) {
    final ok = store.find(widget.d, widget.e.name, widget.n) != null;
    final unit = widget.e.reps.contains('sec') ? 'Seconds' : widget.e.reps.contains('min') ? 'Minutes' : 'Reps';
    return Row(children: [
      CircleAvatar(radius: 14, backgroundColor: ok ? green : pale, foregroundColor: ok ? Colors.black : blue, child: ok ? const Icon(Icons.check, size: 16) : Text('${widget.n}')),
      field(reps, unit, !ok),
      field(kg, 'kg', !ok),
      IconButton.filled(iconSize: 28, tooltip: ok ? 'Reset set' : 'Complete set', icon: Icon(ok ? Icons.refresh : Icons.check), onPressed: () async {
        if (ok) { await store.remove(widget.d, widget.e.name, widget.n); return; }
        final r = int.tryParse(reps.text), w = double.tryParse(kg.text);
        if (r == null || r < 1 || r > 1000 || w == null || w < 0 || w > 100) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter reps (1-1000) and weight (0-100 kg)')));
          return;
        }
        await store.save(widget.d, widget.e.name, widget.n, r, w);
        widget.onDone();
      }),
    ]);
  }
}
