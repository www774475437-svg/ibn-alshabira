#!/usr/bin/env python3
"""Builds the search bot's index: every recording of the sheikh with its
written-out text by the minute, and his articles (channel and site).

  python3 bot_index.py <media dir> <tr dir> <tg dir> <fatwas.json> <have.json> <out.sql>

`have.json` is what the database already holds ([{id, n, h}, ...]); only what
is new or changed is written to `out.sql`, so each run adds little.
"""
import hashlib
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tafreegh_common as T  # noqa: E402

CHAPTERS = {'aqeedah': 'العقيدة', 'manhaj': 'المنهج والردود', 'taharah': 'الطهارة', 'salah': 'الصلاة',
            'zakah': 'الزكاة', 'siyam': 'الصيام', 'hajj': 'الحج', 'muamalat': 'المعاملات', 'nikah': 'النكاح',
            'akhlaq': 'الأخلاق والآداب', 'mawaiz': 'المواعظ والرقائق', 'mutafarriq': 'متفرقات'}

CHUNK = 1500   # letters of text in one searchable piece
SPAN = 2000    # piece numbers kept for one item

_MARKS = re.compile('[ؐ-ًؚ-ٰٟۖ-ۭـ]')
_OTHER = re.compile('[^0-9a-zء-ي]+')
_ARTICLE = re.compile('^(?:[وفبكل]?ال|لل)(?=.{3})')
_DIGITS = str.maketrans('٠١٢٣٤٥٦٧٨٩', '0123456789')


def words(text):
    """The same shaping of words as in bot/worker.js (norm)."""
    t = _MARKS.sub('', (text or '').lower()).translate(_DIGITS)
    t = re.sub('[أإآٱ]', 'ا', t)
    t = t.replace('ى', 'ي').replace('ة', 'ه')
    t = t.replace('ؤ', 'و').replace('ئ', 'ي')
    out = []
    for w in _OTHER.sub(' ', t).split():
        out.append(_ARTICLE.sub('', w))
    return ' '.join(out)


def q(v):
    if v is None:
        return 'NULL'
    if isinstance(v, int):
        return str(v)
    # One statement per line, so the file can be cut into parts by lines.
    s = str(v).replace("'", "''").replace('\r', '')
    if '\n' not in s:
        return "'" + s + "'"
    return "replace('" + s.replace('\n', '\u2424') + "',char(9252),char(10))"


def audio_items(media_dir, tr_dir, sent):
    for it in T.items(media_dir):
        path = T.path_of(tr_dir, it)
        data = None
        if os.path.exists(path):
            with open(path, encoding='utf-8') as f:
                data = json.load(f)
            if data.get('part'):
                data = None
        pieces, buf, size, start = [], [], 0, 0
        for sec, text in (data or {}).get('s', []):
            text = text.strip()
            if not text:
                continue
            if not buf:
                start = int(sec)
            buf.append([int(sec), text])
            size += len(text)
            if size >= CHUNK:
                pieces.append((start, json.dumps(buf, ensure_ascii=False, separators=(',', ':')),
                               ' '.join(x[1] for x in buf)))
                buf, size = [], 0
        if buf:
            pieces.append((start, json.dumps(buf, ensure_ascii=False, separators=(',', ':')),
                           ' '.join(x[1] for x in buf)))
        ids = sent.get(it['name']) or [None, None]
        yield {
            'id': it['name'], 'kind': 'a', 'title': it['title'], 'sec': 'صوتيات الشيخ',
            'url': 'https://t.me/QaidSandVe/%s' % it['id'],
            'dur': int((data or {}).get('sec', 0)), 'a': ids[0], 'd': ids[1] if len(ids) > 1 else None,
            'date': it.get('date', ''), 'pieces': pieces,
        }


