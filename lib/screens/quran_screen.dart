import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/khatma.dart';
import 'khatma_screen.dart';

import '../services/audio_center.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// The Quran text (Uthmani script, Hafs), bundled with the app and loaded
/// only when the mushaf is first opened. Pages follow the Madinah mushaf.
class QuranData {
  QuranData._();
  static QuranData? _instance;
  static Future<QuranData>? _loading;

  late final List<String> names; // surah names
  late final List<int> counts; // verses in each surah
  late final List<int> surahPage; // first page of each surah
  late final List<int> surahStart; // global index of each surah's first verse
  late final List<int> pageStart; // global index of each page's first verse
  late final List<int> juzPage; // first page of each juz
  late final List<String> verses; // as printed, each ending with its number mark
  late final List<String> simple; // plain spelling, for search

  static const pages = 604;

  static Future<QuranData> load() => _loading ??= () async {
        final j = jsonDecode(await rootBundle.loadString('assets/data/quran.json')) as Map<String, dynamic>;
        final d = QuranData._();
        final s = j['s'] as List;
        d.names = [for (final e in s) '${(e as List)[0]}'];
        d.counts = [for (final e in s) ((e as List)[1] as num).toInt()];
        d.surahPage = [for (final e in s) ((e as List)[2] as num).toInt()];
        var acc = 0;
        d.surahStart = [
          for (final c in d.counts) (() {
            final v = acc;
            acc += c;
            return v;
          })(),
        ];
        d.pageStart = [for (final e in j['p'] as List) (e as num).toInt()];
        d.juzPage = [for (final e in j['j'] as List) (e as num).toInt()];
        d.verses = [for (final e in j['v'] as List) '$e'];
        d.simple = [for (final e in (j['e'] ?? j['v']) as List) plain('$e')];
        _instance = d;
        return d;
      }();

  /// (surah 1-based, verse 1-based) of a global verse index.
  /// The words of a verse without the number mark at its end.
  String words(int index) {
    final v = verses[index];
    // Only the LAST no-break space separates the number mark: a verse that
    // opens with the quarter mark ۞ has another one right after that mark.
    final i = v.lastIndexOf('\u00A0');
    return (i < 0 ? v : v.substring(0, i)).trim();
  }

  static const juzNames = [
    'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع', 'الثامن', 'التاسع', 'العاشر',
    'الحادي عشر', 'الثاني عشر', 'الثالث عشر', 'الرابع عشر', 'الخامس عشر', 'السادس عشر', 'السابع عشر',
    'الثامن عشر', 'التاسع عشر', 'العشرون', 'الحادي والعشرون', 'الثاني والعشرون', 'الثالث والعشرون',
    'الرابع والعشرون', 'الخامس والعشرون', 'السادس والعشرون', 'السابع والعشرون', 'الثامن والعشرون',
    'التاسع والعشرون', 'الثلاثون',
  ];

  /// The number mark at the end of a verse (drawn by the mushaf font).
  String mark(int index) {
    final v = verses[index];
    final i = v.lastIndexOf('\u00A0');
    return i < 0 ? '' : v.substring(i);
  }

  (int, int) at(int index) {
    var lo = 0, hi = surahStart.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (surahStart[mid] <= index) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return (lo + 1, index - surahStart[lo] + 1);
  }

  int indexOf(int surah, int verse) => surahStart[surah - 1] + verse - 1;

  /// Page (1-based) that holds a global verse index.
  int pageOf(int index) {
    var lo = 0, hi = pageStart.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (pageStart[mid] <= index) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo + 1;
  }

  /// The verse that holds a quoted piece of Quran text, or null.
  int? find(String quoted) {
    final t = plain(quoted).replaceAll(RegExp(r'[^\u0621-\u064A ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length < 6) return null;
    final list = simple;
    for (var i = 0; i < list.length; i++) {
      if (list[i].contains(t)) return i;
    }
    // A quote that runs over several verses: look for its first words.
    final words = t.split(' ');
    if (words.length >= 4) {
      final head = words.take(4).join(' ');
      for (var i = 0; i < list.length; i++) {
        if (list[i].contains(head)) return i;
      }
    }
    return null;
  }

  int juzOfPage(int page) {
    var j = 1;
    for (var i = 0; i < juzPage.length; i++) {
      if (juzPage[i] <= page) j = i + 1;
    }
    return j;
  }

  static String digits(int n) {
    const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return '$n'.split('').map((c) => d[int.parse(c)]).join();
  }

  /// Plain letters only, for searching.
  static String plain(String s) => s
      .replaceAll(RegExp('[\\u064B-\\u065F\\u0670\\u06D6-\\u06ED\\u0640]'), '')
      .replaceAll(RegExp('[ٱأإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');
}

const _markColors = <String, Color>{
  'yellow': Color(0xFFFFD54F),
  'red': Color(0xFFE57373),
  'green': Color(0xFF81C784),
  'blue': Color(0xFF64B5F6),
};
const _markNames = <String, String>{'yellow': 'أصفر', 'red': 'أحمر', 'green': 'أخضر', 'blue': 'أزرق'};

/// Coloured bookmarks: verse index → colour and the time it was saved.
class QuranMarks extends ChangeNotifier {
  QuranMarks._();
  static final QuranMarks instance = QuranMarks._();
  Map<int, (String, int)> marks = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(p.getString('quranMarks') ?? '{}') as Map<String, dynamic>;
      marks = {
        for (final e in raw.entries)
          int.parse(e.key): ('${(e.value as List)[0]}', ((e.value as List)[1] as num).toInt()),
      };
    } catch (_) {}
    notifyListeners();
  }

  Future<void> put(int index, String? color) async {
    if (color == null) {
      marks.remove(index);
    } else {
      marks[index] = (color, DateTime.now().millisecondsSinceEpoch);
    }
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString('quranMarks', jsonEncode({for (final e in marks.entries) '${e.key}': [e.value.$1, e.value.$2]}));
  }
}

/// The mushaf: one page per screen, turned like paper.
class QuranScreen extends StatefulWidget {
  /// Open at the page of this verse (global index) instead of the last page read.
  final int? openAt;

