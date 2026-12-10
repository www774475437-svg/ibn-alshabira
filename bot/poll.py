#!/usr/bin/env python3
"""The search bot of sheikh Qaid bin Ghanim al-Shabira's recordings and answers
(Telegram), run from GitHub Actions with the bot's token alone.

  python3 poll.py <index.db> <minutes>

It asks Telegram for new messages (long polling) for <minutes>, then stops; the
ticker starts it again. The words are found in the SQLite index built by
tool/bot_index.py. The model that words answers is GitHub's own (GitHub Models,
with the built-in token); when it is not there, or fails, the bot still
searches and answers with the recordings and answers it found.
"""
import json
import os
import re
import sqlite3
import sys
import time
import urllib.request

TOKEN = os.environ['BOT_TOKEN'].strip()
GH = os.environ.get('GITHUB_TOKEN', '').strip()
MODEL = os.environ.get('MODEL', 'openai/gpt-4.1-mini')
API = f'https://api.telegram.org/bot{TOKEN}/'
SHEIKH = 'الشيخ قايد بن غانم الشابرة'

_MARKS = re.compile('[\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]')
_OTHER = re.compile('[^0-9a-zء-ي]+')
_ARTICLE = re.compile('^(?:[وفبكل]?ال|لل)(?=.{3})')
_DIGITS = str.maketrans('٠١٢٣٤٥٦٧٨٩', '0123456789')


def norm(text):
    t = _MARKS.sub('', (text or '').lower()).translate(_DIGITS)
    t = re.sub('[أإآٱ]', 'ا', t)
    t = t.replace('ى', 'ي').replace('ة', 'ه').replace('ؤ', 'و').replace('ئ', 'ي')
    return ' '.join(_ARTICLE.sub('', w) for w in _OTHER.sub(' ', t).split())


STOP = {norm(w) for w in (
    'في من على عن الى إلى ما هل هو هي هذا هذه ذلك التي الذي ان أن إن او أو ثم مع كل قد لا لم لن يا '
    'اريد أريد ابغى أبغى ابحث أبحث اعطني أعطني هات ارسل أرسل لي كلام شيخ شيخنا صوتيه مقاله تفريغ '
    'حول بخصوص موضوع قال قول ماذا كيف متى اين حكم رد ردود قايد شابره غانم').split()} - {''}
ICON = {'a': '🎧', 'p': '📝', 's': '📝'}


def clock(s):
    s = max(0, int(s or 0))
    h, m, x = s // 3600, s % 3600 // 60, s % 60
    return f'{h}:{m:02}:{x:02}' if h else f'{m:02}:{x:02}'


def cut(t, n):
    t = t or ''
    return t[:n - 1].rstrip() + '…' if len(t) > n else t


def bare(t):
    return re.sub('[ً-ٰٟـ]', '', t or '')


# ---- telegram -------------------------------------------------------------

def post(url, body, headers=None, timeout=70):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method='POST',
                                 headers={'content-type': 'application/json', **(headers or {})})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def tg(method, body, timeout=70):
    try:
        j = post(API + method, body, timeout=timeout)
    except urllib.error.HTTPError as e:
        try:
            j = json.loads(e.read())
        except Exception:
            j = {'ok': False, 'description': str(e)}
    except Exception as e:
        j = {'ok': False, 'description': str(e)}
    if not j.get('ok'):
        print('telegram', method, j.get('description'), flush=True)
        return None
    return j['result']


def say(chat, text, keys=None):
    body = {'chat_id': chat, 'text': text, 'disable_web_page_preview': True}
    if keys:
        body['reply_markup'] = {'inline_keyboard': keys}
    return tg('sendMessage', body)


def send_file(chat, name, data, caption):
    boundary = '----bot' + str(time.time()).replace('.', '')
    parts = []
    for k, v in (('chat_id', str(chat)), ('caption', caption)):
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    parts.append((f'--{boundary}\r\nContent-Disposition: form-data; name="document"; filename="{name}"\r\n'
                  'Content-Type: text/plain; charset=utf-8\r\n\r\n').encode() + data.encode() + b'\r\n')
    parts.append(f'--{boundary}--\r\n'.encode())
    req = urllib.request.Request(API + 'sendDocument', data=b''.join(parts), method='POST',
                                 headers={'content-type': f'multipart/form-data; boundary={boundary}'})
    try:
        urllib.request.urlopen(req, timeout=60).read()
    except Exception as e:
        print('document', e, flush=True)


