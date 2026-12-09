import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_center.dart';
import '../services/khatma.dart';
import '../theme.dart';
import 'quran_screen.dart';

String _n(int v) => QuranData.digits(v);

/// «الختمة»: the khatma in hand with its ring, the wird to read now, every wird of its days,
/// pause, start again, and the khatmas already finished — in the spirit of «تبيان القرآن».
class KhatmaScreen extends StatefulWidget {
  const KhatmaScreen({super.key});

  @override
  State<KhatmaScreen> createState() => _KhatmaScreenState();
}

class _KhatmaScreenState extends State<KhatmaScreen> {
  QuranData? _q;

  @override
  void initState() {
    super.initState();
    Khatma.instance.load();
    QuranData.load().then((q) => mounted ? setState(() => _q = q) : null);
  }

  String _place(int page) {
    final q = _q;
    if (q == null) return 'صفحة ${_n(page)}';
    final (s, _) = q.at(q.pageStart[page - 1]);
    return 'سورة ${q.names[s - 1]} • صفحة ${_n(page)}';
  }

  void _read(int page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuranScreen(openPage: page)));

  String _time(int h, int m) {
    final pm = h >= 12;
    final hh = h % 12 == 0 ? 12 : h % 12;
    return '${_n(hh)}:${m.toString().padLeft(2, '0').split('').map((c) => _n(int.parse(c))).join()} ${pm ? 'مساءً' : 'صباحًا'}';
  }

  /// The wird read aloud, verse by verse, with the reciter chosen in the mushaf.
  Future<void> _listen(int fromPage, int toPage) async {
    final q = _q;
    if (q == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final reciter = await savedQuranReciter();
    final from = q.pageStart[fromPage - 1];
    final to = toPage >= Khatma.pages ? q.verses.length - 1 : q.pageStart[toPage] - 1;
    final items = await quranQueue(q, reciter, from, to);
    if (items.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر الوصول إلى التلاوة، تأكد من الإنترنت')));
      return;
    }
    AudioCenter.instance.playQueue(items, 0);
    messenger.showSnackBar(SnackBar(content: Text('يقرأ ${quranReciterName(reciter)} ورد اليوم')));
  }

  Future<bool> _sure(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(text, style: const TextStyle(fontSize: 16, height: 1.7)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('نعم')),
          ],
        ),
      ) ==
      true;

  @override
  Widget build(BuildContext context) {
    final k = Khatma.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('الختمة'), actions: [
        IconButton(
            tooltip: 'الختمات المكتملة',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _History()))),
        IconButton(tooltip: 'ختمة جديدة', icon: const Icon(Icons.add_rounded), onPressed: () => showNewKhatma(context)),
      ]),
      body: ListenableBuilder(
        listenable: k,
        builder: (context, _) {
          if (!k.loaded) return const Center(child: CircularProgressIndicator());
          if (!k.active) return _empty(context);
          final dark = Theme.of(context).brightness == Brightness.dark;
          final accent = Theme.of(context).colorScheme.primary;
          final (a, b) = k.wirdOf(k.current);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              _Box(
                child: Column(children: [
                  const SizedBox(height: 6),
                  _Ring(value: k.progress, size: 150, child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${_n((k.progress * 100).round())}٪',
                        style: TextStyle(fontFamily: kUiFont, fontSize: 30, fontWeight: FontWeight.w800, color: accent)),
                    Text('${_n(k.read)} من ${_n(k.total)} صفحة',
                        style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ])),
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: () => _rename(context),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Flexible(
                          child: Text(k.name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontFamily: kUiFont, fontSize: 20, fontWeight: FontWeight.w800))),
                      const SizedBox(width: 6),
                      Icon(Icons.edit_outlined, size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ]),
                  ),
                  const SizedBox(height: 4),
                  Text(k.days <= 0 ? 'بلا مدة محددة' : 'في ${_n(k.days)} ${k.days <= 10 ? 'أيام' : 'يومًا'} • ${_n(k.perDay)} صفحة كل يوم',
                      style: TextStyle(fontFamily: kUiFont, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: accent.withValues(alpha: dark ? .18 : .10), borderRadius: BorderRadius.circular(30)),
                    child: Text(k.statusText,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, color: accent)),
                  ),
                  const SizedBox(height: 6),
                ]),
              ),
              if (!k.done) ...[
                _Title(k.days <= 0 ? 'تابع القراءة' : 'ورد اليوم ${_n(k.current + 1)} من ${_n(k.wirds)}'),
                _Box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
                        child: Icon(Icons.auto_stories_rounded, color: accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('من ${_place(math.max(a, k.nextPage))}',
                              style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, fontSize: 15.5)),
                          const SizedBox(height: 3),
                          Text('إلى ${_place(b)}', style: TextStyle(fontFamily: kUiFont, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    Pulse(
                      child: FilledButton.icon(
                        onPressed: () => _read(math.max(a, k.nextPage)),
                        icon: const Icon(Icons.menu_book_rounded),
                        label: Text(k.read > 0 ? 'تابع القراءة' : 'ابدأ القراءة'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Pulse(
                      child: OutlinedButton.icon(
                        onPressed: () => _listen(math.max(a, k.nextPage), b),
                        icon: const Icon(Icons.headphones_rounded),
                        label: const Text('استمع إلى الورد'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Pulse(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          k.markWird();
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سُجِّل الورد، تقبّل الله منك')));
                        },
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('أتممتُ هذا الورد'),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('تتقدّم الختمة وحدها وأنت تقلّب صفحات المصحف واحدة بعد أخرى.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: kUiFont, fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ]),
                ),
              ] else ...[
                const SizedBox(height: 12),
                Pulse(
                  child: FilledButton.icon(
                      onPressed: () => showNewKhatma(context), icon: const Icon(Icons.add_rounded), label: const Text('ختمة جديدة')),
                ),
              ],
              _Title('إحصاءات القراءة'),
              _Box(
                child: Column(children: [
                  Row(children: [
                    Expanded(child: _Stat(value: _n(k.weekPages), label: 'صفحة هذا الأسبوع', icon: Icons.menu_book_rounded)),
                    Expanded(child: _Stat(value: _n(k.streak), label: k.streak == 1 ? 'يوم مواظبة' : 'أيام مواظبة متتالية', icon: Icons.local_fire_department_rounded)),
                    Expanded(child: _Stat(value: _n(k.left), label: 'صفحة باقية', icon: Icons.flag_rounded)),
                  ]),
                  const SizedBox(height: 14),
                  _WeekBars(values: k.lastWeek),
                ]),
              ),
              _Title('خيارات الختمة'),
              _Box(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.notifications_active_outlined),
                    title: const Text('تذكير يومي بالورد'),
                    subtitle: Text(k.remind ? 'كل يوم الساعة ${_time(k.remindHour, k.remindMinute)}' : 'إشعار لطيف في الوقت الذي تختاره'),
                    value: k.remind,
                    onChanged: (v) async {
                      if (!v) return k.setReminder(false);
                      final t = await showTimePicker(
                          context: context, initialTime: TimeOfDay(hour: k.remindHour, minute: k.remindMinute));
                      if (t != null) k.setReminder(true, hour: t.hour, minute: t.minute);
                    },
                  ),
                  const Divider(indent: 56),
                  ListTile(
                    leading: Icon(k.paused ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded),
                    title: Text(k.paused ? 'أكمل الختمة' : 'إيقاف مؤقت'),
                    subtitle: const Text('لا تُحسب أيام التوقف عليك'),
                    onTap: k.togglePause,
                  ),
                  const Divider(indent: 56),
                  ListTile(
                    leading: const Icon(Icons.restart_alt_rounded),
                    title: const Text('إعادة الختمة من أولها'),
                    onTap: () async {
                      if (await _sure('تبدأ الختمة من وردها الأول، وتُرفع علامات ما قرأت. هل تعيدها؟')) k.restart();
                    },
                  ),
                  const Divider(indent: 56),
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                    title: const Text('حذف الختمة', style: TextStyle(color: Colors.red)),
                    onTap: () async {
                      if (await _sure('تُحذف هذه الختمة. هل تحذفها؟')) k.remove();
                    },
                  ),
                ]),
              ),
              if (k.days > 0) ...[
                _Title('أوراد الختمة'),
                _Box(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (var d = 0; d < k.wirds; d++) ...[
                      if (d > 0) const Divider(indent: 64),
                      _WirdRow(
                        index: d,
                        pages: k.wirdOf(d),
                        place: _place(k.wirdOf(d).$1),
                        done: d < k.wirdsDone,
                        now: d == k.current && !k.done,
                        today: d == k.dayNow,
                        onTap: () => _read(math.max(k.wirdOf(d).$1, d == k.current ? k.nextPage : k.wirdOf(d).$1)),
                        onMark: () => d < k.wirdsDone ? k.undoTo(d) : k.setReachedWird(d),
                      ),
                    ],
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _empty(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.flag_circle_rounded, size: 84, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 14),
            const Text('لا ختمة الآن', style: TextStyle(fontFamily: kUiFont, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('اختر مدة ختمتك، فيظهر لك ورد كل يوم، وتتقدّم الختمة وأنت تقرأ في المصحف.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: kUiFont, height: 1.7, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 22),
            Pulse(
              child: FilledButton.icon(
                  onPressed: () => showNewKhatma(context), icon: const Icon(Icons.add_rounded), label: const Text('أضف ختمة جديدة')),
            ),
          ]),
        ),
      );

  Future<void> _rename(BuildContext context) async {
    final c = TextEditingController(text: Khatma.instance.name);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم الختمة'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('حفظ')),
        ],
      ),
    );
    if (v != null) Khatma.instance.rename(v);
  }
}