  /// Open at this page (the khatma's wird).
  final int? openPage;
  const QuranScreen({super.key, this.openAt, this.openPage});

  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends State<QuranScreen> {
  QuranData? _q;
  PageController? _pages;
  int _page = 1;
  bool _full = false; // reading only: bars hidden
  bool _night = false; // dark page

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final q = await QuranData.load();
    await QuranMarks.instance.load();
    await Khatma.instance.load();
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _q = q;
      _page = widget.openPage != null
          ? widget.openPage!.clamp(1, QuranData.pages)
          : widget.openAt != null
              ? q.pageOf(widget.openAt!)
              : (p.getInt('quranPage') ?? 1).clamp(1, QuranData.pages);
      _pages = PageController(initialPage: _page - 1);
      _night = p.getBool('quranNight') ?? false;
    });
  }

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    final p = page.clamp(1, QuranData.pages);
    _pages?.jumpToPage(p - 1);
  }

  Future<void> _openIndex() async {
    final q = _q!;
    final page = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => _IndexScreen(q: q)));
    if (page != null) _goTo(page);
  }

  Future<void> _openHifz() async {
    final q = _q!;
    final page = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => HifzScreen(q: q, current: _page)));
    if (page != null) _goTo(page);
  }

  Future<void> _openSearch() async {
    final q = _q!;
    final index = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => _SearchScreen(q: q)));
    if (index != null) _goTo(q.pageOf(index));
  }

  Future<void> _openMarks() async {
    final q = _q!;
    final index = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => _MarksScreen(q: q)));
    if (index != null) _goTo(q.pageOf(index));
  }

  /// Settings inside the mushaf: night page, and a simple khatma plan.
  void _settings() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          Future<void> save(void Function() change) async {
            setState(change);
            setS(() {});
            final p = await SharedPreferences.getInstance();
            p.setBool('quranNight', _night);
          }

          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text('إعدادات المصحف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.nights_stay_outlined),
                  title: const Text('صفحة ليلية'),
                  subtitle: const Text('خلفية داكنة وخط فاتح'),
                  value: _night,
                  onChanged: (v) => save(() => _night = v),
                ),
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('الختمة'),
                  subtitle: const Text('خطة يومية، وورد كل يوم، وتتقدّم وأنت تقرأ'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KhatmaScreen()));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.fullscreen),
                  title: const Text('القراءة فقط'),
                  subtitle: const Text('اضغط مرتين على الصفحة لإخفاء الأشرطة أو إظهارها'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _full = true);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The khatma's word under the page: today's wird and what is left.
  String? get _khatmaText {
    final k = Khatma.instance;
    if (!k.active) return null;
    if (k.done) return 'أتممت الختمة، تقبّل الله منك';
    if (k.days <= 0) return 'الختمة: بقي ${QuranData.digits(k.left)} صفحة';
    final (_, b) = k.wirdOf(k.current);
    final toGo = (b - _page + 1);
    return toGo > 0 && _page >= k.nextPage - 1
        ? 'ورد اليوم: بقي ${QuranData.digits(toGo)} ${toGo <= 10 ? 'صفحات' : 'صفحة'} إلى صفحة ${QuranData.digits(b)}'
        : 'الختمة: ${k.statusText}';
  }

  Future<void> _askPage() async {
    final c = TextEditingController();
    final n = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('انتقل إلى صفحة'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'من 1 إلى 604', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())), child: const Text('انتقال')),
        ],
      ),
    );
    if (n != null) _goTo(n);
  }

  /// The mushaf keeps its own fixed size: the app's text size never changes it.
  @override
  Widget build(BuildContext context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: Builder(builder: _build),
      );

  Widget _build(BuildContext context) {
    final q = _q;
    if (q == null) {
      return Scaffold(appBar: AppBar(title: const Text('المصحف')), body: const Center(child: CircularProgressIndicator()));
    }
    final (surah, _) = q.at(q.pageStart[_page - 1]);
    final khatma = _khatmaText;
    return Scaffold(
      backgroundColor: _night ? const Color(0xFF0B0906) : null,
      appBar: _full
          ? null
          : AppBar(
        title: Text('سورة ${q.names[surah - 1]}', style: const TextStyle(fontFamily: 'Amiri', fontSize: 20)),
        actions: [
          IconButton(tooltip: 'إعدادات المصحف', icon: const Icon(Icons.tune), onPressed: _settings),
          IconButton(tooltip: 'بحث في المصحف', icon: const Icon(Icons.search), onPressed: _openSearch),
          IconButton(tooltip: 'العلامات', icon: const Icon(Icons.bookmarks_outlined), onPressed: _openMarks),
          IconButton(tooltip: 'الفهرس', icon: const Icon(Icons.format_list_bulleted), onPressed: _openIndex),
          IconButton(tooltip: 'حفظي', icon: const Icon(Icons.psychology_outlined), onPressed: _openHifz),
        ],
      ),
      body: Column(
        children: [
          if (_full) SizedBox(height: MediaQuery.of(context).padding.top),
          // As at the head of a printed page: the juz on one side, the surah on the other.
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
            child: Row(
              children: [
                Text('الجزء ${QuranData.juzNames[(q.juzOfPage(_page) - 1).clamp(0, 29)]}',
                    style: TextStyle(fontFamily: 'Amiri', fontSize: 14, color: _night ? Colors.white60 : Colors.brown)),
                const Spacer(),
                Text(q.names[surah - 1],
                    style: TextStyle(fontFamily: 'Amiri', fontSize: 14, color: _night ? Colors.white60 : Colors.brown)),
              ],
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: QuranData.pages,
              onPageChanged: (i) async {
                setState(() => _page = i + 1);
                Khatma.instance.readPage(i + 1);
                final p = await SharedPreferences.getInstance();
                p.setInt('quranPage', i + 1);
              },
              itemBuilder: (context, i) => GestureDetector(
                // Double tap: reading only (bars hidden), and back.
                onDoubleTap: () => setState(() => _full = !_full),
                child: _MushafPage(key: ValueKey(i), q: q, page: i + 1, night: _night),
              ),
            ),
          ),
          if (!_full && khatma != null)
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KhatmaScreen())),
              child: Container(
              width: double.infinity,
              color: kGold.withValues(alpha: 0.16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: Text(khatma, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5)),
            )),
          // The foot of the page: its number and the hizb, inside a gold frame.
          InkWell(
            onTap: _askPage,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  decoration: BoxDecoration(
                    border: Border.all(color: kGold, width: 1.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Text(QuranData.digits(_page),
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold, color: _night ? Colors.white : null)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MushafPage extends StatefulWidget {
  final QuranData q;
  final int page;
  final bool night;
  const _MushafPage({super.key, required this.q, required this.page, this.night = false});

  @override
  State<_MushafPage> createState() => _MushafPageState();
}

class _MushafPageState extends State<_MushafPage> {
  final _recognizers = <LongPressGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _menu(int index) {
    final q = widget.q;
    final (s, v) = q.at(index);
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('سورة ${q.names[s - 1]} · الآية ${QuranData.digits(v)}',
                  textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 10),
              Text(q.verses[index],
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'UthmanicHafs', fontSize: 22, height: 2.0)),
              const SizedBox(height: 12),
              _Listen(q: q, index: index),
              const SizedBox(height: 12),
              _Tafsir(surah: s, verse: v),
              const SizedBox(height: 12),
              const Text('علامة ملوّنة', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final e in _markColors.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          QuranMarks.instance.put(index, e.key);
                          Navigator.pop(ctx);
                        },
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: e.value,
                          child: QuranMarks.instance.marks[index]?.$1 == e.key
                              ? const Icon(Icons.check, size: 18, color: Colors.black87)
                              : null,
                        ),
                      ),
                    ),
                  if (QuranMarks.instance.marks.containsKey(index))
                    TextButton(
                      onPressed: () {
                        QuranMarks.instance.put(index, null);
                        Navigator.pop(ctx);
                      },
                      child: const Text('إزالة العلامة'),
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'مشاركة الآية',
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () {
                      Navigator.pop(ctx);
                      // Only the verse and where it is from: no app name.
                      Share.share('﴿${q.words(index)}﴾ [${q.names[s - 1]}: ${QuranData.digits(v)}]');
                    },
                  ),
                  IconButton(
                    tooltip: 'نسخ الآية',
                    icon: const Icon(Icons.copy),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(
                          text: '﴿${q.words(index)}﴾ [${q.names[s - 1]}: ${QuranData.digits(v)}]'));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نُسخت الآية')));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final start = q.pageStart[widget.page - 1];
    final end = widget.page < QuranData.pages ? q.pageStart[widget.page] : q.verses.length;
    final ink = Theme.of(context).colorScheme.onSurface;
    final night = widget.night;
    // One long-press recogniser per verse, shared by measuring and drawing.
    final press = <int, LongPressGestureRecognizer>{
      for (var i = start; i < end; i++) i: LongPressGestureRecognizer()..onLongPress = () => _menu(i),
    };
    _recognizers.addAll(press.values);

    // The page as parts: a surah heading, or a run of verses.
    final parts = <Object>[]; // (String name, bool basmala) or List<int>
    var run = <int>[];
    for (var i = start; i < end; i++) {
      final (s, v) = q.at(i);
      if (v == 1) {
        if (run.isNotEmpty) parts.add(run);
        run = <int>[];
        parts.add((q.names[s - 1], s != 1 && s != 9));
      }
      run.add(i);
    }
    if (run.isNotEmpty) parts.add(run);

    return ListenableBuilder(
      listenable: QuranMarks.instance,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          TextStyle style(double size) =>
              TextStyle(fontFamily: 'UthmanicHafs', fontSize: size, height: 1.9, color: night ? const Color(0xFFEDE6D3) : ink);
          TextSpan verses(List<int> run, double size) => TextSpan(
                style: style(size),
                children: [
                  for (final i in run) ...[
                    TextSpan(
                      text: q.words(i),
                      recognizer: press[i],
                      style: QuranMarks.instance.marks[i] == null
                          ? null
                          : TextStyle(
                              backgroundColor:
                                  _markColors[QuranMarks.instance.marks[i]!.$1]!.withValues(alpha: 0.45)),
                    ),
                    TextSpan(text: '${q.mark(i)} ', style: const TextStyle(color: kGoldChip)),
                  ],
                ],
              );
          double headerHeight(double size, bool basmala) => size * 2.5 + (basmala ? size * 2.1 : 0);

          const outer = 10.0, inner = 12.0;
          final width = box.maxWidth - 2 * (outer + inner) - 3;
          final room = box.maxHeight - 2 * (outer + inner) - 6;
          double heightAt(double size) {
            var h = 0.0;
            for (final p in parts) {
              if (p is List<int>) {
                final tp = TextPainter(
                  text: verses(p, size),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.justify,
                )..layout(maxWidth: width);
                h += tp.height;
                tp.dispose();
              } else {
                h += headerHeight(size, (p as (String, bool)).$2);
              }
            }
            return h;
          }

          // The largest letter size at which the whole page fits the screen,
          // so the page is turned sideways only and never scrolled.
          var size = 30.0;
          var fits = false;
          if (width > 50 && room > 100) {
            while (size >= 9) {
              if (heightAt(size) <= room) {
                fits = true;
                break;
              }
              size -= 0.5;
            }
          }
          if (!fits) size = 16;

          final content = Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: fits ? MainAxisSize.max : MainAxisSize.min,
            children: [
              for (final p in parts)
                if (p is List<int>)
                  Text.rich(verses(p, size), textAlign: TextAlign.justify, textDirection: TextDirection.rtl)
                else
                  SizedBox(
                    height: headerHeight(size, (p as (String, bool)).$2),
                    child: _SurahHeader(name: (p as (String, bool)).$1, basmala: (p as (String, bool)).$2,
                        size: size,
                        color: night ? const Color(0xFFEDE6D3) : null),
                  ),
            ],
          );
          final framed = Container(
            margin: const EdgeInsets.all(outer),
            padding: const EdgeInsets.all(inner),
            decoration: BoxDecoration(
              color: night
                  ? const Color(0xFF14110B)
                  : (Theme.of(context).brightness == Brightness.dark ? null : const Color(0xFFFFFBF0)),
              border: Border.all(color: kGold.withValues(alpha: 0.8), width: 1.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: content,
          );
          // Very small windows only: fall back to scrolling.
          return fits ? framed : SingleChildScrollView(child: framed);
        },
      ),
    );
  }
}

