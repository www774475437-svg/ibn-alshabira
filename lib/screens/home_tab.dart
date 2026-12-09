import 'benefit_card.dart';
import 'quiz_screens.dart';
import 'tour_screens.dart';
import '../widgets/announcement.dart';
import '../widgets/sky_card.dart';
import 'prayer_screen.dart';
import 'tools_screens.dart';
import 'profile_screen.dart';
import 'compose_screen.dart';
import 'latest_screen.dart';
import 'hijri_screen.dart' show OccasionCard;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../config.dart';
import '../services/update_check.dart';
import '../services/fresh_posts.dart';
import '../services/channel_sync.dart';
import '../services/live_feed.dart';

import '../data/hijri.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/source_book.dart';
import '../services/cloud.dart';
import 'channel_screen.dart';
import 'content_screens.dart';
import 'chapter_screen.dart';
import 'audio_library.dart';
import 'trusted_screens.dart';
import 'quran_screen.dart';
import 'adhkar_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeTab extends StatefulWidget {
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenMore;

  const HomeTab({super.key, required this.onOpenSearch, required this.onOpenMore});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  List<Object> _feed = [];
  int _feedKey = -1;
  List<TrustedScholar> _scholars = [];
  List<Recording> _recs = [];
  final _home = ScrollController();
  bool _showTop = false;

  /// The long list under the sections: every answer and article once, in an
  /// order that changes each day, with a book and a scholar now and then.
  /// Nothing shown in «أحدث ما نُشر» or «جواب اليوم» is repeated here.
  List<Object> _feedFor(Repository repo) {
    final key = repo.fatwas.length * 31 + repo.books.length * 7 + _scholars.length + _recs.length * 1000003;
    if (key == _feedKey) return _feed;
    _feedKey = key;
    final day = DateTime.now().difference(DateTime(2024)).inDays;
    final skip = {for (final f in repo.latest()) f.id, if (repo.fatwaOfDay != null) repo.fatwaOfDay!.id};
    final fatwas = repo.fatwas.where((f) => !skip.contains(f.id)).toList()..shuffle(math.Random(day));
    final books = [...repo.books]..shuffle(math.Random(day));
    // A recording now and then, at uneven distances, so the reader can listen too.
    final recs = [..._recs]..shuffle(math.Random(day + 7));
    const gaps = [5, 10, 7, 17, 9, 12, 6, 14];
    final out = <Object>[];
    var b = 0, sc = 0, r = 0, nextRec = 4;
    for (var i = 0; i < fatwas.length; i++) {
      out.add(fatwas[i]);
      if (i % 6 == 5 && b < books.length) out.add(books[b++]);
      if (i % 14 == 9 && sc < _scholars.length) out.add(_scholars[sc++]);
      if (i == nextRec && r < recs.length) {
        out.add(recs[r]);
        nextRec += gaps[r % gaps.length];
        r++;
      }
    }
    return _feed = out;
  }

  DateTime? _updateAt;

  @override
  void initState() {
    super.initState();
    _home.addListener(() {
      final far = _home.offset > 900;
      if (far != _showTop) setState(() => _showTop = far);
    });
    loadTrustedScholars().then((l) {
      if (mounted) setState(() => _scholars = l.where((x) => x.bio.isNotEmpty).toList());
    }).catchError((_) {});
    Recordings.load().then((l) {
      if (mounted) setState(() => _recs = l);
    }).catchError((_) {});
    updatePublishedAt().then((v) {
      if (mounted && v != null) setState(() => _updateAt = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final onOpenSearch = widget.onOpenSearch;
    final repo = Repository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) => Stack(
        children: [
      RefreshIndicator(
        onRefresh: () async {
          await loadFreshPosts();
          await LiveFeed.refresh(force: true);
          await ChannelSync.run(force: true);
          await Future<void>.delayed(const Duration(milliseconds: 400));
        },
        child: CustomScrollView(
        controller: _home,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _Header(onOpenSearch: onOpenSearch, onOpenMore: widget.onOpenMore)),
          const SliverToBoxAdapter(child: HomeAnnouncement(place: 'top')),
          const SliverToBoxAdapter(child: LiveBanner()),
          // The channel's newest posts, first and in their own colour.
          if (repo.channel.isNotEmpty) SliverToBoxAdapter(child: _ChannelPanel(posts: repo.channel)),
          // The search in the trusted scholars' books, with the AI.
          SliverToBoxAdapter(
            child: SoftTile(
              icon: Icons.manage_search_rounded,
              color: Tint.brown,
              title: 'بحث الفتاوى من كتب الثقات',
              subtitle: 'باستخدام الذكاء الاصطناعي',
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrustedFatwaScreen())),
            ),
          ),
          if (_updateAt != null)
            SliverToBoxAdapter(
              child: _Banner(
                icon: Icons.system_update,
                title: 'يوجد تحديث جديد للتطبيق',
                subtitle: 'اضغط لتحميل النسخة الجديدة',
                note: 'صدر ${updateTimeText(_updateAt!)}',
                url: AppConfig.apkUrl,
              ),
            ),
          if (kIsWeb && !kStoreShots)
            const SliverToBoxAdapter(
              child: _Banner(
                icon: Icons.android,
                title: 'حمّل تطبيق «ابن الشابرة»',
                color: Tint.green,
                subtitle: 'لأجهزة أندرويد — يعمل دون إنترنت',
                url: AppConfig.apkUrl,
              ),
            ),
          const SliverToBoxAdapter(child: OccasionCard()),
          // Back to where the reader stopped.
          const SliverToBoxAdapter(child: _Resume()),
          // The chapters, as a row that moves right and left.
          const SliverToBoxAdapter(child: _ChapterStrip()),
          SliverToBoxAdapter(child: _TodayStrip(onSetWird: widget.onOpenMore)),
          const SliverToBoxAdapter(child: LessonsHomeCard()),
          if (repo.fatwaOfDay != null)
            SliverToBoxAdapter(child: _FatwaOfDay(fatwa: repo.fatwaOfDay!)),
          const SliverToBoxAdapter(child: _DailyVerse()),
          const SliverToBoxAdapter(child: BenefitCard()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: BorderSide.none),
                icon: Icon(Icons.shuffle_rounded, color: Pal.accent(context)),
                label: const Text('جواب عشوائي لم تقرأه بعد'),
                onPressed: () {
                  final f = repo.randomUnread();
                  if (f != null) openFatwa(context, f);
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: _CloudSections()),
          const SliverToBoxAdapter(child: _Counts()),

          // ------------------------------------------------ للقراءة
          const SliverToBoxAdapter(child: _MostRead()),
          const SliverToBoxAdapter(child: _MostSearched()),

          // ------------------------------------------------ للمشاهدة والمتابعة
          if (_recs.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _SectionTitle('التسجيلات الصوتية',
                  action: 'الكل',
                  onAction: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const RecordingsScreen()))),
            ),
            SliverToBoxAdapter(
              child: _AutoRow(
                height: 138,
                step: 222,
                gap: 10,
                itemCount: math.min(20, _recs.length),
                itemBuilder: (context, i) => _RecordingCard(rec: _recs[i]),
              ),
            ),
          ],
          SliverToBoxAdapter(
            child: SoftTile(
              icon: Icons.headphones_rounded,
              color: Tint.purple,
              title: 'الدروس والتسجيلات الصوتية',
              subtitle: 'سلاسل الدروس وتسجيلات الشيخ',
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AudioLibraryScreen())),
            ),
          ),
          if (repo.videos.isEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionTitle('المرئيات'),
                  SoftTile(
                    icon: Icons.play_arrow_rounded,
                    color: Tint.rose,
                    title: 'مقاطع الشيخ المرئية',
                    subtitle: 'افتح قناة الشيخ في يوتيوب',
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VideosScreen())),
                  ),
                ],
              ),
            ),
          if (repo.videos.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _SectionTitle('أحدث المرئيات',
                  action: 'الكل',
                  onAction: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const VideosScreen()))),
            ),
            SliverToBoxAdapter(
              child: _VideoStrip(videos: repo.videos.take(8).toList()),
            ),
          ],
          // «الأسئلة»: today's question and a button to the section, after the videos.
          const SliverToBoxAdapter(child: TourHomeCard()),
          const SliverToBoxAdapter(child: QuizHomeStrip()),
          // The newest answers and recordings, under the challenges.
          SliverToBoxAdapter(child: _LatestBoard(recordings: _recs)),
          const SliverToBoxAdapter(child: HomeAnnouncement(place: 'bottom')),

          // ------------------------------------------------ تصفّح المكتبة
          if (!repo.fullyLoaded)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  children: [
                    LinearProgressIndicator(minHeight: 3),
                    SizedBox(height: 6),
                    Text('جارٍ تحميل بقية المكتبة…', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ),
            ),
          // Answers, articles, books and scholars, one after another, as far as the reader scrolls.
          SliverList.builder(
            itemCount: _feedFor(repo).length,
            itemBuilder: (context, i) {
              final item = _feedFor(repo)[i];
              final Widget tile = item is Fatwa
                  ? FatwaTile(fatwa: item)
                  : item is Book
                      ? _BookRow(book: item)
                      : item is TrustedScholar
                          ? _ScholarRow(scholar: item)
                          : item is Recording
                              ? _RecordingRow(rec: item)
                              : const SizedBox.shrink();
              // Cards between the items, spread out: prayer, Quran, adhkar, zakat, «صفحتي».
              final Widget? extra = switch (i) {
                10 => PrayerSkyCard(onTap: () => openPrayer(context)),
                30 => const _QuranPromo(),
                40 => _Promo(
                    icon: Icons.spa_outlined,
                    title: 'الأذكار',
                    subtitle: 'مختصر الأذكار للشيخ، وعدّاد التسبيح',
                    colors: const [Tint.green],
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdhkarScreen())),
                  ),
                55 when Cloud.instance.zakatOn => _Promo(
                    icon: Icons.calculate_outlined,
                    title: 'حاسبة الزكاة',
                    subtitle: 'احسب زكاة مالك وذهبك بسهولة',
                    colors: const [Tint.orange],
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ZakatScreen())),
                  ),
                70 => _Promo(
                    icon: Icons.dashboard_outlined,
                    title: 'صفحتي',
                    subtitle: 'نقاطك وأوسمتك وما قرأته هذا الشهر',
                    colors: const [Tint.blue],
                    onTap: () => openDashboard(context),
                  ),
                _ => null,
              };
              if (extra == null) return tile;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 4), child: extra),
                tile,
              ]);
            },
          ),
          SliverToBoxAdapter(child: SizedBox(height: 24 + barRoom(context))),
        ],
        ),
      ),
          // The sheikh's «+», on the other side from the «back to top» arrow.
          PositionedDirectional(bottom: 16 + barRoom(context), end: 16, child: const ComposeFab()),
          // Back to the top, once the reader has gone far down.
          if (_showTop)
            PositionedDirectional(
              bottom: 16 + barRoom(context),
              start: 16,
              child: Pulse(child: Material(
                color: Pal.card(context),
                shape: const CircleBorder(),
                elevation: 6,
                shadowColor: Colors.black38,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () =>
                      _home.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic),
                  child: Padding(
                    padding: const EdgeInsets.all(11),
                    child: Icon(Icons.keyboard_arrow_up_rounded, color: Pal.accent(context), size: 28),
                  ),
                ),
              )),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenMore;
  const _Header({required this.onOpenSearch, required this.onOpenMore});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colorScheme.onSurface;
    final soft = ink.withValues(alpha: 0.5);
    // A large title on the plain page, as in the phone's own apps.
    return Padding(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .12), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: ClipOval(child: AppLogo(size: 44)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ابن الشابرة',
                      style: TextStyle(fontFamily: 'Tajawal', color: ink, fontSize: 27, fontWeight: FontWeight.w800, height: 1.2)),
                  Text('الشيخ قايد بن غانم الشابرة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'Tajawal', color: soft, fontSize: 13.5, fontWeight: FontWeight.w600)),
                ]),
              ),
              _RoundBtn(
                icon: dark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
                tip: dark ? 'الوضع الفاتح' : 'الوضع الداكن',
                onTap: () => repo.setThemeMode(dark ? ThemeMode.light : ThemeMode.dark),
              ),
              const SizedBox(width: 8),
              _RoundBtn(icon: Icons.grid_view_rounded, tip: 'المزيد', onTap: onOpenMore),
            ],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Pulse(
              low: .98,
              child: Material(
                color: Pal.card(context),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: onOpenSearch,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, color: soft, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('ابحث في الأجوبة والكتب والمقالات',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'Tajawal', color: soft, fontSize: 15.5)),
                        ),
                      ],
                    ),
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