# ---- the model ------------------------------------------------------------

AI_OK = bool(GH)


def llm(prompt, max_tokens=700):
    global AI_OK
    if not AI_OK:
        return ''
    try:
        j = post('https://models.github.ai/inference/chat/completions',
                 {'model': MODEL, 'messages': [{'role': 'user', 'content': prompt}],
                  'temperature': 0.2, 'max_tokens': max_tokens},
                 {'authorization': f'Bearer {GH}', 'accept': 'application/json'}, timeout=40)
        return j['choices'][0]['message']['content'] or ''
    except urllib.error.HTTPError as e:
        print('model', e.code, e.read()[:200], flush=True)
        if e.code in (401, 403):
            AI_OK = False  # no access: search on without it
    except Exception as e:
        print('model', e, flush=True)
    return ''


def ask(text):
    t = llm('شخص يبحث في دروس وأجوبة ومقالات شيخ سلفي يمني. حوّل طلبه إلى عبارات بحث قصيرة (كلمتان إلى أربع) '
            'يُحتمل أن ترد بلفظها في كلام الشيخ، بمرادفات وصيغ مختلفة. أعد مصفوفة JSON فيها أربع عبارات على الأكثر ولا شيء غيرها.\n'
            'الطلب: ' + text, 200)
    try:
        m = re.search(r'\[[\s\S]*\]', t)
        out = json.loads(m.group(0) if m else t)
        return [x for x in out if isinstance(x, str)][:4]
    except Exception:
        return []


# ---- search ---------------------------------------------------------------

DB = None


def tokens_of(text):
    allw = [w for w in norm(text).split() if len(w) > 1]
    kept = [w for w in allw if w not in STOP]
    return (kept or allw)[:8]


def matches(tokens):
    qs = []
    quoted = [f'"{t}"' for t in tokens]
    wide = [f'"{t}"*' if len(t) >= 4 else f'"{t}"' for t in tokens]
    if len(tokens) > 1:
        qs.append('"' + ' '.join(tokens) + '"')
    qs.append(' AND '.join(quoted))
    if wide != quoted:
        qs.append(' AND '.join(wide))
    if len(tokens) > 2:
        qs.append(f'NEAR({" ".join(quoted)}, 30)')
    if len(tokens) > 1:
        qs.append(' OR '.join(wide))
    return list(dict.fromkeys(qs))


def search(text, limit=8, alts=True):
    found = {}

    def run(tokens):
        for m in matches(tokens):
            if len(found) >= limit:
                return
            try:
                rows = DB.execute('SELECT ft.rowid, c.item, c.at FROM ft JOIN chunk c ON c.id = ft.rowid '
                                  'WHERE ft MATCH ? ORDER BY bm25(ft, 12.0, 1.0) LIMIT 80', (m,)).fetchall()
            except Exception as e:
                print('match', m, e, flush=True)
                rows = []
            for cid, n, at in rows:
                old = found.get(n)
                if not old:
                    if len(found) < limit:
                        found[n] = {'id': cid, 'at': at}
                elif old['at'] < 0 <= at and 'q' not in old:
                    old.update(id=cid, at=at, q=1)

    tokens = tokens_of(text)
    if not tokens:
        return []
    run(tokens)
    if alts and len(found) < limit:
        for other in ask(text):
            t = tokens_of(other)
            if t and t != tokens:
                run(t)
    out = []
    for n, f in found.items():
        r = DB.execute('SELECT n, id, kind, title, sec, dur, url, date FROM item WHERE n = ?', (n,)).fetchone()
        if r:
            out.append({'n': r[0], 'ref': r[1], 'kind': r[2], 'title': r[3], 'sec': r[4], 'dur': r[5],
                        'url': r[6], 'date': r[7], 'id': f['id'], 'at': f['at']})
    return out