class _SurahHeader extends StatelessWidget {
  final String name;
  final bool basmala;
  final double size;
  final Color? color;
  const _SurahHeader({required this.name, required this.basmala, this.size = 22, this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: double.infinity,
          height: size * 1.9,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: kGold.withValues(alpha: 0.16),
            border: Border.all(color: kGold),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('سورة $name',
              style: TextStyle(
                  fontFamily: 'Amiri', fontSize: size * 0.85, height: 1.2, fontWeight: FontWeight.bold, color: color)),
        ),
        if (basmala)
          SizedBox(
            height: size * 2.1,
            child: Center(
              child: Text('بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: size, height: 1.4, color: color)),
            ),
          ),
      ],
    );
  }
}

/// The tafsirs of one verse, fetched when asked (needs internet):
/// الميسر، السعدي، ابن كثير. The reader's last choice is remembered.
class _Tafsir extends StatefulWidget {
  final int surah, verse;
  const _Tafsir({required this.surah, required this.verse});

  @override
  State<_Tafsir> createState() => _TafsirState();
}

class _TafsirState extends State<_Tafsir> {
  static const _books = [
    ('muyassar', 'التفسير الميسر'),
    ('saadi', 'تفسير السعدي'),
    ('kathir', 'تفسير ابن كثير'),
  ];
  static final _cache = <String, String>{};
  String? _which;
  String? _text;
  bool _loading = false;
  String? _error;