class _WirdRow extends StatelessWidget {
  final int index;
  final (int, int) pages;
  final String place;
  final bool done, now, today;
  final VoidCallback onTap, onMark;
  const _WirdRow(
      {required this.index,
      required this.pages,
      required this.place,
      required this.done,
      required this.now,
      required this.today,
      required this.onTap,
      required this.onMark});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return ListTile(
      onTap: onTap,
      leading: GestureDetector(
        onTap: onMark,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? const Color(0xFF4F8A68) : (now ? accent.withValues(alpha: .15) : Colors.transparent),
            border: Border.all(color: done ? const Color(0xFF4F8A68) : (now ? accent : Theme.of(context).dividerColor), width: 1.6),
          ),
          child: done
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
              : Text(_n(index + 1), style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, color: now ? accent : null)),
        ),
      ),
      title: Text('اليوم ${_n(index + 1)}${today ? ' • اليوم' : ''}',
          style: TextStyle(fontWeight: now ? FontWeight.w800 : FontWeight.w600, color: now ? accent : null)),
      subtitle: Text('$place  ←  صفحة ${_n(pages.$2)}'),
      trailing: const Icon(Icons.chevron_left),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, label;
  final IconData icon;
  const _Stat({required this.value, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Column(children: [
      Icon(icon, color: accent, size: 22),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontFamily: kUiFont, fontSize: 22, fontWeight: FontWeight.w800, color: accent)),
      Text(label,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: kUiFont, fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]);
  }
}

