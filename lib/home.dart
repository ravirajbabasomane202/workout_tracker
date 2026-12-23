import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'doll.dart';
import 'main.dart';
import 'progress.dart';
import 'theme.dart';

class HomeView extends StatefulWidget {
  const HomeView({super.key});
  @override
  State<HomeView> createState() => _HomeState();
}

class _HomeState extends State<HomeView> {
  static const groups = ['Chest', 'Back', 'Legs', 'Core', 'Shoulders', 'Full body'];
  String group = 'Chest';

  String minutes(Ex e) {
    final n = int.parse(RegExp(r'\d+').allMatches(e.reps).last[0]!);
    final work = e.reps.contains('min') ? n * 60 : e.reps.contains('sec') ? n : n * 7;
    final rest = int.tryParse(store.kv['rest'] ?? '') ?? 90;
    return '~${((e.sets * work + (e.sets - 1) * rest) / 60).ceil()} min';
  }

  Future<void> rename() async {
    final t = TextEditingController(text: store.kv['name']);
    final v = await showDialog<String>(context: context, builder: (c) => AlertDialog(
      title: const Text('Your name'),
      content: TextField(controller: t, autofocus: true, maxLength: 20),
      actions: [TextButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Save'))],
    ));
    if (v != null) await store.put('name', v);
  }

  Widget round(IconData icon, String tip, VoidCallback tap) => IconButton.filled(
      tooltip: tip, onPressed: tap, icon: Icon(icon), style: IconButton.styleFrom(backgroundColor: surface, foregroundColor: ink, minimumSize: const Size(52, 52)));

  Future<void> reset() async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Delete all workout history?'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
    if (ok == true) await store.reset();
  }