/// A white round button at the top of the home page.
class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const _RoundBtn({required this.icon, required this.tip, required this.onTap});

  @override
  Widget build(BuildContext context) => Pulse(
        child: Material(
          color: Pal.card(context),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Tooltip(
              message: tip,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(icon, size: 22, color: Pal.ink(context).withValues(alpha: .8)),
              ),
            ),
          ),
        ),
      );
}

/// Announcement and series (from the online database).
class _CloudSections extends StatelessWidget {
  const _CloudSections();

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HomeAnnouncement(place: 'middle'),
          if (cloud.pinned.isNotEmpty) ...[
            const _SectionTitle('أجوبة مختارة'),
            for (final id in cloud.pinned.take(6))
              if (Repository.instance.findById(id) case final f?) FatwaTile(fatwa: f),
          ],
          if (cloud.tracks.isNotEmpty) ...[
            const _SectionTitle('مسارات التعلّم'),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: cloud.tracks.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final s = cloud.tracks[i];
                  return SizedBox(
                    width: 190,
                    child: Pulse(child: Card(
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => SeriesScreen(seriesId: s.id))),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(children: [
                                const Icon(Icons.route_outlined, color: kGold, size: 20),
                                const SizedBox(width: 6),
                                Text('${s.ids.where(Repository.instance.everRead.contains).length} من ${s.ids.length}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                              ]),
                              const SizedBox(height: 6),
                              Text(s.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    )),
                  );
                },
              ),
            ),
          ],
          if (cloud.plainSeries.isNotEmpty) ...[
            const _SectionTitle('سلاسل الأجوبة'),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: cloud.plainSeries.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final s = cloud.plainSeries[i];
                  return SizedBox(
                    width: 190,
                    child: Pulse(child: Card(
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => SeriesScreen(seriesId: s.id))),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(children: [
                                const Icon(Icons.collections_bookmark_outlined, color: kGold, size: 20),
                                const SizedBox(width: 6),
                                Text('${s.ids.length} جواب', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                              ]),
                              const SizedBox(height: 6),
                              Text(s.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    )),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContinueReading extends StatelessWidget {
  final Book book;
  const _ContinueReading({required this.book});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.auto_stories, color: kGold, size: 30),
            title: const Text('أكمل القراءة', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => openBook(context, book),
          ),
        ),
      );
}