def split_text(text):
    pieces, buf = [], ''
    for para in re.split(r'\n\s*\n', text):
        para = para.strip()
        while len(para) > CHUNK * 2:
            cut = para.rfind(' ', 0, CHUNK * 2)
            cut = cut if cut > 0 else CHUNK * 2
            pieces.append(para[:cut])
            para = para[cut:].strip()
        if buf and len(buf) + len(para) > CHUNK:
            pieces.append(buf)
            buf = ''
        buf = (buf + '\n\n' + para).strip()
    if buf:
        pieces.append(buf)
    return pieces


def article_items(fatwas):
    seen = set()
    rows = []
    if os.path.exists(fatwas):
        with open(fatwas, encoding='utf-8') as f:
            for x in json.load(f):
                if str(x.get('id', '')).startswith('sample'):
                    continue
                body = ((x.get('question') or '') + '\n\n' + (x.get('answer') or '')).strip()
                rows.append(('p', str(x['id']), x.get('title') or '', CHAPTERS.get(x.get('chapter'), 'متفرقات'),
                             body, x.get('date') or '', x.get('source') or ''))
    for kind, id_, title, sec, body, date, src in rows:
        key = hashlib.md5(words(body)[:2500].encode()).hexdigest()
        if not body or key in seen:
            continue
        seen.add(key)
        yield {
            'id': id_, 'kind': kind, 'title': title.strip('* \n'), 'sec': sec, 'url': src, 'dur': 0,
            'a': None, 'd': None, 'date': date,
            'pieces': [(i, p, p) for i, p in enumerate(split_text(body))],
        }


def book_items(books_dir):
    """The sheikh's books: books.json and <drive id>.txt (from pdftotext)."""
    if not books_dir or not os.path.exists(os.path.join(books_dir, 'books.json')):
        return
    with open(os.path.join(books_dir, 'books.json'), encoding='utf-8') as f:
        books = json.load(f)
    for b in books:
        path = os.path.join(books_dir, b['id'] + '.txt')
        if not os.path.exists(path):
            continue
        with open(path, encoding='utf-8', errors='ignore') as f:
            body = f.read().replace('\f', '\n\n')
        body = re.sub('[\u200e\u200f\u202a-\u202e\u2066-\u2069\uf000-\uf8ff]', '', body)
        # Some PDFs keep a fatha in place of each space between words.
        fat, sp = body.count('\u064e'), body.count(' ')
        if fat > sp * 0.4:
            body = re.sub('(?<=\\S)\u064e+(?=\\S)', ' ', body)
        body = re.sub(r'[ \t]+', ' ', body)
        body = re.sub(r'\n\s*\n\s*(\n\s*)+', '\n\n', body).strip()
        if len(words(body)) < 200:   # a scanned book without text
            continue
        yield {
            'id': 'k' + b['id'], 'kind': 'k', 'title': b['title'], 'sec': 'كتب الشيخ',
            'url': 'https://drive.google.com/file/d/%s/view' % b['id'], 'dur': 0,
            'a': None, 'd': None, 'date': '',
            'pieces': [(i, p, p) for i, p in enumerate(split_text(body))],
        }


SCHOLARS = ('الحجوري', 'الحمادي', 'الزعكري', 'القدسي', 'القدسـي', 'الحضرمي', 'الخولاني', 'العماد', 'الحوباني')