def segs_of(raw):
    try:
        return json.loads(raw)
    except Exception:
        return []


def spot(raw, tokens):
    segs = segs_of(raw)
    best, score = -1, 0
    for i in range(len(segs)):
        near = norm(' '.join(s[1] for s in segs[i:i + 2]))
        n = sum(1 for t in tokens if t in near)
        if n > score:
            score, best = n, i
    if best < 0:
        return None
    return segs[best][0], ' '.join(s[1] for s in segs[best:best + 3])


def chunk(cid):
    r = DB.execute('SELECT raw FROM chunk WHERE id = ?', (cid,)).fetchone()
    return r[0] if r else None


def collect(q):
    hits = search(q, 10)
    out = []
    tokens = tokens_of(q)
    for h in hits[:10]:
        at, snippet = -1, ''
        if h['at'] >= 0:
            raw = chunk(h['id'])
            if raw:
                if h['kind'] == 'a':
                    s = spot(raw, tokens)
                    if s:
                        at, snippet = s
                else:
                    snippet = raw
        if not snippet and h['kind'] != 'a':
            r = DB.execute('SELECT raw FROM chunk WHERE item = ? AND at >= 0 ORDER BY id LIMIT 1', (h['n'],)).fetchone()
            snippet = r[0] if r else ''
        out.append({**h, 'at': at, 'text': cut(snippet, 420)})
    return out


def gather(q, hits):
    top = hits[:8]
    if not top:
        return ''
    t = llm('أنت تساعد طالب علم. أجب عن السؤال بالتفصيل بما ورد في المقاطع التالية من كلام ' + SHEIKH +
            ' فقط، دون إضافة حكم أو معلومة أو دليل من عندك.\n'
            '- إن لم تجب المقاطع عن السؤال فاكتب: لا جواب.\n'
            '- اذكر بعد كل جملة رقم المقطع الذي أخذتها منه بين قوسين مثل [2].\n'
            '- اكتب بالعربية الفصحى جواباً مفصّلاً مرتباً في فقرات، من ستة أسطر إلى خمسة عشر، بلا مقدمة ولا خاتمة، وانقل ألفاظ الشيخ وأدلته كما وردت.\n'
            'السؤال: ' + q + '\nالمقاطع:\n' +
            '\n\n'.join(f'[{i + 1}] {h["title"]}' + (f' (الدقيقة {clock(h["at"])})' if h['at'] >= 0 else '') + f': {h["text"]}'
                        for i, h in enumerate(top)), 1400).strip()
    return '' if not t or t.startswith('لا جواب') else t


# ---- what the bot sends -------------------------------------------------------

HELLO = ('السلام عليكم ورحمة الله وبركاته\n\n'
         'هذا بوت البحث بالذكاء الاصطناعي في أجوبة ودروس وصوتيات ' + SHEIKH + ' حفظه الله، من تطبيق «ابن الشابرة».\n\n'
         'اختر باباً من الأزرار، أو اكتب سؤالك أو ما تبحث عنه، مثل:\n• الرد على الصوفية\n• حكم صلاة الجماعة\n• ما حكم الاحتفال بالمولد؟\n\n'
         'فيجيبك من كلام الشيخ نفسه، وتظهر تحته الصوتيات والأجوبة المناسبة، ومع كل صوتية الدقيقة التي ورد فيها الكلام، فتختار: الصوتية، أو التفريغ، أو الاثنين معاً.\n\n'
         'تنبيه: الجمع والتفريغ آليّان وقد يقع فيهما خطأ، والمرجع كلام الشيخ نفسه.')