  String _url(String w) => switch (w) {
        'saadi' =>
          'https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@main/tafsir/ar-tafseer-al-saddi/${widget.surah}/${widget.verse}.json',
        'kathir' =>
          'https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@main/tafsir/ar-tafsir-ibn-kathir/${widget.surah}/${widget.verse}.json',
        _ =>
          'https://cdn.jsdelivr.net/gh/fawazahmed0/quran-api@1/editions/ara-kingfahadquranc/${widget.surah}/${widget.verse}.json',
      };

  static String _clean(String t) => t
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  Future<void> _load(String w) async {
    final key = '$w:${widget.surah}:${widget.verse}';
    SharedPreferences.getInstance().then((p) => p.setString('tafsir_book', w));
    setState(() {
      _which = w;
      _error = null;
      _text = _cache[key];
      _loading = _text == null;
    });
    if (_text != null) return;
    try {
      final res = await http.get(Uri.parse(_url(w))).timeout(const Duration(seconds: 15));
      final t = _clean('${(jsonDecode(utf8.decode(res.bodyBytes)) as Map)['text'] ?? ''}');
      if (res.statusCode != 200 || t.isEmpty) throw Exception();
      _cache[key] = t;
      if (mounted && _which == w) setState(() => _text = t);
    } catch (_) {
      if (mounted && _which == w) setState(() => _error = 'تعذّر جلب التفسير، تأكد من الاتصال بالإنترنت');
    }
    if (mounted && _which == w) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        for (final b in _books)
          ChoiceChip(
            label: Text(b.$2),
            selected: _which == b.$1,
            onSelected: (_) => _load(b.$1),
          ),
      ]),
      if (_loading)
        const Padding(padding: EdgeInsets.all(14), child: Center(child: CircularProgressIndicator())),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
        ),
      if (_text != null && !_loading)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(maxHeight: 360),
          decoration: BoxDecoration(color: kGold.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_books.firstWhere((b) => b.$1 == _which).$2,
                  style: const TextStyle(fontWeight: FontWeight.bold, color: kGoldChip)),
              const SizedBox(height: 4),
              SelectableText(_text!, style: const TextStyle(height: 1.9, fontSize: 16)),
            ]),
          ),
        ),
    ]);
  }
}

