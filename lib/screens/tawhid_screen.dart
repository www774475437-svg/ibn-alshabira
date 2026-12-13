import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/source_book.dart';
import 'audio_library.dart';

/// A series of the sheikh's lessons with its book, its videos and its index.
class LessonSeries {
  final String title, about, introducedBy, bookTitle, bookTelegram, playlist, playStore;
  final List<(int audio, int index, String name)> lessons;
  final List<(String title, String telegram)> moreBooks;
  const LessonSeries({
    required this.title,
    required this.about,
    required this.introducedBy,
    required this.bookTitle,
    required this.bookTelegram,
    required this.playlist,
    required this.playStore,
    required this.lessons,
    this.moreBooks = const [],
  });
}

/// «كلمة التوحيد»: twelve lessons on the book of the same name.
const tawhidSeries = LessonSeries(
  title: 'كلمة التوحيد',
  about: 'معناها وأركانها وشروطها وفضائلها وثمارها ونواقضها، وكيف يدخل الشخص في الإسلام وكيف ينطقها. '
      'اثنا عشر درسًا صوتيًا في شرح الكتاب، بالأدلة الشرعية.',
  introducedBy: 'قدّم للكتاب: الشيخ العلامة سليم بن عيد الهلالي، '
      'والشيخ عبد الحميد بن يحيى الحجوري الزعكري، والشيخ أبو اليمان عدنان بن حسين المصقري.',
  bookTitle: 'كلمة التوحيد',
  bookTelegram: 'https://t.me/qaidghsh/4090',
  playlist: 'https://youtube.com/playlist?list=PLlKXaKPmmkXYV8XtzTq-w7QIrw-ddl0Tf',
  playStore: 'https://play.google.com/store/apps/details?id=com.qayid.alshaabira.kalimat.altawhid',
  lessons: [
    (1442, 1443, 'المقدمة: ثلاث مقدمات ونصائح عامة'),
    (1444, 1445, 'معنى كلمة التوحيد (لا إله إلا الله) عند أهل السنة'),
    (1446, 1447, 'أركان كلمة التوحيد'),
    (1450, 1451, 'شروط كلمة التوحيد'),
    (1453, 1454, 'مراجعة الدرس السابق'),
    (1456, 1457, 'ثمار وفوائد (لا إله إلا الله)'),
    (1473, 1474, 'نواقض كلمة التوحيد'),
    (1476, 1477, 'بقية نواقض (لا إله إلا الله)'),
    (1484, 1485, 'شهادة أن محمدًا رسول الله ﷺ: معناها ومقتضاها'),
    (1488, 1489, 'أسماء النبي ﷺ، وفائدة حول التبشير به'),
    (1491, 1492, 'حكم قول «سيدنا» في التشهد والأذان'),
    (1494, 1495, 'الدخول في الإسلام ونطق الشهادتين'),
  ],
  moreBooks: [
    ('فتح الملك العلام في بيان مسألة الرزق وهمّ المستقبل', 'https://t.me/qaidghsh/2052'),
  ],
);

const _ordinals = [
  'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس',
  'السابع', 'الثامن', 'التاسع', 'العاشر', 'الحادي عشر', 'الثاني عشر',
];

Book? _bookNamed(String title) {
  for (final b in Repository.instance.books) {
    if (b.title.trim() == title) return b;
  }
  for (final b in Repository.instance.books) {
    if (b.title.contains(title)) return b;
  }
  return null;
}

class LessonSeriesScreen extends StatefulWidget {
  final LessonSeries series;
  const LessonSeriesScreen({super.key, this.series = tawhidSeries});

  @override
  State<LessonSeriesScreen> createState() => _LessonSeriesScreenState();
}

class _LessonSeriesScreenState extends State<LessonSeriesScreen> {
  Map<int, Recording> _byId = {};

  @override
  void initState() {
    super.initState();
    Recordings.load().then((l) {
      if (mounted) setState(() => _byId = {for (final r in l) r.id: r});
    });
  }

  /// The lessons as recordings, in order (a lesson missing from the list still plays in Telegram).
  List<Recording> get _recordings => [
        for (var i = 0; i < widget.series.lessons.length; i++)
          _byId[widget.series.lessons[i].$1] ??
              Recording(widget.series.lessons[i].$1, 'a',
                  'الدرس ${_ordinals[i]}: ${widget.series.lessons[i].$3}', '', '', ''),
      ];