TOPICS = [
    ('🕌 العقيدة', 'العقيدة التوحيد'), ('📜 التوحيد والشرك', 'التوحيد الشرك'),
    ('🛡 الرد على الصوفية', 'الصوفية'), ('🛡 الرد على الرافضة', 'الرافضة الشيعة'),
    ('🛡 الحزبية والإخوان', 'الحزبية الإخوان'), ('🧭 المنهج', 'المنهج السلفي'),
    ('💧 الطهارة', 'الطهارة الوضوء'), ('🕋 الصلاة', 'الصلاة'),
    ('🌙 الصيام', 'الصيام رمضان'), ('💰 الزكاة', 'الزكاة'),
    ('🕋 الحج والعمرة', 'الحج العمرة'), ('🤝 المعاملات', 'البيع الربا المعاملات'),
    ('💍 النكاح والطلاق', 'النكاح الزواج الطلاق'), ('👩 المرأة', 'المرأة الحجاب'),
    ('🌿 الأخلاق والآداب', 'الأخلاق الآداب'), ('💧 المواعظ والرقائق', 'موعظة القلب الموت'),
    ('📅 البدع والمحدثات', 'البدعة المحدثات'), ('📖 القرآن والتفسير', 'القرآن تفسير'),
]


def topic_keys():
    return [[{'text': t[0], 'callback_data': f'm|{i + k}'} for k, t in enumerate(TOPICS[i:i + 2])]
            for i in range(0, len(TOPICS), 2)]


def is_question(t):
    return bool(re.search('[؟?]', t) or re.match(r'^(ما|ماذا|هل|كيف|لماذا|متى|أين|اين|حكم|من)\s', t.strip()))


def on_text(chat, text, label=None):
    if len(norm(text)) < 2:
        return say(chat, 'اكتب ما تبحث عنه، مثل: حكم الأضحية، أو: الرد على الرافضة.')
    tg('sendChatAction', {'chat_id': chat, 'action': 'typing'})
    hits = search(text)
    if not hits:
        return say(chat, f'لم أجد شيئًا عن «{cut(text, 80)}».\nجرّب كلمات أقل أو لفظًا آخر.')
    tokens = tokens_of(text)
    rows = []
    for h in hits:
        at = -1
        if h['kind'] == 'a' and h['at'] >= 0:
            raw = chunk(h['id'])
            s = raw and spot(raw, tokens)
            at = s[0] if s else h['at']
        tail = f' ⏱ {clock(at)}' if at >= 0 else ''
        rows.append([{'text': f'{ICON.get(h["kind"], "📝")} {cut(bare(h["title"]), 54 - len(tail))}{tail}',
                      'callback_data': f'o|{h["n"]}|{at}'}])
    if AI_OK:
        rows.append([{'text': '💡 اجمع لي ما قاله الشيخ', 'callback_data': 'g|0'}])
    rows.append([{'text': '📚 الأبواب', 'callback_data': 'm|99'}])
    say(chat, f'نتائج البحث عن «{cut(label or text, 80)}»:\n🎧 صوتية   📝 جواب أو مقالة   ⏱ الدقيقة التي ورد فيها الكلام\nاضغط على ما تريد.', rows)
    if not label and is_question(text) and AI_OK:
        answer_for(chat, text)


def answer_for(chat, q):
    tg('sendChatAction', {'chat_id': chat, 'action': 'typing'})
    hits = collect(q)
    a = gather(q, hits)
    if not a:
        return say(chat, 'لم أجد في كلام الشيخ جواباً واضحاً لهذا. افتح النتائج واقرأها بنفسك، أو اكتب بلفظ آخر.')
    top = hits[:8]
    refs = '\n'.join(f'[{i + 1}] {cut(bare(h["title"]), 60)}' + (f' ⏱ {clock(h["at"])}' if h['at'] >= 0 else '')
                     for i, h in enumerate(top))
    say(chat, cut(f'💡 من كلام الشيخ عن «{cut(q, 80)}»:\n\n{a}\n\n{refs}\n\nهذا جمع آلي، والمرجع كلام الشيخ نفسه.', 4000),
        [[{'text': f'[{i + 1}] {ICON.get(h["kind"], "📝")} {cut(bare(h["title"]), 44)}', 'callback_data': f'o|{h["n"]}|{h["at"]}'}]
         for i, h in enumerate(top)])


def get_item(n):
    r = DB.execute('SELECT n, id, kind, title, sec, url, dur, a, d, date, pieces FROM item WHERE n = ?', (n,)).fetchone()
    if not r:
        return None
    return dict(zip(('n', 'id', 'kind', 'title', 'sec', 'url', 'dur', 'a', 'd', 'date', 'pieces'), r))