class _FatwaOfDay extends StatelessWidget {
  final Fatwa fatwa;
  const _FatwaOfDay({required this.fatwa});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Pulse(child: Material(
        color: Pal.card(context),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => openFatwa(context, fatwa),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    SoftIcon(Icons.wb_sunny_rounded, Tint.orange, size: 28),
                    SizedBox(width: 8),
                    Text('جواب اليوم', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(fatwa.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, height: 1.5)),
                const SizedBox(height: 6),
                const Text('اضغط لقراءة الجواب', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      )),
    );
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String url;
  final String? note;
  final Color? color;
  const _Banner(
      {required this.icon, required this.title, required this.subtitle, required this.url, this.note, this.color});

  @override
  Widget build(BuildContext context) => SoftTile(
        icon: icon,
        color: color ?? Tint.brown,
        title: title,
        subtitle: note == null ? subtitle : '$subtitle\n$note',
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        trailing: Icon(Icons.download_rounded, color: Pal.accent(context)),
        onTap: () => openUrl(context, url),
      );
}

/// «آخر ما قرأت»: the last answer, book and mushaf page, each one tap away.
class _Resume extends StatefulWidget {
  const _Resume();

  @override
  State<_Resume> createState() => _ResumeState();
}

class _ResumeState extends State<_Resume> {
  int? _page;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _page = p.getInt('quranPage'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final f = repo.lastFatwaId.isEmpty ? null : repo.findById(repo.lastFatwaId);
    final book = kIsWeb ? null : repo.lastBook;
    if (f == null && book == null && _page == null) return const SizedBox.shrink();
    Widget chip(IconData icon, String text, VoidCallback onTap) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: ActionChip(
            avatar: Icon(icon, size: 18, color: Pal.accent(context)),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            onPressed: onTap,
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            const Center(
              child: Padding(
                padding: EdgeInsetsDirectional.only(end: 8),
                child: Text('أكمل:', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            if (f != null) chip(Icons.article_outlined, withoutSymbols(f.title), () => openFatwa(context, f)),
            if (_page != null)
              chip(Icons.auto_stories_outlined, 'المصحف · صفحة $_page',
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuranScreen()))),
            if (book != null)
              chip(Icons.menu_book_outlined, withoutSymbols(book.title),
                  () => openBook(context, book)),
          ],
        ),
      ),
    );
  }
}