/// Reciters of the Mushaf. Verse by verse from everyayah.com (streamed — nothing is added to
/// the app's size); the ones marked «سورة كاملة» play whole suras.
const quranReciters = [
  ('Alafasy_128kbps', 'مشاري العفاسي'),
  ('Fares_Abbad_64kbps', 'فارس عباد'),
  ('mq:خالد الجليل', 'خالد الجليل (سورة كاملة)'),
  ('sr:hajuri', 'يحيى الحجوري (سورة كاملة)'),
  ('Yasser_Ad-Dussary_128kbps', 'ياسر الدوسري'),
  ('Abdul_Basit_Murattal_192kbps', 'عبد الباسط عبد الصمد'),
  ('Husary_128kbps', 'محمود خليل الحصري'),
  ('Minshawy_Murattal_128kbps', 'محمد صديق المنشاوي'),
  ('Muhammad_Ayyoub_128kbps', 'محمد أيوب'),
  ('Abdurrahmaan_As-Sudais_192kbps', 'عبد الرحمن السديس'),
  ('Saood_ash-Shuraym_128kbps', 'سعود الشريم'),
  ('MaherAlMuaiqly128kbps', 'ماهر المعيقلي'),
  ('Hudhaify_128kbps', 'علي الحذيفي'),
  ('Nasser_Alqatami_128kbps', 'ناصر القطامي'),
  ('Abdullaah_3awwaad_Al-Juhaynee_128kbps', 'عبد الله الجهني'),
  ('Khaalid_Abdullaah_al-Qahtaanee_192kbps', 'خالد القحطاني'),
  ('Abu_Bakr_Ash-Shaatree_128kbps', 'أبو بكر الشاطري'),
  ('Muhammad_Jibreel_128kbps', 'محمد جبريل'),
  ('Abdullah_Basfar_192kbps', 'عبد الله بصفر'),
  ('Ali_Jaber_64kbps', 'علي جابر'),
  ('Hani_Rifai_192kbps', 'هاني الرفاعي'),
  ('Ahmed_ibn_Ali_al-Ajamy_128kbps_ketaballah.net', 'أحمد بن علي العجمي'),
  ('Ghamadi_40kbps', 'سعد الغامدي'),
  ('Ayman_Sowaid_64kbps', 'أيمن سويد (المصحف المعلّم)'),
];

String quranReciterName(String id) =>
    quranReciters.firstWhere((x) => x.$1 == id, orElse: () => quranReciters.first).$2;