/// Seven small bars: the pages of each of the last seven days, today on the left end.
class _WeekBars extends StatelessWidget {
  final List<int> values;
  const _WeekBars({required this.values});

  static const _days = ['أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت'];

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final top = values.fold<int>(1, (a, b) => b > a ? b : a);
    final now = DateTime.now();
    return SizedBox(
      height: 104,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (values[i] > 0)
                  Text(_n(values[i]), style: TextStyle(fontFamily: kUiFont, fontSize: 11, color: accent, fontWeight: FontWeight.w700)),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: values[i] / top),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Container(
                    height: 6 + 56 * v,
                    decoration: BoxDecoration(
                      color: i == values.length - 1 ? accent : accent.withValues(alpha: values[i] > 0 ? .45 : .12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(_days[now.subtract(Duration(days: values.length - 1 - i)).weekday % 7],
                    style: TextStyle(fontFamily: kUiFont, fontSize: 10.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Box extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Box({required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .25 : .04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 22, 10, 8),
        child: Text(text,
            style: TextStyle(
                fontFamily: kUiFont,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFFB9AE96) : const Color(0xFF8C8577))),
      );
}

/// The ring of the khatma: it fills smoothly to how far the reader has come.
class _Ring extends StatelessWidget {
  final double value;
  final double size;
  final Widget child;
  const _Ring({required this.value, required this.size, required this.child});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: v,
              strokeWidth: 11,
              strokeCap: StrokeCap.round,
              backgroundColor: accent.withValues(alpha: .12),
              color: accent,
            ),
          ),
          child,
        ]),
      ),
    );
  }
}

/// The finished khatmas, newest first.
class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) {
    final h = Khatma.instance.history;
    return Scaffold(
      appBar: AppBar(title: const Text('الختمات المكتملة')),
      body: h.isEmpty
          ? const Center(child: Text('لا توجد ختمات مكتملة بعد', style: TextStyle(fontFamily: kUiFont, fontSize: 17)))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: h.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final e = h[i];
                final end = DateTime.fromMillisecondsSinceEpoch(((e['end'] as num?)?.toInt() ?? 0) * 86400000, isUtc: true);
                return _Box(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.emoji_events_rounded, color: kGold),
                    title: Text('${e['n'] ?? 'ختمة'}'),
                    subtitle: Text('أُتمّت في ${_n(end.day)}/${_n(end.month)}/${_n(end.year)} • في ${_n((e['days'] as num?)?.toInt() ?? 0)} يومًا'),
                  ),
                );
              },
            ),
    );
  }
}

/// «ختمة جديدة»: its name, its length (with the khatma of the Companions), where it starts,
/// and whether it begins again by itself when done.
Future<void> showNewKhatma(BuildContext context) async {
  final p = await SharedPreferences.getInstance();
  final last = (p.getInt('quranPage') ?? 1).clamp(1, Khatma.pages);
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _NewKhatma(lastPage: last),
  );
}

class _NewKhatma extends StatefulWidget {
  final int lastPage;
  const _NewKhatma({required this.lastPage});
  @override
  State<_NewKhatma> createState() => _NewKhatmaState();
}