/// The chapters as round buttons in one row.
class _ChapterStrip extends StatelessWidget {
  const _ChapterStrip();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _AutoRow(
          height: 96,
          step: 164,
          gap: 6,
          itemCount: repo.chapters.length,
          itemBuilder: (context, i) {
            final c = repo.chapters[i];
            return Pulse(child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChapterScreen(chapter: c))),
              child: SizedBox(
                width: 76,
                child: Column(
                  children: [
                    SoftIcon(chapterIcon(c.icon), _chapterTints[i % _chapterTints.length], size: 52),
                    const SizedBox(height: 5),
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    repo.newChapters.contains(c.id)
                        ? const Text('جديد', style: TextStyle(fontSize: 10.5, color: Tint.rose, fontWeight: FontWeight.bold))
                        : Text('${repo.countInChapter(c.id)}', style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
                  ],
                ),
              ),
            ));
          },
      ),
    );
  }
}

const _chapterTints = [Tint.brown, Tint.green, Tint.blue, Tint.purple, Tint.teal, Tint.orange, Tint.rose];

/// «آية اليوم»: one verse a day from the bundled mushaf; opens its page.
class _DailyVerse extends StatelessWidget {
  const _DailyVerse();

  @override
  Widget build(BuildContext context) => FutureBuilder<QuranData>(
        future: QuranData.load(),
        builder: (context, snap) {
          final q = snap.data;
          if (q == null) return const SizedBox.shrink();
          final day = DateTime.now().difference(DateTime(2024)).inDays;
          var i = (day * 2459) % q.verses.length;
          // A verse of a fitting length for a small card.
          for (var n = 0; n < 60; n++) {
            final len = q.words(i).length;
            if (len >= 40 && len <= 220) break;
            i = (i + 1) % q.verses.length;
          }
          final (s, v) = q.at(i);
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Pulse(child: Card(
              margin: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => QuranScreen(openAt: i))),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.auto_stories_outlined, color: kGold, size: 18),
                        SizedBox(width: 6),
                        Text('آية اليوم', style: TextStyle(color: kGoldChip, fontWeight: FontWeight.bold)),
                      ]),
                      const SizedBox(height: 6),
                      Text(q.words(i),
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(fontFamily: 'UthmanicHafs', fontSize: 21, height: 1.9)),
                      const SizedBox(height: 4),
                      Text('سورة ${q.names[s - 1]} · الآية ${QuranData.digits(v)}',
                          style: const TextStyle(color: Colors.grey, fontSize: 12.5)),
                    ],
                  ),
                ),
              ),
            )),
          );
        },
      );
}