Future<String> savedQuranReciter() async {
  final r = (await SharedPreferences.getInstance()).getString('quran_reciter');
  return r != null && quranReciters.any((x) => x.$1 == r) ? r : quranReciters.first.$1;
}

/// The folder of a whole-sura recitation of mp3quran.net, found once by the reciter's name and kept.
Future<String?> _mp3quranServer(String name) async {
  final p = await SharedPreferences.getInstance();
  final key = 'mq_server_$name';
  final kept = p.getString(key);
  if (kept != null) return kept;
  try {
    final r = await http
        .get(Uri.parse('https://mp3quran.net/api/v3/reciters?language=ar'))
        .timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) return null;
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    for (final rec in (m['reciters'] as List? ?? const [])) {
      final rm = rec as Map<String, dynamic>;
      if (!'${rm['name']}'.contains(name)) continue;
      for (final mo in (rm['moshaf'] as List? ?? const [])) {
        final mm = mo as Map<String, dynamic>;
        if (!'${mm['name']}'.contains('حفص')) continue;
        var server = '${mm['server'] ?? ''}'.trim().replaceFirst('http://', 'https://');
        if (server.isEmpty) continue;
        if (!server.endsWith('/')) server = '$server/';
        await p.setString(key, server);
        return server;
      }
    }
  } catch (_) {}
  return null;
}

/// The recitation from verse [from] to verse [to] (indexes of the whole mushaf), each verse
/// [repeat] times. Whole-sura reciters play the suras from the sura of [from] to the sura of [to].
Future<List<AudioItem>> quranQueue(QuranData q, String reciter, int from, int to, {int repeat = 1}) async {
  final name = quranReciterName(reciter);
  final items = <AudioItem>[];
  final (s0, _) = q.at(from);
  final (s1, _) = q.at(to.clamp(from, q.verses.length - 1));
  String pad(int n) => n.toString().padLeft(3, '0');
  if (reciter.startsWith('sr:') || reciter.startsWith('mq:')) {
    final base = reciter == 'sr:hajuri'
        ? 'https://www774475437-svg.github.io/smart-mushaf/hajuri/'
        : await _mp3quranServer(reciter.substring(3));
    if (base == null) return items;
    for (var s = s0; s <= s1; s++) {
      for (var k = 0; k < repeat; k++) {
        items.add(AudioItem('سورة ${q.names[s - 1]}', '$base${pad(s)}.mp3', by: name));
      }
    }
    return items;
  }
  for (var i = from; i <= to && i < q.verses.length; i++) {
    final (ss, vv) = q.at(i);
    for (var k = 0; k < repeat; k++) {
      items.add(AudioItem('${q.names[ss - 1]} · الآية ${QuranData.digits(vv)}',
          'https://everyayah.com/data/$reciter/${pad(ss)}${pad(vv)}.mp3',
          by: name));
    }
  }
  return items;
}

/// «استمع»: from this verse on — to the end of the sura, or on through the mushaf — with the
/// chosen reciter, each verse once or repeated for memorizing.
class _Listen extends StatefulWidget {
  final QuranData q;
  final int index;
  const _Listen({required this.q, required this.index});

  @override
  State<_Listen> createState() => _ListenState();
}

class _ListenState extends State<_Listen> {
  String _reciter = quranReciters.first.$1;
  int _repeat = 1;
  bool _onward = true; // on through the mushaf, not only to the end of the sura

  @override
  void initState() {
    super.initState();
    savedQuranReciter().then((r) {
      if (mounted) setState(() => _reciter = r);
    });
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() {
          _repeat = p.getInt('quran_repeat') ?? 1;
          _onward = p.getBool('quran_onward') ?? true;
        });
      }
    });
  }

  String get _name => quranReciterName(_reciter);

  Future<void> _play() async {
    final q = widget.q;
    final (s, _) = q.at(widget.index);
    var to = widget.index;
    if (_onward) {
      to = (widget.index + 400).clamp(0, q.verses.length - 1);
    } else {
      while (to + 1 < q.verses.length && q.at(to + 1).$1 == s) {
        to++;
      }
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final items = await quranQueue(q, _reciter, widget.index, to, repeat: _repeat);
    if (items.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر الوصول إلى التلاوة، تأكد من الإنترنت')));
      return;
    }
    AudioCenter.instance.playQueue(items, 0);
    nav.maybePop();
    messenger.showSnackBar(SnackBar(
        content: Text(_onward ? 'يقرأ $_name من هذه الآية ويستمر' : 'يقرأ $_name حتى آخر السورة')));
  }

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(
          child: Pulse(
            child: FilledButton.icon(onPressed: _play, icon: const Icon(Icons.play_arrow_rounded), label: const Text('استمع')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final r = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                builder: (c) => SafeArea(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .75),
                    child: ListView(shrinkWrap: true, children: [
                      const Padding(
                        padding: EdgeInsets.only(bottom: 6),
                        child: Text('اختر القارئ',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: kUiFont, fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                      for (final x in quranReciters)
                        ListTile(
                          leading: Icon(x.$1 == _reciter ? Icons.radio_button_checked : Icons.radio_button_off,
                              color: kGoldChip),
                          title: Text(x.$2),
                          onTap: () => Navigator.pop(c, x.$1),
                        ),
                    ]),
                  ),
                ),
              );
              if (r == null) return;
              setState(() => _reciter = r);
              (await SharedPreferences.getInstance()).setString('quran_reciter', r);
            },
            child: Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
        ChoiceChip(
          label: const Text('يستمر بعد السورة'),
          selected: _onward,
          onSelected: (v) async {
            setState(() => _onward = v);
            (await SharedPreferences.getInstance()).setBool('quran_onward', v);
          },
        ),
        for (final n in const [1, 3, 5, 10])
          ChoiceChip(
            label: Text(n == 1 ? 'مرة' : 'تكرار ${QuranData.digits(n)}'),
            selected: _repeat == n,
            onSelected: (_) async {
              setState(() => _repeat = n);
              (await SharedPreferences.getInstance()).setInt('quran_repeat', n);
            },
          ),
      ]),
    ]);
  }
}