  void settings() => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: ListenableBuilder(listenable: store, builder: (c, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    reminderTile(c),
    const SizedBox(height: 8),
    Text('Rest time: ${store.kv['rest'] ?? '90'} s'),
    Wrap(spacing: 8, children: [
      for (final v in [60, 90, 120, 180]) ChoiceChip(label: Text('$v s'), selected: (store.kv['rest'] ?? '90') == '$v', onSelected: (_) => store.put('rest', '$v')),
      ActionChip(label: const Text('Custom'), onPressed: () => ask(c, 'Rest seconds', 'rest')),
    ]),
    const SizedBox(height: 12),
    OutlinedButton(onPressed: () async {
      final csv = ['date,exercise,set,reps,kg,completed_at', for (final r in store.sets) '${r['date']},${r['ex']},${r['n']},${r['reps']},${r['kg']},${r['at']}'].join('\n');
      await Clipboard.setData(ClipboardData(text: csv));
      if (c.mounted) Navigator.pop(c);
      messenger.currentState?.showSnackBar(const SnackBar(backgroundColor: pale, content: Text('CSV copied')));
    }, child: const Text('Copy history as CSV')),
    TextButton(onPressed: reset, child: const Text('Reset workout progress', style: TextStyle(color: red))),
  ])))));

  Widget title(String s) => Padding(padding: const EdgeInsets.fromLTRB(0, 24, 0, 12), child: Text(s, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)));

  // Rebuilds when saved data changes, even though HomeView itself is const.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => content(context));

  Widget content(BuildContext context) {
    final list = store.day(today), done = store.doneEx(today);
    final name = store.kv['name'] ?? '';
    final mon = shift(today, 1 - today.weekday);
    final all = {for (final d in plan) for (final e in d) e.name: e};
    final shown = all.values.where((e) => group == 'Full body' || e.muscle == group || (group == 'Legs' && e.muscle == 'Glutes')).toList();
    final recent = <String, List<Map<String, Object?>>>{};
    for (final r in store.sets.reversed.where((r) => (r['n'] as int) > 0)) {
      recent.putIfAbsent('${r['date']}|${r['ex']}', () => []).add(r);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
      Row(children: [
        IconButton(tooltip: 'Edit name', onPressed: rename, icon: CircleAvatar(radius: 24, backgroundColor: green, foregroundColor: Colors.black, child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)))),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hello ${name.isEmpty ? 'there' : name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const Text('Get ready', style: TextStyle(color: muted)),
        ])),
        round(Icons.settings_outlined, 'Settings', settings),
        const SizedBox(width: 8),
        round(Icons.local_fire_department_outlined, 'Streak', () {
          final (now, best) = store.streaks();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: pale, content: Text('Current streak: $now. Longest: $best.')));
        }),
      ]),
      const SizedBox(height: 20),
      Material(
        color: Colors.transparent,
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(gradient: accent, borderRadius: BorderRadius.circular(48)),
          child: Row(children: [
            const CircleAvatar(radius: 28, backgroundColor: bg, child: Icon(Icons.emoji_events, color: ink)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titles[today.weekday - 1], style: const TextStyle(color: Colors.black, fontSize: 17, fontWeight: FontWeight.w800)),
              Text(list.isEmpty ? 'Recover today' : '$done of ${list.length} exercises done', style: const TextStyle(color: Colors.black)),
            ])),
            if (list.isNotEmpty) FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white), onPressed: () => openDay(context, today), child: const Text('START')),
          ]),
        ),
      ),
      const SizedBox(height: 20),
      Row(children: [
        for (var i = 0; i < 7; i++) () {
          final d = shift(mon, i), now = d == today, len = store.day(d).length;
          return Expanded(child: InkWell(borderRadius: BorderRadius.circular(24), onTap: () => openDay(context, d), child: Column(children: [
            FittedBox(child: Text(dayNames[i].substring(0, 3), style: TextStyle(color: now ? lime : ink))),
            const SizedBox(height: 8),
            AspectRatio(aspectRatio: 1, child: Stack(fit: StackFit.expand, children: [
              Padding(padding: const EdgeInsets.all(4), child: CircularProgressIndicator(strokeWidth: 2.5, value: len == 0 ? 0 : store.doneEx(d) / len)),
              Center(child: FittedBox(child: Text('${d.day}', style: TextStyle(color: now ? lime : ink, fontWeight: FontWeight.w700)))),
            ])),
          ])));
        }(),
      ]),
      const SizedBox(height: 20),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (final g in groups) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
          label: Text(g), showCheckmark: false, selected: group == g, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          side: BorderSide(color: group == g ? lime : Colors.transparent), labelStyle: TextStyle(color: group == g ? lime : ink),
          onSelected: (_) => setState(() => group = g))),
      ])),
      const SizedBox(height: 16),
      SizedBox(height: 200, child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: shown.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final e = shown[i];
          return SizedBox(width: 148, child: Material(color: surface, borderRadius: BorderRadius.circular(22), clipBehavior: Clip.antiAlias, child: InkWell(
            onTap: () => showDialog<void>(context: context, builder: (_) => AlertDialog(title: Text(e.name), content: SizedBox(width: 320, child: SingleChildScrollView(child: DollView(e.name, e.kg > 0))))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: DollThumb(e.name, e.kg > 0)),
              Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(minutes(e), style: const TextStyle(color: muted)),
              ])),
            ]),
          )));
        },
      )),
      title('Recent activity'),
      if (recent.isEmpty) const Text('Complete a set to see it here.', style: TextStyle(color: muted)),
      for (final rows in recent.values.take(5)) () {
        final date = rows.first['date'] as String, ex = rows.first['ex'] as String;
        final kg = rows.map((r) => r['kg'] as double).reduce((a, b) => a > b ? a : b);
        final total = rows.fold<int>(0, (a, r) => a + (r['reps'] as int));
        final reps = all[ex]?.reps ?? '';
        final unit = reps.contains('sec') ? 'sec' : reps.contains('min') ? 'min' : 'reps';
        final when = date == key(today) ? 'Today' : date == key(shift(today, -1)) ? 'Yesterday' : date;
        return panel(ListTile(
          onTap: () => openDay(context, DateTime.parse(date)),
          leading: const CircleAvatar(backgroundColor: green, foregroundColor: Colors.black, child: Icon(Icons.fitness_center)),
          title: Text(ex, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('$when · ${rows.length} sets${kg > 0 ? ' · $kg kg' : ''}', style: const TextStyle(color: muted)),
          trailing: Text('$total\n$unit', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800)),
        ));
      }(),
    ]);
  }
}

class NavBar extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onTap;
  const NavBar(this.tab, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) {
    const items = [(Icons.fitness_center, 'Workout'), (Icons.home_outlined, 'Home'), (Icons.bar_chart, 'Progress')];
    return ColoredBox(color: surface, child: SafeArea(top: false, child: SizedBox(height: 68, child: Row(children: [
      for (final (i, (icon, label)) in items.indexed) Expanded(child: Semantics(button: true, selected: tab == i, label: label, excludeSemantics: true, child: InkResponse(
        onTap: () => onTap(i),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: tab == i ? lime : muted),
          Text(label, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 12, color: tab == i ? lime : muted)),
          CircleAvatar(radius: 2.5, backgroundColor: tab == i ? lime : Colors.transparent),
        ]),
      ))),
    ]))));
  }
}