/// What the library holds, in one line of numbers.
class _Counts extends StatelessWidget {
  const _Counts();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final answers = repo.fatwas.where((f) => f.question.isNotEmpty).length;
    Widget cell(String n, String label) => Expanded(
          child: Column(
            children: [
              Text(n, style: TextStyle(fontFamily: 'Tajawal', fontSize: 20, fontWeight: FontWeight.w800, color: Pal.accent(context))),
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: calmCard(context, radius: 22),
        child: Row(
          children: [
            cell('$answers', 'جواباً'),
            cell('${repo.fatwas.length - answers}', 'مقالاً'),
            cell('${repo.books.length}', 'كتاباً'),
            cell('${repo.videos.length}', 'مرئياً'),
          ],
        ),
      ),
    );
  }
}

/// The three answers people read most.
class _MostRead extends StatefulWidget {
  const _MostRead();

  @override
  State<_MostRead> createState() => _MostReadState();
}

class _MostReadState extends State<_MostRead> {
  late final Future<List<(String, int)>> _load = Cloud.instance.mostRead(limit: 15);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<(String, int)>>(
        future: _load,
        builder: (context, snap) {
          final repo = Repository.instance;
          final list = [
            for (final e in snap.data ?? const <(String, int)>[])
              if (repo.findById(e.$1) != null) repo.findById(e.$1)!,
          ].take(3).toList();
          if (snap.connectionState == ConnectionState.waiting) {
            return const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionTitle('الأكثر قراءة'),
              SkeletonTile(),
              SkeletonTile(),
            ]);
          }
          if (list.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionTitle('الأكثر قراءة'),
              for (final f in list) FatwaTile(fatwa: f),
            ],
          );
        },
      );
}

