import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «الختمة»: one khatma in hand — its plan, how far the reader has come, the wird of
/// every day — and the khatmas he has finished. Kept on the phone only.
class Khatma extends ChangeNotifier {
  Khatma._();
  static final instance = Khatma._();

  static const pages = 604;
  static const _key = 'khatma.v2';

  bool loaded = false;
  bool active = false;
  String name = '';
  int startDay = 0; // days since 1970 of its first day
  int days = 30; // 0 = no set number of days
  int from = 1; // the page it begins at
  int reached = 0; // the last page read in it (from - 1 = nothing yet)
  bool loop = false; // starts again with the same plan when done
  bool paused = false;
  int pausedDay = 0;
  List<Map<String, dynamic>> history = [];

  static int dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ 86400000;
  static int get today => dayOf(DateTime.now());

  Future<void> load() async {
    if (loaded) return;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw != null) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        active = m['a'] == true;
        name = '${m['n'] ?? ''}';
        startDay = (m['s'] as num?)?.toInt() ?? today;
        days = (m['d'] as num?)?.toInt() ?? 30;
        from = (m['f'] as num?)?.toInt() ?? 1;
        reached = (m['r'] as num?)?.toInt() ?? from - 1;
        loop = m['l'] == true;
        paused = m['p'] == true;
        pausedDay = (m['pd'] as num?)?.toInt() ?? 0;
        history = [for (final e in (m['h'] as List? ?? [])) Map<String, dynamic>.from(e as Map)];
      } catch (_) {}
    } else {
      // the old simple khatma of the mushaf settings becomes a full one
      final oldStart = p.getInt('khatmaStart') ?? 0;
      if (oldStart > 0) {
        active = true;
        name = 'ختمتي';
        from = oldStart;
        days = p.getInt('khatmaDays') ?? 30;
        startDay = today;
        reached = ((p.getInt('quranPage') ?? oldStart) - 1).clamp(oldStart - 1, pages);
        await _save();
      }
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _key,
        jsonEncode({
          'a': active,
          'n': name,
          's': startDay,
          'd': days,
          'f': from,
          'r': reached,
          'l': loop,
          'p': paused,
          'pd': pausedDay,
          'h': history,
        }));
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  int get total => pages - from + 1;
  int get read => (reached - from + 1).clamp(0, total);
  int get left => total - read;
  double get progress => total == 0 ? 0 : read / total;
  bool get done => active && reached >= pages;

  /// Pages a day: the pages divided by the days; with no set days, a juz (20 pages).
  int get perDay => days <= 0 ? 20 : (total / days).ceil();
  int get wirds => (total / perDay).ceil();

  /// The pages of the wird of day [d] (0 = its first day).
  (int, int) wirdOf(int d) {
    final a = from + d * perDay;
    return (a.clamp(from, pages), (a + perDay - 1).clamp(from, pages));
  }

  /// How many wirds are fully read.
  int get wirdsDone => (read / perDay).floor().clamp(0, wirds);

  /// The day of the plan it is today (0 = first day), counting no days while paused.
  int get dayNow {
    final now = paused ? pausedDay : today;
    return (now - startDay).clamp(0, wirds - 1);
  }

  /// The wird to read now: the first one not yet finished.
  int get current => wirdsDone.clamp(0, wirds - 1);

  /// The page to open to go on reading.
  int get nextPage => (reached + 1).clamp(from, pages);

  String get statusText {
    if (!active) return '';
    if (done) return 'أتممت الختمة، تقبّل الله منك';
    if (paused) return 'الختمة متوقفة مؤقتًا';
    if (days <= 0) return 'اقرأ على مهلك، وتابع من حيث توقفت';
    final owed = dayNow - wirdsDone + 1; // wirds due by the end of today not yet read
    if (owed <= 0) {
      final ahead = wirdsDone - dayNow - 1;
      return ahead > 0 ? 'أنت متقدّم $ahead ${ahead == 1 ? 'وِردًا' : 'أوراد'} على الخطة، بارك الله فيك' : 'أتممت ورد اليوم، بارك الله فيك';
    }
    if (owed == 1) return 'بقي عليك ورد اليوم';
    final late = owed - 1;
    return late == 1 ? 'أنت متأخر يومًا واحدًا عن الختمة' : (late == 2 ? 'أنت متأخر يومين عن الختمة' : 'أنت متأخر $late أيام عن الختمة');
  }

  void start({required String name, required int days, required int from, required bool loop}) {
    active = true;
    this.name = name.trim().isEmpty ? 'ختمتي' : name.trim();
    this.days = days;
    this.from = from.clamp(1, pages);
    this.loop = loop;
    startDay = today;
    reached = this.from - 1;
    paused = false;
    _changed();
  }

  /// A page read in the mushaf: reading on page after page moves the khatma on.
  void readPage(int page) {
    if (!active || paused || done) return;
    if (page == reached + 1 || (page > reached && page <= reached + 2)) {
      reached = page;
      if (reached >= pages) _finish();
      _changed();
    }
  }

  /// «أتممت الورد»: the whole current wird counts as read.
  void markWird() {
    if (!active || done) return;
    final (_, b) = wirdOf(current);
    reached = b;
    if (reached >= pages) _finish();
    _changed();
  }

  /// Marks every wird up to [d] as read (or undoes the ones after it).
  void setReachedWird(int d) {
    final (_, b) = wirdOf(d);
    reached = b;
    if (reached >= pages) _finish();
    _changed();
  }

  void undoTo(int d) {
    final (a, _) = wirdOf(d);
    reached = a - 1;
    _changed();
  }

  void _finish() {
    history.insert(0, {'n': name, 'end': today, 'days': today - startDay + 1});
    if (loop) {
      startDay = today + 1;
      reached = from - 1;
    }
  }

  void togglePause() {
    if (paused) {
      startDay += today - pausedDay; // the days of the pause do not count
      paused = false;
    } else {
      paused = true;
      pausedDay = today;
    }
    _changed();
  }

  void restart() {
    startDay = today;
    reached = from - 1;
    paused = false;
    _changed();
  }

  void remove() {
    active = false;
    _changed();
  }

  void rename(String n) {
    if (n.trim().isEmpty) return;
    name = n.trim();
    _changed();
  }
}
