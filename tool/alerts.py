"""تنبيهات الأعداد لصاحب التطبيقات على تيليجرام، من السيرفر لا من GitHub.

يعمل في دورة الفحص نفسها كل نصف ساعة (بعد نسخ التطبيقات). يعدّ:
  «تبيان القرآن»: المنضمين إلى مسابقة العمرة.   «القرآن كروما»: المسجّلين، والمقاطع المنشورة.
وكلما بلغ عددٌ مئةً جديدة أرسل رسالة واحدة على الخاص، ولصاحب التطبيقات وحده.

يُرسل بوت «نسخ تطبيقاتي» (BACKUP_BOT_TOKEN في /opt/jobs/.env، ولا يُطبع). لا يستطيع بوت أن يبدأ أحدًا بالكلام:
يضغط صاحبه «ابدأ» في البوت مرة واحدة، فيعرفه. «توقف» توقفها، و«ابدأ» تعيدها، و«العدد» ترسل الأعداد الآن.
الأعداد المقروءة مفتوحة للقراءة في قواعد Firebase أصلًا، ويُطلب منها العدد وحده بلا مفتاح.
"""
import json
import os
import sys
import urllib.parse
import urllib.request

BOT = os.environ.get('BACKUP_BOT_TOKEN') or ''
CHAT = '-1005837576327'  # قناة «نسخ تطبيقاتي» الخاصة: يُكتب فيها رابط البوت مرة واحدة
OWNER = 'alhsaar4'
STATE = '/opt/jobs/alerts-state.json'
STEP = 100
COUNTS = [  # المفتاح، المشروع، المجموعة، الكلام
    ('umrah', 'tibyan-quran', 'umrah', 'تبيان القرآن', 'انضموا إلى المسابقة'),
    ('chroma', 'quran-chroma', 'users', 'القرآن كروما', 'سجّلوا في التطبيق'),
    ('clips', 'quran-chroma', 'videos', 'القرآن كروما', 'مقطع منشور'),
]


def tg(method, **f):
    data = urllib.parse.urlencode(f).encode()
    with urllib.request.urlopen('https://api.telegram.org/bot%s/%s' % (BOT, method), data, timeout=40) as r:
        return json.loads(r.read().decode())['result']


def count(project, coll):
    q = {'structuredAggregationQuery': {'structuredQuery': {'from': [{'collectionId': coll}]}, 'aggregations': [{'count': {}, 'alias': 'n'}]}}
    u = 'https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents:runAggregationQuery' % project
    r = urllib.request.Request(u, json.dumps(q).encode(), {'Content-Type': 'application/json'})
    with urllib.request.urlopen(r, timeout=40) as x:
        return int(json.loads(x.read().decode())[0]['result']['aggregateFields']['n']['integerValue'])


def line(app, what, n):
    return '%s: %d %s' % (app, n, what)


def news(state, now):
    """الرسائل التي تُرسل: لكل عدد أعلى مئة بلغها، مرة واحدة. أول قراءة تتعلّم فقط."""
    out, top = [], state.setdefault('top', {})
    for key, _, _, app, what in COUNTS:
        n = now.get(key)
        if n is None:
            continue
        at = n // STEP * STEP
        if key not in top:
            top[key] = at
        elif at > top[key]:
            top[key] = at
            out.append('%s\n%d %s. العدد الآن %d.' % (app, at, what, n))
    return out


def main():
    if not BOT:
        print('no bot of its own yet')
        return
    try:
        state = json.load(open(STATE, encoding='utf-8'))
    except Exception:
        state = {}
    now = {}
    for key, project, coll, _, _ in COUNTS:
        try:
            now[key] = count(project, coll)
        except Exception as e:
            print('could not count', key, type(e).__name__)
    all_ = '\n'.join(line(a, w, now[k]) for k, _, _, a, w in COUNTS if k in now) or 'تعذّرت قراءة الأعداد الآن.'
    try:
        for u in tg('getUpdates', offset=state.get('next', 0), timeout=0, allowed_updates='["message"]'):
            state['next'] = u['update_id'] + 1
            m = u.get('message') or {}
            c, who = m.get('chat') or {}, m.get('from') or {}
            if c.get('type') != 'private' or (who.get('username') or '').lower() != OWNER:
                continue
            t = (m.get('text') or '').strip()
            if t.startswith('/stop') or 'توقف' in t or 'أوقف' in t:
                state['on'], state['to'] = False, c['id']
                tg('sendMessage', chat_id=c['id'], text='أوقفتُ التنبيهات. اكتب «ابدأ» لتعود.')
            else:
                first = not state.get('on')
                state['on'], state['to'] = True, c['id']
                tg('sendMessage', chat_id=c['id'], text=('تصلك هنا رسالة كلما بلغ العدد مئة جديدة. لإيقافها اكتب «توقف».\n\n' if first else '') + all_)
    except Exception as e:
        print('could not read the bot', type(e).__name__)
    if not state.get('to') and not state.get('asked'):
        try:
            me = tg('getMe')['username']
            tg('sendMessage', chat_id=CHAT, text='تنبيهات الأعداد جاهزة. اضغط الرابط ثم «ابدأ» لتصلك على الخاص:\nhttps://t.me/%s?start=alerts' % me)
            state['asked'] = True
        except Exception as e:
            print('could not write to the channel', type(e).__name__)
    if state.get('on') and state.get('to'):
        keep = json.dumps(state.get('top', {}))
        try:
            for t in news(state, now):
                tg('sendMessage', chat_id=state['to'], text=t)
        except Exception as e:  # تُعاد في الدورة التالية
            state['top'] = json.loads(keep)
            print('could not send', type(e).__name__)
    tmp = STATE + '.tmp'
    json.dump(state, open(tmp, 'w', encoding='utf-8'), ensure_ascii=False)
    os.replace(tmp, STATE)


if __name__ == '__main__':
    if 'test' in sys.argv:
        st = {}
        for v in (3, 99, 100, 140, 350, 340, 1000):
            print(v, news(st, {'umrah': v, 'chroma': 23}))
    else:
        main()