/// A book among the answers of the long list.
class _BookRow extends StatelessWidget {
  final Book book;
  const _BookRow({required this.book});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
        child: SoftTile(
          icon: Icons.menu_book_rounded,
          color: Tint.brown,
          title: book.title,
          subtitle: 'من كتب الشيخ',
          onTap: () => openBook(context, book),
        ),
      );
}

/// A trusted scholar's short biography among the answers of the long list.
class _ScholarRow extends StatelessWidget {
  final TrustedScholar scholar;
  const _ScholarRow({required this.scholar});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Pulse(child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScholarPage(scholar: scholar))),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.person_outline, color: kGold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('من سيرة ${scholar.name}',
                          style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                    const Icon(Icons.chevron_left),
                  ]),
                  const SizedBox(height: 6),
                  Text(scholar.bio, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.8)),
                ],
              ),
            ),
          ),
        )),
      );
}

/// The newest videos in a row that moves by itself, and by the finger.
class _VideoStrip extends StatefulWidget {
  final List<Video> videos;
  const _VideoStrip({required this.videos});

  @override
  State<_VideoStrip> createState() => _VideoStripState();
}

class _VideoStripState extends State<_VideoStrip> {
  @override
  Widget build(BuildContext context) => _AutoRow(
        height: 215,
        step: 250,
        gap: 10,
        itemCount: widget.videos.length,
        itemBuilder: (context, i) =>
            Align(alignment: Alignment.topCenter, child: VideoCard(video: widget.videos[i], width: 240)),
      );
}

/// A row that moves right and left by itself every few seconds, and by the finger.
class _AutoRow extends StatefulWidget {
  final double height;
  final double step;
  final double gap;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  const _AutoRow(
      {required this.height,
      required this.step,
      required this.gap,
      required this.itemCount,
      required this.itemBuilder});

  @override
  State<_AutoRow> createState() => _AutoRowState();
}

class _AutoRowState extends State<_AutoRow> {
  final _scroll = ScrollController();
  Timer? _timer;
  bool _forward = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.maxScrollExtent <= 0 || p.isScrollingNotifier.value) return;
      if (p.pixels >= p.maxScrollExtent - 4) _forward = false;
      if (p.pixels <= 4) _forward = true;
      final next = (p.pixels + (_forward ? widget.step : -widget.step)).clamp(0.0, p.maxScrollExtent);
      _scroll.animateTo(next, duration: const Duration(milliseconds: 700), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: widget.height,
        child: ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: widget.itemCount,
          separatorBuilder: (_, __) => SizedBox(width: widget.gap),
          itemBuilder: widget.itemBuilder,
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const _SectionTitle(this.text, {this.action, this.onAction});

  @override
  Widget build(BuildContext context) => SoftHeader(text, action: action, onAction: onAction);
}