def lined(raw):
    out, start, buf = [], 0, ''
    for sec, text in segs_of(raw):
        if not buf:
            start = sec
        buf = (buf + ' ' + text.strip()).strip()
        if len(buf) >= 220:
            out += [f'[{clock(start)}] {buf}', '']
            buf = ''
    if buf:
        out.append(f'[{clock(start)}] {buf}')
    return out


def open_item(chat, n, at):
    it = get_item(n)
    if not it:
        return say(chat, 'لم يعد هذا موجودًا. ابحث من جديد.')
    if it['kind'] != 'a':
        return article(chat, it)
    text = f'🎧 {it["title"]}\n📂 {it["sec"]}' + (f'\n⏱ المدة: {clock(it["dur"])}' if it['dur'] else '')
    keys = []
    if at >= 0:
        r = DB.execute('SELECT raw FROM chunk WHERE item = ? AND at <= ? AND at >= 0 ORDER BY at DESC LIMIT 1', (n, at)).fetchone()
        segs = segs_of(r[0]) if r else []
        i = next((k for k, s in enumerate(segs) if s[0] >= at), 0)
        words = ' '.join(s[1] for s in segs[i:i + 4])
        if words:
            text += f'\n\n📍 عند الدقيقة {clock(at)}:\n«{cut(words, 500)}»'
        keys.append([{'text': f'📖 قراءة الكلام عند {clock(at)}', 'callback_data': f'r|{n}|{at}'}])
    row = [{'text': '🎧 الصوتية', 'callback_data': f'a|{n}'}]
    if it['pieces']:
        row.append({'text': '📄 التفريغ', 'callback_data': f't|{n}'})
    keys.append(row)
    if it['pieces']:
        keys.append([{'text': '🎧📄 الصوتية مع التفريغ', 'callback_data': f'b|{n}'}])
        if at < 0:
            keys.append([{'text': '📖 قراءة التفريغ هنا', 'callback_data': f'r|{n}|0'}])
    say(chat, text, keys)


def channel():
    r = DB.execute("SELECT v FROM meta WHERE k = 'chat'").fetchone()
    return r and r[0]


def audio(chat, it):
    src = channel()
    if src and it['a'] and tg('copyMessage', {'chat_id': chat, 'from_chat_id': src, 'message_id': it['a']}):
        return
    caption = f'🎧 {it["title"]}\n📂 {it["sec"]}'
    if not tg('sendAudio', {'chat_id': chat, 'audio': it['url'], 'caption': cut(caption, 1000),
                            'title': cut(it['title'], 120), 'performer': SHEIKH}):
        say(chat, f'{caption}\n\nاستمع إليه من هنا:\n{it["url"]}')


def transcript(chat, it):
    if not it['pieces']:
        return say(chat, 'هذه الصوتية لم تُفرَّغ بعد.')
    src = channel()
    if src and it['d'] and tg('copyMessage', {'chat_id': chat, 'from_chat_id': src, 'message_id': it['d']}):
        return
    lines = [it['title'], f'{SHEIKH} — {it["sec"]}', 'المدة: ' + clock(it['dur']),
             'تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.', '']
    for (raw,) in DB.execute('SELECT raw FROM chunk WHERE item = ? AND at >= 0 ORDER BY id', (it['n'],)):
        lines += lined(raw) + ['']
    send_file(chat, cut(re.sub(r'[\\/:*?"<>|\n]+', ' ', it['title']), 60) + '.txt', '\n'.join(lines),
              cut('📄 ' + it['title'], 1000))