class _IndexScreen extends StatelessWidget {
  final QuranData q;
  const _IndexScreen({required this.q});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('فهرس المصحف'),
          bottom: const TabBar(
            tabs: [Tab(text: 'السور'), Tab(text: 'الأجزاء')],
          ),
        ),
        body: TabBarView(
          children: [
            ListView.builder(
              itemCount: 114,
              itemBuilder: (context, i) => ListTile(
                leading: CircleAvatar(
                  backgroundColor: kGold.withValues(alpha: 0.18),
                  child: Text(QuranData.digits(i + 1), style: const TextStyle(color: kGoldChip, fontSize: 13)),
                ),
                title: Text('سورة ${q.names[i]}', style: const TextStyle(fontFamily: 'Amiri', fontSize: 19)),
                subtitle: Text('آياتها ${QuranData.digits(q.counts[i])}'),
                trailing: Text('ص ${QuranData.digits(q.surahPage[i])}', style: const TextStyle(color: Colors.grey)),
                onTap: () => Navigator.pop(context, q.surahPage[i]),
              ),
            ),
            ListView.builder(
              itemCount: 30,
              itemBuilder: (context, i) => ListTile(
                leading: const Icon(Icons.bookmark_outline, color: kGold),
                title: Text('الجزء ${QuranData.digits(i + 1)}'),
                trailing: Text('ص ${QuranData.digits(q.juzPage[i])}', style: const TextStyle(color: Colors.grey)),
                onTap: () => Navigator.pop(context, q.juzPage[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchScreen extends StatefulWidget {
  final QuranData q;
  const _SearchScreen({required this.q});

  @override
  State<_SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<_SearchScreen> {
  static List<String>? _plain;
  List<int> _hits = [];
  String _query = '';

  void _run(String text) {
    final q = widget.q;
    _plain ??= q.simple;
    final words = QuranData.plain(text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    setState(() {
      _query = text;
      _hits = words.isEmpty || QuranData.plain(text).trim().length < 2
          ? []
          : [
              for (var i = 0; i < _plain!.length; i++)
                if (words.every(_plain![i].contains)) i,
            ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'ابحث في المصحف', filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
          onChanged: _run,
        ),
      ),
      body: _query.trim().length < 2
          ? const EmptyState(icon: Icons.search, text: 'اكتب كلمة أو أكثر من الآية')
          : _hits.isEmpty
              ? const EmptyState(icon: Icons.search_off, text: 'لا توجد آيات بهذه الكلمات')
              : ListView.builder(
                  itemCount: _hits.length + 1,
                  itemBuilder: (context, n) {
                    if (n == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                        child: Text('عدد الآيات: ${_hits.length}', style: const TextStyle(color: Colors.grey)),
                      );
                    }
                    final i = _hits[n - 1];
                    final (s, v) = q.at(i);
                    return ListTile(
                      title: Text(q.verses[i],
                          style: const TextStyle(fontFamily: 'UthmanicHafs', fontSize: 19, height: 2.0)),
                      subtitle: Text('${q.names[s - 1]}: ${QuranData.digits(v)}',
                          style: const TextStyle(color: kGoldChip)),
                      onTap: () => Navigator.pop(context, i),
                    );
                  },
                ),
    );
  }
}

class _MarksScreen extends StatelessWidget {
  final QuranData q;
  const _MarksScreen({required this.q});

  static String _when(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${t.day}/${t.month}/${t.year} · $h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('علاماتي في المصحف')),
      body: ListenableBuilder(
        listenable: QuranMarks.instance,
        builder: (context, _) {
          final items = QuranMarks.instance.marks.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
          if (items.isEmpty) {
            return const EmptyState(
                icon: Icons.bookmarks_outlined, text: 'لا علامات بعد.\nاضغط مطولاً على أي آية واختر لوناً.');
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, n) {
              final e = items[n];
              final (s, v) = q.at(e.key);
              return ListTile(
                leading: CircleAvatar(radius: 12, backgroundColor: _markColors[e.value.$1] ?? kGold),
                title: Text('سورة ${q.names[s - 1]} · الآية ${QuranData.digits(v)}'),
                subtitle: Text('${_markNames[e.value.$1] ?? ''} · حُفظت ${_when(e.value.$2)}'),
                trailing: IconButton(
                  tooltip: 'حذف العلامة',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => QuranMarks.instance.put(e.key, null),
                ),
                onTap: () => Navigator.pop(context, e.key),
              );
            },
          );
        },
      ),
    );
  }
}


/// «حفظي»: the pages the reader has memorized, by juz, and what to review
/// today (the pages reviewed longest ago). Kept on the phone only.
class HifzScreen extends StatefulWidget {
  final QuranData q;
  final int current;
  const HifzScreen({super.key, required this.q, required this.current});

  @override
  State<HifzScreen> createState() => _HifzScreenState();
}

class _HifzScreenState extends State<HifzScreen> {
  Map<int, int> _pages = {}; // page -> last reviewed (ms)
  int _perDay = 5;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final raw = p.getString('hifz') ?? '{}';
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (!mounted) return;
      setState(() {
        _pages = {for (final e in m.entries) int.parse(e.key): (e.value as num).toInt()};
        _perDay = p.getInt('hifzPerDay') ?? 5;
      });
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('hifz', jsonEncode({for (final e in _pages.entries) '${e.key}': e.value}));
    await p.setInt('hifzPerDay', _perDay);
  }

  void _toggle(int page) {
    setState(() => _pages.containsKey(page) ? _pages.remove(page) : _pages[page] = DateTime.now().millisecondsSinceEpoch);
    _save();
  }

  (int, int) _juzRange(int j) {
    final start = widget.q.juzPage[j];
    final end = j + 1 < widget.q.juzPage.length ? widget.q.juzPage[j + 1] - 1 : QuranData.pages;
    return (start, end);
  }

  @override
  Widget build(BuildContext context) {
    final today = [..._pages.entries]..sort((a, b) => a.value.compareTo(b.value));
    final dayAgo = DateTime.now().subtract(const Duration(hours: 20)).millisecondsSinceEpoch;
    final due = today.where((e) => e.value < dayAgo).take(_perDay).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('حفظي')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('حفظت ${QuranData.digits(_pages.length)} صفحة من ${QuranData.digits(QuranData.pages)}',
                  style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _pages.length / QuranData.pages, color: kGold, minHeight: 8),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: Icon(_pages.containsKey(widget.current) ? Icons.check_circle : Icons.add_circle_outline),
                label: Text(_pages.containsKey(widget.current)
                    ? 'الصفحة ${QuranData.digits(widget.current)} محفوظة'
                    : 'علّم الصفحة ${QuranData.digits(widget.current)} محفوظة'),
                onPressed: () => _toggle(widget.current),
              ),
            ]),
          ),
        ),
        if (_pages.isNotEmpty) ...[
          Row(children: [
            const Text('مراجعة اليوم', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
            const Spacer(),
            DropdownButton<int>(
              value: _perDay,
              underline: const SizedBox(),
              items: [for (final n in const [3, 5, 10, 20]) DropdownMenuItem(value: n, child: Text('$n صفحات'))],
              onChanged: (v) {
                setState(() => _perDay = v ?? 5);
                _save();
              },
            ),
          ]),
          if (due.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('راجعت ما عليك اليوم، بارك الله فيك.', style: TextStyle(color: Colors.grey)))
          else
            for (final e in due)
              ListTile(
                leading: const Icon(Icons.menu_book, color: kGold),
                title: Text('صفحة ${QuranData.digits(e.key)}'),
                subtitle: Text('الجزء ${QuranData.digits(widget.q.juzOfPage(e.key))}'),
                onTap: () => Navigator.pop(context, e.key),
                trailing: TextButton(
                  onPressed: () {
                    setState(() => _pages[e.key] = DateTime.now().millisecondsSinceEpoch);
                    _save();
                  },
                  child: const Text('راجعتها ✓'),
                ),
              ),
          const Divider(height: 24),
        ],
        const Text('الأجزاء', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
        for (var j = 0; j < widget.q.juzPage.length; j++)
          Builder(builder: (context) {
            final (a, b) = _juzRange(j);
            final n = [for (var p = a; p <= b; p++) p].where(_pages.containsKey).length;
            final total = b - a + 1;
            return ExpansionTile(
              title: Text('الجزء ${QuranData.digits(j + 1)}'),
              subtitle: LinearProgressIndicator(value: n / total, color: kGold),
              trailing: Text('${QuranData.digits(n)}/${QuranData.digits(total)}'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (var p = a; p <= b; p++)
                      FilterChip(
                        label: Text(QuranData.digits(p)),
                        selected: _pages.containsKey(p),
                        selectedColor: kGold.withValues(alpha: .35),
                        onSelected: (_) => _toggle(p),
                      ),
                  ]),
                ),
              ],
            );
          }),
      ]),
    );
  }
}