/// Today's Hijri date, a greeting on Ramadan and the Eids, and the
/// reader's daily reading with their streak.
class _TodayStrip extends StatelessWidget {
  final VoidCallback onSetWird;
  const _TodayStrip({required this.onSetWird});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final today = Hijri.from(DateTime.now());
    final greeting = today.greeting;
    final target = repo.wirdTarget;
    final done = repo.readToday;
    final streak = repo.streak;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (greeting != null)
            Card(
              color: kGold.withValues(alpha: 0.16),
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.celebration_outlined, color: kGoldChip),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(greeting,
                        style: const TextStyle(fontWeight: FontWeight.bold, height: 1.7, color: kGoldChip)),
                  ),
                ]),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: target == 0 ? onSetWird : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      const Icon(Icons.calendar_month_outlined, size: 18, color: kGold),
                      const SizedBox(width: 6),
                      Expanded(child: Text('$today', style: const TextStyle(fontWeight: FontWeight.w600))),
                      if (streak > 0) ...[
                        const Icon(Icons.local_fire_department, size: 18, color: Colors.deepOrange),
                        Text(' $streak ${streak == 1 ? 'يوم' : streak == 2 ? 'يومان' : streak <= 10 ? 'أيام' : 'يوماً'} متتالية',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ]),
                    const SizedBox(height: 8),
                    if (target == 0)
                      const Text('اجعل لك وِرداً يومياً من الأجوبة: اضغط هنا ثم اختره من الإعدادات.',
                          style: TextStyle(color: Colors.grey, fontSize: 13))
                    else ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(value: (done / target).clamp(0.0, 1.0), minHeight: 7),
                      ),
                      const SizedBox(height: 6),
                      Text(
                          done >= target
                              ? 'أتممت وِرد اليوم ✅ ($done من $target)'
                              : 'وِرد اليوم: قرأت $done من $target',
                          style: const TextStyle(color: Colors.grey, fontSize: 13)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// «الأكثر بحثاً هذا الأسبوع»: answers people reached most through search.
class _MostSearched extends StatefulWidget {
  const _MostSearched();

  @override
  State<_MostSearched> createState() => _MostSearchedState();
}

class _MostSearchedState extends State<_MostSearched> {
  List<Fatwa> _items = [];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), _load);
  }

  Future<void> _load() async {
    final ids = await Cloud.instance.mostSearched();
    final repo = Repository.instance;
    final items = [
      for (final id in ids)
        if (repo.findById(id) != null) repo.findById(id)!,
    ];
    if (mounted && items.length >= 3) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final repo = Repository.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('الأكثر بحثاً هذا الأسبوع'),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final f = _items[i];
              return SizedBox(
                width: 240,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => openFatwa(context, f),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.trending_up, size: 16, color: kGold),
                            const SizedBox(width: 4),
                            Text(repo.chapterName(f.chapter),
                                style: const TextStyle(color: kGoldChip, fontSize: 12)),
                          ]),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(f.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(height: 1.6, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}


/// «أحدث ما نُشر»: the newest answers and recordings in one moving row.
class _LatestBoard extends StatelessWidget {
  final List<Recording> recordings;
  const _LatestBoard({required this.recordings});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final answers = repo.latest().take(8).toList();
    final recs = recordings.take(8).toList();
    // One answer, one recording, in turn.
    final items = <Object>[];
    for (var i = 0; i < math.max(answers.length, recs.length); i++) {
      if (i < answers.length) items.add(answers[i]);
      if (i < recs.length) items.add(recs[i]);
    }
    if (items.isEmpty) return const SizedBox.shrink();
    final accent = Pal.accent(context);
    final ink = Pal.ink(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      padding: const EdgeInsets.only(top: 12, bottom: 14),
      decoration: calmCard(context, radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => LatestScreen(recordings: recordings))),
            child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Row(children: [
              const SoftIcon(Icons.campaign_rounded, Tint.rose, size: 32),
              const SizedBox(width: 10),
              Text('أحدث ما نُشر',
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
              const Spacer(),
              Text('عرض الكل',
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 14, fontWeight: FontWeight.bold, color: accent)),
              Icon(Icons.chevron_left_rounded, color: accent),
            ]),
          ),
          ),
          const SizedBox(height: 10),
          _AutoRow(
            height: 128,
            step: 232,
            gap: 10,
            itemCount: items.length,
            itemBuilder: (context, i) {
              final it = items[i];
              final rec = it is Recording ? it : null;
              final ans = it is Fatwa ? it : null;
              final isRec = rec != null;
              final title = rec?.title ?? ans!.title;
              final sub = rec != null
                  ? [if (rec.dur.isNotEmpty) '⏱ ${rec.dur}', rec.date].join('  ·  ')
                  : '${repo.chapterName(ans!.chapter)} · ${Hijri.parse(ans.date) ?? ans.date}';
              return SizedBox(
                width: 222,
                child: Material(
                  color: Pal.dark(context) ? Colors.white.withValues(alpha: .07) : const Color(0xFFF4F4F7),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => rec != null ? openRecording(context, rec) : openFatwa(context, ans!),
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(isRec ? Icons.headphones_rounded : Icons.article_outlined,
                                color: isRec ? Tint.purple : Tint.brown, size: 17),
                            const SizedBox(width: 5),
                            Text(isRec ? 'تسجيل صوتي' : 'جواب',
                                style: TextStyle(
                                    color: isRec ? Tint.purple : Tint.brown, fontSize: 12, fontWeight: FontWeight.bold)),
                          ]),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: ink, height: 1.55, fontWeight: FontWeight.w600)),
                          ),
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: ink.withValues(alpha: 0.5), fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A recording in the moving row of «التسجيلات الصوتية».
class _RecordingCard extends StatelessWidget {
  final Recording rec;
  const _RecordingCard({required this.rec});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 212,
        child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => openRecording(context, rec),
            child: Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: kGold.withValues(alpha: 0.2),
                      child: Icon(rec.playable ? Icons.play_arrow : Icons.send_outlined, color: kGoldChip, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text([if (rec.dur.isNotEmpty) rec.dur, rec.date].join('  ·  '),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kGoldChip, fontSize: 12)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(rec.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// A recording between the answers of the long list.
class _RecordingRow extends StatelessWidget {
  final Recording rec;
  const _RecordingRow({required this.rec});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: SoftIcon(rec.playable ? Icons.play_arrow_rounded : Icons.send_rounded, Tint.purple, size: 42),
          title: Text(rec.title,
              maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.55, fontWeight: FontWeight.w600)),
          subtitle: Text(
            ['تسجيل صوتي', if (rec.by.isNotEmpty) rec.by, if (rec.dur.isNotEmpty) rec.dur].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => openRecording(context, rec),
        ),
      );
}


/// A card between the items of the long list: a white row with a soft icon square.
class _Promo extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final List<Color> colors;
  final VoidCallback onTap;
  const _Promo({required this.icon, required this.title, required this.subtitle, required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) => SoftTile(
        icon: icon,
        color: colors.first,
        title: title,
        subtitle: subtitle,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        onTap: onTap,
      );
}

/// «المصحف», with «أكمل من صفحة …» when the reader has a page.
class _QuranPromo extends StatelessWidget {
  const _QuranPromo();