def groups(media_dir):
    """The series and kinds of recordings shown as tabs in the bot: [[name, [ids]]]."""
    with open(os.path.join(media_dir, 'recordings.json'), encoding='utf-8') as f:
        recs = sorted(json.load(f).get('items', []), key=lambda x: x['id'])
    rules = [
        ('📗 دروس كلمة التوحيد', lambda t, b, x: t.startswith('دروس كلمة التوحيد') or
         (t.startswith('المقدمة') and 'الدرس الأول' in t and 'الشابرة' in b)),
        ('📘 شرح كتاب التعالم', lambda t, b, x: 'التعالم' in t and t.startswith('شرح')),
        ('📙 كتاب الإيمان من صحيح البخاري', lambda t, b, x: 'كتاب الإيمان في صحيح البخاري' in t),
        ('📕 أصول السنة', lambda t, b, x: 'اصول السنة' in t or 'أصول السنة' in t),
        ('📒 رياض الصالحين (إلقاء حمد الدريهم)', lambda t, b, x: 'حمد الدريهم' in b),
        ('🧳 الرحلات الدعوية', lambda t, b, x: 'الرحلة' in t and ('الدعوية' in t or 'العلمية' in t)),
        ('🏅 التزكيات والثناء', lambda t, b, x: bool(re.search(r'تزكي|\bثناء|يثني', t))),
        ('🗣 من كلام المشايخ', lambda t, b, x: any(w in b for w in SCHOLARS)),
        ('🎬 المرئيات', lambda t, b, x: x.get('k') == 'v'),
    ]
    out = []
    for name, ok in rules:
        ids = [str(x['id']) for x in recs if ok((x.get('t') or '').strip(), x.get('b') or '', x)]
        if ids:
            out.append([name, ids])
    return out


def main():
    media_dir, tr_dir, tg_dir, fatwas, have_path, out_path = sys.argv[1:7]
    sent = {}
    path = os.path.join(tg_dir, 'sent.json')
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            state = json.load(f)
        sent = state.get('sent', {})
    chat = os.environ.get('CHANNEL', '').strip() or '-1005984103215'
    have = {}
    if os.path.exists(have_path):
        with open(have_path, encoding='utf-8') as f:
            have = {r['id']: r for r in json.load(f)}
    top = max([int(r['n']) for r in have.values()] or [0])

    out, new, changed, same = [], 0, 0, 0
    live = set()
    for it in list(audio_items(media_dir, tr_dir, sent)) + list(article_items(fatwas)) + list(book_items(os.environ.get('BOOKS', ''))):
        live.add(it['id'])
        pieces = it.pop('pieces')[:SPAN - 1]
        h = hashlib.md5(json.dumps([it, pieces], ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:12]
        old = have.get(it['id'])
        if old and old.get('h') == h:
            same += 1
            continue
        if old:
            n = int(old['n'])
            changed += 1
            out += ['DELETE FROM ft WHERE rowid BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM chunk WHERE id BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM item WHERE n=%d;' % n]
        else:
            top += 1
            n = top
            new += 1
        out.append('INSERT INTO item(n,id,kind,title,sec,url,dur,a,d,date,pieces,h) VALUES(%s);' % ','.join(
            q(v) for v in (n, it['id'], it['kind'], it['title'], it['sec'], it['url'], it['dur'],
                           it['a'], it['d'], it['date'], len(pieces), h)))
        base = n * SPAN
        out.append('INSERT INTO chunk(id,item,at,raw) VALUES(%d,%d,-1,\'\');' % (base, n))
        out.append('INSERT INTO ft(rowid,t,b) VALUES(%d,%s,\'\');' % (base, q(words(it['title']))))
        for i, (at, raw, plain) in enumerate(pieces):
            out.append('INSERT INTO chunk(id,item,at,raw) VALUES(%d,%d,%d,%s);' % (base + 1 + i, n, at, q(raw)))
            out.append('INSERT INTO ft(rowid,t,b) VALUES(%d,\'\',%s);' % (base + 1 + i, q(words(plain))))
    gone = 0
    for id_, old in have.items():
        if id_ not in live:
            n = int(old['n'])
            gone += 1
            out += ['DELETE FROM ft WHERE rowid BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM chunk WHERE id BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM item WHERE n=%d;' % n]
    if chat:
        out.append("INSERT OR REPLACE INTO meta(k,v) VALUES('chat',%s);" % q(str(chat)))
    out.append("INSERT OR REPLACE INTO meta(k,v) VALUES('groups',%s);" % q(json.dumps(groups(media_dir), ensure_ascii=False)))
    with open(out_path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out) + '\n')
    print('new %d, changed %d, removed %d, same %d, lines %d' % (new, changed, gone, same, len(out)))


if __name__ == '__main__':
    main()