  void _play(int i) {
    final list = _recordings;
    openRecording(context, list[i], list: list);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final scheme = Theme.of(context).colorScheme;
    final book = _bookNamed(s.bookTitle);
    return Scaffold(
      appBar: AppBar(title: Text(s.title)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(14, 8, 14, 24 + barRoom(context)),
        children: [
          // The series' card: its name, what it holds, and «play all».
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF3E8A87), Color(0xFF4F8A68), Color(0xFF2F5E4C)],
                stops: [0, .55, 1],
              ),
              boxShadow: const [BoxShadow(color: Color(0x332F5E4C), blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: .35)),
                  ),
                  child: const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('شرح كتاب «${s.title}»',
                        style: const TextStyle(
                            fontFamily: kUiFont, color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                    Text('${s.lessons.length} درسًا صوتيًا · الشيخ قايد بن غانم الشابرة',
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              Text(s.about, style: const TextStyle(color: Colors.white, height: 1.7, fontSize: 14.5)),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF2F5E4C),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('استمع من الأول',
                        style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w800)),
                    onPressed: () => _play(0),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    icon: const Icon(Icons.menu_book_rounded),
                    label: const Text('اقرأ الكتاب',
                        style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w800)),
                    onPressed: () =>
                        book != null ? openBook(context, book) : openUrl(context, s.bookTelegram),
                  ),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 10),
          // Three small ways in: the videos, the app, the book on Telegram.
          Row(children: [
            _Chip(Icons.smart_display_outlined, 'بالفيديو', Tint.rose, () => openUrl(context, s.playlist)),
            const SizedBox(width: 8),
            _Chip(Icons.shop_outlined, 'تطبيق الدروس', Tint.green, () => openUrl(context, s.playStore)),
            const SizedBox(width: 8),
            _Chip(Icons.picture_as_pdf_outlined, 'الكتاب PDF', Tint.brown, () => openUrl(context, s.bookTelegram)),
          ]),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('الدروس',
                style: TextStyle(
                    fontFamily: kUiFont, fontSize: 15, fontWeight: FontWeight.w800, color: scheme.onSurfaceVariant)),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color ?? scheme.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 14, offset: Offset(0, 4))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Column(children: [
                for (var i = 0; i < s.lessons.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, thickness: .6, indent: 66, endIndent: 16, color: scheme.outlineVariant.withValues(alpha: .5)),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    leading: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [Color.lerp(Tint.teal, Colors.white, .25)!, Tint.teal],
                        ),
                      ),
                      child: Text('${i + 1}',
                          style: const TextStyle(
                              fontFamily: kUiFont, color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                    title: Text('الدرس ${_ordinals[i]}',
                        style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w800, fontSize: 15.5)),
                    subtitle: Text(
                      [s.lessons[i].$3, if ((_byId[s.lessons[i].$1]?.dur ?? '').isNotEmpty) '⏱ ${_byId[s.lessons[i].$1]!.dur}']
                          .join('  ·  '),
                      style: const TextStyle(height: 1.5),
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: Icon(Icons.more_horiz, color: scheme.onSurfaceVariant),
                      onSelected: (v) => v == 'index'
                          ? openUrl(context, 'https://t.me/QaidSandVe/${s.lessons[i].$2}')
                          : openUrl(context, 'https://t.me/QaidSandVe/${s.lessons[i].$1}'),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'index', child: Text('عناصر الدرس ومحتوياته')),
                        PopupMenuItem(value: 'tg', child: Text('فتح الدرس في تيليجرام')),
                      ],
                    ),
                    onTap: () => _play(i),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Text(s.introducedBy,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.7, fontSize: 13)),
          if (s.moreBooks.isNotEmpty) ...[
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('ومن كتب الشيخ أيضًا',
                  style: TextStyle(
                      fontFamily: kUiFont, fontSize: 15, fontWeight: FontWeight.w800, color: scheme.onSurfaceVariant)),
            ),
            const SizedBox(height: 8),
            for (final b in s.moreBooks)
              SoftTile(
                icon: Icons.menu_book_rounded,
                color: Tint.brown,
                title: b.$1,
                subtitle: 'كتاب يطمئن المسلم في همّ الرزق والمستقبل',
                onTap: () {
                  final inApp = _bookNamed(b.$1.split(' في ').first);
                  inApp != null ? openBook(context, inApp) : openUrl(context, b.$2);
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Chip(this.icon, this.label, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Material(
          color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(children: [
                SoftIcon(icon, color, size: 36),
                const SizedBox(height: 6),
                Text(label, style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ]),
            ),
          ),
        ),
      );
}