  @override
  Widget build(BuildContext context) => FutureBuilder<SharedPreferences>(
        future: SharedPreferences.getInstance(),
        builder: (context, snap) {
          final page = snap.data?.getInt('quranPage');
          return SoftTile(
            icon: Icons.auto_stories_rounded,
            color: Tint.brown,
            title: 'المصحف',
            subtitle: page == null ? 'مصحف المدينة برواية حفص، بلا إنترنت' : 'أكمل من صفحة $page',
            margin: const EdgeInsets.symmetric(horizontal: 12),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuranScreen())),
          );
        },
      );
}


/// «أحدث منشورات القناة» at the top of the home page, in its first look
/// (plain cards), moving by itself one card at a time, with «المزيد».
class _ChannelPanel extends StatefulWidget {
  final List<ChannelPost> posts;
  const _ChannelPanel({required this.posts});

  @override
  State<_ChannelPanel> createState() => _ChannelPanelState();
}

class _ChannelPanelState extends State<_ChannelPanel> {
  static const _w = 250.0, _gap = 10.0;
  final _ctrl = ScrollController();
  Timer? _timer;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _next());
  }

  void _next() {
    if (!mounted || _touching || !_ctrl.hasClients) return;
    final max = _ctrl.position.maxScrollExtent;
    if (max <= 0) return;
    final to = _ctrl.offset + _w + _gap;
    if (to >= max + 1) {
      _ctrl.animateTo(0, duration: const Duration(milliseconds: 700), curve: Curves.easeInOut);
    } else {
      _ctrl.animateTo(to > max ? max : to, duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posts = widget.posts;
    final n = posts.length < 15 ? posts.length : 15;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionTitle('أحدث منشورات القناة',
          action: 'المزيد',
          onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChannelScreen()))),
      Listener(
        onPointerDown: (_) => _touching = true,
        onPointerUp: (_) => _touching = false,
        onPointerCancel: (_) => _touching = false,
        child: SizedBox(
          height: 150,
          child: ListView.separated(
            controller: _ctrl,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: n,
            separatorBuilder: (_, __) => const SizedBox(width: _gap),
            itemBuilder: (context, i) {
              final p = posts[i];
              return SizedBox(
                width: _w,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => openChannelPost(context, p),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(friendlyDate(p.date), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Text(withShortLinks(p.text),
                              maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.7)),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ]);
  }
}
