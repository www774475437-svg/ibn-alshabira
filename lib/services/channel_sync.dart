import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';

/// Keeps the channel's posts inside the app equal to the channel itself,
/// without a new version: the site publishes a short mark for every post
/// (sync.json) and the posts in small files (sync/<n>.json). This copy
/// compares the marks with its own, downloads only the files that hold a
/// new or corrected post, and drops what the sheikh deleted. Everything is
/// kept on the phone, so it stays when there is no internet.
class ChannelSync {
  static const _every = Duration(minutes: 60);
  static bool _busy = false;
  static bool _loaded = false;

  /// The mark of every post this copy holds now.
  static Map<String, String> _marks = {};

  /// Posts that arrived after this copy was built, by post number.
  static Map<String, dynamic> _f = {}, _c = {};
  static Set<int> _del = {};

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/channel_sync.json');

  /// What was kept last time, shown at once (works offline).
  static Future<void> restore() async {
    if (kIsWeb || _loaded) return;
    _loaded = true;
    try {
      final base = (jsonDecode(await rootBundle.loadString('assets/data/sync.json')) as Map)['h'] as Map;
      _marks = {for (final e in base.entries) '${e.key}': '${e.value}'};
    } catch (_) {}
    if (_marks.isEmpty) return;
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final s = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      // A newer version of the app carries newer posts than what was kept.
      if (s['build'] != AppConfig.buildNumber) {
        await file.delete();
        return;
      }
      _f = Map<String, dynamic>.from(s['f'] as Map? ?? {});
      _c = Map<String, dynamic>.from(s['c'] as Map? ?? {});
      _del = {for (final e in (s['del'] as List? ?? [])) (e as num).toInt()};
      for (final e in (s['h'] as Map? ?? {}).entries) {
        _marks['${e.key}'] = '${e.value}';
      }
      for (final id in _del) {
        _marks.remove('$id');
      }
      Repository.instance.applyChannelSync(
        _del,
        [for (final e in _f.values) Fatwa.fromJson(Map<String, dynamic>.from(e as Map))],
        [for (final e in _c.values) ChannelPost.fromJson(Map<String, dynamic>.from(e as Map))],
      );
    } catch (e) {
      debugPrint('channel sync restore: $e');
    }
  }

  static Future<void> _save() async {
    final changed = {..._f.keys, ..._c.keys};
    await (await _file()).writeAsString(jsonEncode({
      'build': AppConfig.buildNumber,
      'f': _f,
      'c': _c,
      'del': _del.toList(),
      'h': {for (final k in changed) k: _marks[k]},
    }));
  }

  static Future<dynamic> _get(String path) async {
    for (final base in [
      AppConfig.siteUrl,
      'https://raw.githubusercontent.com/${AppConfig.owner}/${AppConfig.repo}/gh-pages/',
    ]) {
      try {
        final res = await http.get(Uri.parse('$base$path')).timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) return jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}
    }
    return null;
  }

  static Future<void> run({bool force = false}) async {
    if (kIsWeb || _busy) return;
    _busy = true;
    try {
      await restore();
      if (_marks.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (!force && now - (prefs.getInt('channelSyncAt') ?? 0) < _every.inMilliseconds) return;
      final remote = await _get('assets/assets/data/sync.json');
      if (remote is! Map || remote['h'] is! Map) return;
      final rh = {for (final e in (remote['h'] as Map).entries) '${e.key}': '${e.value}'};
      if (rh.length < 50) return;
      final changed = {for (final e in rh.entries) if (_marks[e.key] != e.value) e.key};
      // Deleted posts count only when the site read the whole channel, and
      // never many at once: that would be a reading fault, not the sheikh.
      var deleted = remote['ok'] == true ? [for (final k in _marks.keys) if (!rh.containsKey(k)) k] : <String>[];
      if (deleted.length > 40) deleted = [];
      await prefs.setInt('channelSyncAt', now);
      // Nearly everything differs: the site changed its form; a new version brings it.
      if (changed.length > 1500) return;
      if (changed.isEmpty && deleted.isEmpty) return;

      final files = {for (final k in changed) (int.tryParse(k) ?? 0) ~/ 100}.toList()..sort((a, b) => b.compareTo(a));
      final newF = <Fatwa>[];
      final newC = <ChannelPost>[];
      for (final n in files.take(25)) {
        final chunk = await _get('sync/$n.json');
        if (chunk is! Map) continue;
        for (final e in (chunk['f'] as List? ?? [])) {
          final m = Map<String, dynamic>.from(e as Map);
          final k = '${m['id']}'.replaceFirst('tg-', '');
          if (!changed.contains(k)) continue;
          newF.add(Fatwa.fromJson(m));
          _f[k] = m;
          _c.remove(k);
          _marks[k] = rh[k]!;
        }
        for (final e in (chunk['c'] as List? ?? [])) {
          final m = Map<String, dynamic>.from(e as Map);
          final k = '${m['id']}';
          if (!changed.contains(k)) continue;
          newC.add(ChannelPost.fromJson(m));
          _c[k] = m;
          _f.remove(k);
          _marks[k] = rh[k]!;
        }
      }
      final gone = <int>{};
      for (final k in deleted) {
        final id = int.tryParse(k);
        if (id == null) continue;
        gone.add(id);
        _marks.remove(k);
        _f.remove(k);
        _c.remove(k);
      }
      _del.addAll(gone);
      _del.removeWhere((id) => _f.containsKey('$id') || _c.containsKey('$id'));
      Repository.instance.applyChannelSync(gone, newF, newC);
      await _save();
    } catch (e) {
      debugPrint('channel sync: $e');
    } finally {
      _busy = false;
    }
  }
}
