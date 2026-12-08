import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_center.dart';
import '../theme.dart';
import 'quran_screen.dart' show QuranData;

const _index = 'https://raw.githubusercontent.com/www774475437-svg/smart-mushaf-store/main/hajuri/tafsir.json';
const _store = 'https://github.com/www774475437-svg/smart-mushaf-store/releases/download';

String _n(int v) => QuranData.digits(v);

/// The recorded lessons of «تفسير ابن كثير» by الشيخ يحيى بن علي الحجوري, sura by sura — the same
/// list «تبيان القرآن» uses, kept on the phone after the first opening.
class HajuriScreen extends StatefulWidget {
  const HajuriScreen({super.key});
  @override
  State<HajuriScreen> createState() => _HajuriScreenState();
}

class _HajuriScreenState extends State<HajuriScreen> {
  late Future<List<dynamic>> _f = _load();
  List<String>? _names;

  static Future<List<dynamic>> _load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final r = await http.get(Uri.parse(_index)).timeout(const Duration(seconds: 40));
      if (r.statusCode == 200) {
        final body = utf8.decode(r.bodyBytes);
        await p.setString('hajuriTafsir', body);
        return jsonDecode(body) as List;
      }
    } catch (_) {}
    final kept = p.getString('hajuriTafsir');
    if (kept != null) return jsonDecode(kept) as List;
    throw Exception('offline');
  }

  @override
  void initState() {
    super.initState();
    QuranData.load().then((q) => mounted ? setState(() => _names = q.names) : null);
  }

  String _name(Map e) {
    final s = (e['surah'] as num).toInt();
    if (s == 0) return '${e['title'] ?? 'مقدمة'}';
    final n = _names;
    return n == null ? 'السورة ${_n(s)}' : 'سورة ${n[s - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دروس الشيخ يحيى الحجوري')),
      body: FutureBuilder<List<dynamic>>(
        future: _f,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('تعذّر التحميل، تأكد من الإنترنت', style: TextStyle(fontFamily: kUiFont, fontSize: 16)),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => setState(() => _f = _load()), child: const Text('أعد المحاولة')),
              ]),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final all = [for (final e in snap.data!) e as Map];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 14),
                child: Text(
                    'دروس الشيخ يحيى بن علي الحجوري في شرح «تفسير القرآن العظيم» لابن كثير رَحِمَهُ الله، مرتبة على السور.',
                    style: TextStyle(fontFamily: kUiFont, height: 1.7, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
              _Group(children: [
                for (final e in all)
                  ListTile(
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .12),
                      child: Text(_n((e['surah'] as num).toInt()),
                          style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, color: Theme.of(context).colorScheme.primary)),
                    ),
                    title: Text(_name(e), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${_n((e['lessons'] as List).length)} درسًا'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => _Lessons(e: e, name: _name(e)))),
                  ),
              ]),
            ],
          );
        },
      ),
    );
  }
}

class _Lessons extends StatelessWidget {
  final Map e;
  final String name;
  const _Lessons({required this.e, required this.name});

  @override
  Widget build(BuildContext context) {
    final ls = [for (final l in e['lessons'] as List) l as Map];
    final accent = Theme.of(context).colorScheme.primary;
    final items = [
      for (var i = 0; i < ls.length; i++)
        AudioItem('$name • الدرس ${_n(i + 1)}', '${ls[i]['u']}', by: 'الشيخ يحيى الحجوري'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(name), actions: [
        IconButton(
          tooltip: 'تشغيل الكل',
          icon: const Icon(Icons.playlist_play_rounded),
          onPressed: () => AudioCenter.instance.playQueue(items, 0),
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          _Group(children: [
            for (var i = 0; i < ls.length; i++)
              ListTile(
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: accent.withValues(alpha: .12),
                  child: Text(_n(i + 1), style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, color: accent)),
                ),
                title: Text('${ls[i]['t'] ?? 'الدرس ${_n(i + 1)}'}',
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.6)),
                trailing: Icon(Icons.play_circle_outline_rounded, color: accent),
                onTap: () {
                  // the sheikh's site first; the kept copy if it does not answer
                  final backup =
                      '$_store/hajuri-tafsir-${(e['surah'] as num).toInt().toString().padLeft(3, '0')}/${ls[i]['id']}.mp3';
                  final list = [...items];
                  list[i] = AudioItem(items[i].title, ls[i]['u'] == null ? backup : items[i].url, by: items[i].by);
                  AudioCenter.instance.playQueue(list, i);
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('تشغيل الدرس ${_n(i + 1)}')));
                },
              ),
          ]),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .25 : .04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 62),
            children[i],
          ],
        ]),
      ),
    );
  }
}