class _NewKhatmaState extends State<_NewKhatma> {
  final _name = TextEditingController(text: 'ختمتي');
  int _days = 30;
  bool _fromLast = false;
  bool _loop = false;

  static const _plans = [
    (3, '3 أيام', 'عشرة أجزاء كل يوم'),
    (7, '7 أيام', 'نحو أربعة أجزاء ونصف كل يوم'),
    (10, '10 أيام', 'ثلاثة أجزاء كل يوم'),
    (15, '15 يومًا', 'جزءان كل يوم'),
    (20, '20 يومًا', 'جزء ونصف كل يوم'),
    (30, '30 يومًا', 'جزء كل يوم، ختمة في الشهر'),
    (40, '40 يومًا', 'نحو خمس عشرة صفحة كل يوم'),
    (60, '60 يومًا', 'نصف جزء كل يوم'),
    (0, 'بلا مدة محددة', 'اقرأ على مهلك وتابع من حيث توقفت'),
  ];

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .86),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            children: [
              const Text('أضف ختمة جديدة', style: TextStyle(fontFamily: kUiFont, fontSize: 21, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الختمة', hintText: 'مثل: ختمة رمضان')),
              const _Title('مدة الختمة'),
              _Box(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < _plans.length; i++) ...[
                    if (i > 0) const Divider(indent: 56),
                    ListTile(
                      onTap: () => setState(() => _days = _plans[i].$1),
                      leading: Icon(_days == _plans[i].$1 ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          color: _days == _plans[i].$1 ? accent : null),
                      title: Text(_plans[i].$2),
                      subtitle: Text(_plans[i].$3),
                    ),
                  ],
                ]),
              ),
              const _Title('من أين تبدأ؟'),
              _Box(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  ListTile(
                    onTap: () => setState(() => _fromLast = false),
                    leading: Icon(!_fromLast ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        color: !_fromLast ? accent : null),
                    title: const Text('من أول المصحف'),
                    subtitle: const Text('سورة الفاتحة • صفحة 1'),
                  ),
                  if (widget.lastPage > 1) ...[
                    const Divider(indent: 56),
                    ListTile(
                      onTap: () => setState(() => _fromLast = true),
                      leading: Icon(_fromLast ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          color: _fromLast ? accent : null),
                      title: const Text('من حيث توقفت في المصحف'),
                      subtitle: Text('صفحة ${_n(widget.lastPage)}'),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 10),
              _Box(
                padding: EdgeInsets.zero,
                child: SwitchListTile(
                  value: _loop,
                  onChanged: (v) => setState(() => _loop = v),
                  title: const Text('ختمة مستمرة'),
                  subtitle: const Text('عند إتمامها تبدأ من جديد بالخطة نفسها'),
                ),
              ),
              const SizedBox(height: 18),
              Pulse(
                child: FilledButton.icon(
                  onPressed: () {
                    final had = Khatma.instance.active && !Khatma.instance.done;
                    Khatma.instance.start(
                        name: _name.text, days: _days, from: _fromLast ? widget.lastPage : 1, loop: _loop);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(had ? 'بدأت الختمة الجديدة مكان السابقة' : 'بدأت الختمة، يسّر الله لك')));
                  },
                  icon: const Icon(Icons.flag_rounded),
                  label: const Text('ابدأ الختمة'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The khatma on «المزيد»: its ring, its name and the wird of today, one tap from its page.
class KhatmaCard extends StatelessWidget {
  const KhatmaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final k = Khatma.instance..load();
    return ListenableBuilder(
      listenable: k,
      builder: (context, _) {
        final accent = Theme.of(context).colorScheme.primary;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final (a, b) = k.active ? k.wirdOf(k.current) : (1, 1);
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Pulse(
            child: Material(
              color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              elevation: dark ? 0 : 1,
              shadowColor: Colors.black26,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KhatmaScreen())),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    if (k.active)
                      _Ring(
                        value: k.progress,
                        size: 58,
                        child: Text('${_n((k.progress * 100).round())}٪',
                            style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w800, fontSize: 13, color: accent)),
                      )
                    else
                      const SoftIcon(Icons.flag_rounded, Tint.orange, size: 46),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(k.active ? k.name : 'الختمة',
                            style: const TextStyle(fontFamily: kUiFont, fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(
                          !k.active
                              ? 'ابدأ ختمة بخطة يومية، وتتقدّم وأنت تقرأ'
                              : (k.done
                                  ? 'أتممت الختمة، تقبّل الله منك'
                                  : (k.days <= 0
                                      ? 'تابع من صفحة ${_n(k.nextPage)}'
                                      : 'ورد اليوم: صفحة ${_n(math.max(a, k.nextPage))} إلى ${_n(b)}')),
                          style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ]),
                    ),
                    const Icon(Icons.chevron_left),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