def read(chat, n, at):
    it = get_item(n)
    if not it:
        return
    c = (DB.execute('SELECT id, at, raw FROM chunk WHERE item = ? AND at >= 0 AND at <= ? ORDER BY at DESC LIMIT 1',
                    (n, max(0, at))).fetchone()
         or DB.execute('SELECT id, at, raw FROM chunk WHERE item = ? AND at >= 0 ORDER BY at LIMIT 1', (n,)).fetchone())
    if not c:
        return say(chat, 'هذه الصوتية لم تُفرَّغ بعد.')
    prev = DB.execute('SELECT at FROM chunk WHERE id = ? AND item = ? AND at >= 0', (c[0] - 1, n)).fetchone()
    nxt = DB.execute('SELECT at FROM chunk WHERE id = ? AND item = ? AND at >= 0', (c[0] + 1, n)).fetchone()
    nav = []
    if nxt:
        nav.append({'text': 'التالي ◀', 'callback_data': f'r|{n}|{nxt[0]}'})
    if prev:
        nav.append({'text': '▶ السابق', 'callback_data': f'r|{n}|{prev[0]}'})
    keys = [nav] if nav else []
    keys.append([{'text': '🎧 الصوتية', 'callback_data': f'a|{n}'}, {'text': '📄 التفريغ كاملًا', 'callback_data': f't|{n}'}])
    say(chat, cut(f'📖 {it["title"]}\n\n' + '\n'.join(lined(c[2])), 4000), keys)


def article(chat, it):
    head = f'📝 {it["title"]}\n📂 {it["sec"]}' + (f'\n🗓 {it["date"]}' if it['date'] else '') + '\n\n'
    parts, buf = [], head
    for (raw,) in DB.execute('SELECT raw FROM chunk WHERE item = ? AND at >= 0 ORDER BY id', (it['n'],)):
        if len(buf) + len(raw) > 3900:
            parts.append(buf)
            buf = ''
        buf += ('\n\n' if buf and buf != head else '') + raw
    parts.append(buf)
    for i, p in enumerate(parts):
        last = i == len(parts) - 1
        say(chat, cut(p, 4090), [[{'text': '🔗 في قناة الشيخ', 'url': it['url']}]] if last and it['url'] else None)


def update(u):
    m = u.get('message')
    if m and m.get('chat', {}).get('type') == 'private':
        chat = m['chat']['id']
        text = (m.get('text') or '').strip()
        if not text:
            return say(chat, 'اكتب ما تبحث عنه كتابةً.')
        if re.match(r'^/(start|help)', text):
            return say(chat, HELLO, topic_keys())
        if re.match(r'^/(abwab|menu)', text):
            return say(chat, '📚 اختر باباً:', topic_keys())
        return on_text(chat, re.sub(r'^/\S+\s*', '', text) or text)
    c = u.get('callback_query')
    if c and c.get('message'):
        tg('answerCallbackQuery', {'callback_query_id': c['id']})
        chat = c['message']['chat']['id']
        parts = str(c.get('data') or '').split('|') + ['', '']
        op = parts[0]
        try:
            n = int(parts[1])
        except ValueError:
            return
        try:
            at = int(parts[2])
        except ValueError:
            at = None
        if op == 'g':
            mm = re.search('«([^»]+)»', c['message'].get('text') or '')
            return mm and answer_for(chat, mm.group(1).rstrip('…'))
        if op == 'm':
            if 0 <= n < len(TOPICS):
                t = TOPICS[n]
                return on_text(chat, t[1], t[0].split(' ', 1)[1])
            return say(chat, '📚 اختر باباً:', topic_keys())
        if op == 'o':
            return open_item(chat, n, -1 if at is None else at)
        if op == 'r':
            return read(chat, n, 0 if at is None else at)
        it = get_item(n)
        if not it:
            return say(chat, 'لم يعد هذا موجودًا. ابحث من جديد.')
        if op in ('a', 'b'):
            audio(chat, it)
        if op in ('t', 'b'):
            transcript(chat, it)


def main():
    global DB
    DB = sqlite3.connect(sys.argv[1], check_same_thread=False)
    end = time.time() + float(sys.argv[2]) * 60
    tg('deleteWebhook', {})
    offset = None
    while time.time() < end:
        body = {'timeout': 50, 'allowed_updates': ['message', 'callback_query']}
        if offset is not None:
            body['offset'] = offset
        ups = tg('getUpdates', body, timeout=70)
        if ups is None:
            time.sleep(5)
            continue
        for u in ups:
            offset = u['update_id'] + 1
            try:
                update(u)
            except Exception as e:
                print('error', repr(e), flush=True)
    if offset is not None:
        tg('getUpdates', {'offset': offset, 'timeout': 0})  # mark the last ones as read


if __name__ == '__main__':
    main()
