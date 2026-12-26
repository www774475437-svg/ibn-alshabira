"""نسخ كود تطبيقاتي إلى قناة تيليجرام «نسخ تطبيقاتي»، من السيرفر لا من GitHub.

يعمل على سيرفر Hetzner داخل مهمة «ibn stats check» (كل نصف ساعة)، ولا يفعل شيئًا
إلا إذا تغيّر رقم الطلب في tool/backup_request.txt عن آخر طلب أُنجز. وإن كان في الملف كلمة weekly
فكل أسبوع جديد (يبدأ يوم الجمعة) طلب جديد: تُرسل نسخة كل تطبيق تغيّر كوده منذ آخر نسخة، ورابطها يُضاف إلى
رسالة فهرسه، والأسبوع الذي لم يتغيّر فيه شيء يمرّ بلا رسالة. (وكلمة daily تفعل ذلك كل يوم.)
المؤقت كله على السيرفر، ولا مؤقت في GitHub. وكل نسخة عليها وسمان: #نسخة_الأسبوع ووسم باسم التطبيق.
GitHub يُقرأ منه الكود فقط (كأي سحب عادي)، والرفع إلى تيليجرام يقوم به السيرفر وحده.

لكل تطبيق: يُنزَّل كوده مضغوطًا، ويُرسل إلى القناة ببوت مشرف فيها: البوت المخصّص «نسخ تطبيقاتي»
إن وُضع مفتاحه على السيرفر، وإلا فبوت «ابن الشابرة» الموجود مفتاحه عليه. لا يُرسل إلى أي قناة أخرى.
النسخة الجديدة تُرسل ردًّا على نسخة التطبيق السابقة، فتُتتبَّع النسخ واحدة بعد واحدة.
ما لم يتغيّر كوده منذ آخر نسخة لا يُعاد إرساله. ما زاد على 45 ميجا يُقسم أجزاء.
ولكل تطبيق رسالة فهرس يكتبها البوت ويحدّثها وحده: «نسخ <التطبيق>» وتحتها رابط مباشر لكل نسخة، الأحدث أولًا.

المفاتيح لا تُكتب هنا ولا تُطبع. تُقرأ من بيئة السيرفر (/opt/jobs/.env):
  BACKUP_BOT_TOKEN  مفتاح بوت «نسخ تطبيقاتي» (يضعه صاحبه بيده). إن وُجد فالإرسال به وحده.
  IBN_BOT_TOKEN     مفتاح بوت «ابن الشابرة» الموجود أصلًا على السيرفر: يُستعمل ما دام الأول غير موضوع.
  GH_TOKEN          مفتاح قراءة GitHub الموجود أصلًا على السيرفر.
"""
import datetime
import http.client
import json
import os
import shutil
import tempfile
import time
import unicodedata
import urllib.request
import uuid

OWNER = 'www774475437-svg'
CHAT = '-1005837576327'  # قناة «نسخ تطبيقاتي» فقط، لا يُرسل إلى غيرها
BOT = os.environ.get('BACKUP_BOT_TOKEN') or os.environ.get('IBN_BOT_TOKEN') or ''
GH = os.environ.get('GH_TOKEN', '')
HERE = os.path.dirname(os.path.abspath(__file__))
STATE = '/opt/jobs/backup-state.json'
PART = 45 * 1024 * 1024  # البوت يقبل الملف حتى 50 ميجا
BIG = 900 * 1024 * 1024   # ما زاد على هذا لا يُنزَّل (ليس كود تطبيق)
LIMIT = 33 * 60          # لا يتجاوز العمل هذه المدة؛ الباقي يُكمل في الدورة التالية
MONTHS = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر']

APPS = [
    ('smart-mushaf', 'تبيان القرآن'), ('quran-chroma', 'القرآن كروما'), ('muntaqayat', 'منتقيات الشعر'),
    ('ibn-alshabira', 'ابن الشابرة'), ('alemad', 'الشيخ سلمان العماد'), ('sada-app', 'صدى السلفية'),
    ('alaudi', 'الشيخ موفق العودي'), ('smart-ledger', 'دفتر الحسابات الذكي'), ('masjid-translate', 'ترجمة المسجد'),
    ('salafi-library', 'مكتبة العلماء السلفية'), ('masmou3', 'مسموع'), ('sathi', 'سطحي'), ('sanad', 'سند'),
    ('bahth-almasader', 'بحث المصادر'), ('alharamain-foods', 'الحرمين للأغذية'),
    ('-alzaqri-association', 'جمعية آل الزوقري'), ('aldroubi', 'الدروبي'), ('mufarrigh-bot', 'مفرّغ'),
    ('alaa-hamed-tafreegh', 'تفريغ الشيخ علاء حامد'), ('alhashidi', 'الشيخ فيصل الحاشدي'), ('dev-panel', 'لوحة المطوّر'),
]
# مخازن ملفات لا تطبيقات، ونسخها ليست كودًا: لا تُرسل.
STORES = {'smart-mushaf-store', 'muntaqayat-backgrounds', 'muntaqayat-voices', 'makhzan1-ulama', 'makhzan2-ulama'}
# آخر منشور لكل تطبيق سبق رفعه يدويًّا إلى القناة، لتكون أول نسخة من السيرفر ردًّا عليه.
SEED = {'sada-app': 7, 'salafi-library': 8, 'masjid-translate': 6}


class _NoKeyElsewhere(urllib.request.HTTPRedirectHandler):
    """عند التحويل إلى موقع آخر (موقع تنزيل الملفات) لا يُرسل معه مفتاح القراءة."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None and new.host != req.host:
            new.headers.pop('Authorization', None)
            new.unredirected_hdrs.pop('Authorization', None)
        return new


_open = urllib.request.build_opener(_NoKeyElsewhere).open


def gh(path, accept, to=None):
    """قراءة من GitHub بمفتاح القراءة؛ يعيد النص أو يكتب الملف. لا يُطبع رابط ولا مفتاح."""
    req = urllib.request.Request('https://api.github.com' + path, headers={
        'Accept': accept, 'User-Agent': 'apps-backup', 'X-GitHub-Api-Version': '2022-11-28'})
    if GH:
        req.add_header('Authorization', 'Bearer ' + GH)
    with _open(req, timeout=300) as r:
        if to is None:
            return r.read().decode().strip()
        got = 0
        with open(to, 'wb') as f:
            while True:
                chunk = r.read(1024 * 1024)
                if not chunk:
                    break
                got += len(chunk)
                if got > BIG:
                    raise OverflowError('too big')
                f.write(chunk)


def tg(method, fields, path=None, name='', start=0, size=0, tries=5):
    """طلب إلى تيليجرام؛ الملف يُقرأ من القرص قطعة قطعة. يعيد النتيجة أو يرمي خطأ بلا ذكر المفتاح."""
    b = uuid.uuid4().hex
    head = b''
    for k, v in fields.items():
        head += ('--%s\r\nContent-Disposition: form-data; name="%s"\r\n\r\n%s\r\n' % (b, k, v)).encode()
    tail = ('--%s--\r\n' % b).encode()
    if path:
        head += ('--%s\r\nContent-Disposition: form-data; name="document"; filename="%s"\r\n'
                 'Content-Type: application/zip\r\n\r\n' % (b, name)).encode()
        tail = b'\r\n' + tail

    def body():
        yield head
        if path:
            with open(path, 'rb') as f:
                f.seek(start)
                left = size
                while left > 0:
                    chunk = f.read(min(1024 * 1024, left))
                    if not chunk:
                        break
                    left -= len(chunk)
                    yield chunk
        yield tail

    for attempt in range(tries):
        c = http.client.HTTPSConnection('api.telegram.org', timeout=900)
        try:
            c.request('POST', '/bot%s/%s' % (BOT, method), body(), {
                'Content-Type': 'multipart/form-data; boundary=' + b,
                'Content-Length': str(len(head) + (size if path else 0) + len(tail))})
            r = json.loads(c.getresponse().read().decode() or '{}')
        except Exception as e:  # انقطاع عابر
            r = {'ok': False, 'description': type(e).__name__}
        finally:
            c.close()
        if r.get('ok'):
            return r['result']
        wait = (r.get('parameters') or {}).get('retry_after')
        if attempt < tries - 1:
            time.sleep(min(int(wait or 5 * (attempt + 1)) + 1, 120))
            continue
        raise RuntimeError('telegram refused %s: %s' % (method, r.get('description')))


def new_apps():
    """كل مستودع جديد في الحساب يدخل النسخ من تلقاء نفسه، ولو لم يُكتب في APPS. اسمه وصفه العربي إن وُجد."""
    try:
        have = {r for r, _ in APPS} | STORES
        for r in json.loads(gh('/users/%s/repos?per_page=100&sort=created' % OWNER, 'application/vnd.github+json')):
            if r['name'] in have or r.get('fork') or r['name'].lower() == OWNER.lower() or not r.get('size'):
                continue
            d = ' '.join((r.get('description') or '').replace('/', ' ').split())
            APPS.append((r['name'], d if 0 < len(d) <= 40 and d not in dict(APPS).values() else r['name']))
    except Exception as e:  # القائمة المكتوبة تكفي حتى الدورة التالية
        print('could not list the repositories', type(e).__name__)


def nice_day(day):
    y, m, d = (int(x) for x in day.split('-'))
    return '%d %s %d' % (d, MONTHS[m - 1], y)


WEEK_TAG = '#نسخة_الأسبوع'
IX = 3  # شكل رسالة الفهرس؛ يُزاد إذا تغيّر نصها لتُحدَّث كلها


def tag(name):
    """وسم باسم التطبيق يصلح للبحث في القناة: المسافات والرموز تصير شرطة سفلية، والتشكيل يُحذف لأنه يقطع الوسم."""
    name = ''.join(c for c in name if not unicodedata.combining(c))
    return '#' + '_'.join(''.join(c if c.isalnum() else ' ' for c in name).split())


def link(msg):
    return 'https://t.me/c/%s/%d' % (CHAT[4:], int(msg))


def indexes(state, keep):
    """رسالة الفهرس لكل تطبيق: تُنشأ أول مرة ثم تُحرَّر كلما وصلت نسخة جديدة. يعيد True إن بقي شيء لم يُكتب."""
    names = dict(APPS)
    left = False
    for repo, a in state.get('apps', {}).items():
        vs = a.setdefault('versions', [[a['day'], a['msg']]] if a.get('msg') else [])
        if not vs or (a.get('ix_done') == vs[-1][1] and a.get('ix_v') == IX) or repo not in names:
            continue
        text = 'نسخ «%s»\nكل نسخة برابطها المباشر، والأحدث أولًا:\n\n' % names[repo]
        text += '\n'.join('%s — %s' % (nice_day(d), link(m)) for d, m in reversed(vs[-40:]))
        text += '\n\n' + tag(names[repo])
        fields = {'chat_id': CHAT, 'text': text, 'disable_notification': 'true',
                  'link_preview_options': json.dumps({'is_disabled': True})}
        try:
            if a.get('ix'):
                try:
                    tg('editMessageText', dict(fields, message_id=str(a['ix'])), tries=2)
                except Exception as e:
                    if 'not modified' not in str(e):
                        raise
            else:
                a['ix'] = tg('sendMessage', fields, tries=3).get('message_id')
                time.sleep(2)
            a['ix_done'], a['ix_v'] = vs[-1][1], IX
            keep()
        except Exception as e:
            print('index', repo, e)
            left = True
    return left


def main():
    try:
        words = open(os.path.join(HERE, 'backup_request.txt'), encoding='utf-8').read().split()
    except Exception:
        return
    if not words or not BOT:
        return
    want, force, daily, weekly = words[0], 'force' in words[1:], 'daily' in words[1:], 'weekly' in words[1:]
    if daily:  # كل يوم طلب جديد من تلقاء نفسه
        want += '@' + datetime.date.today().isoformat()
    elif weekly:  # كل أسبوع طلب جديد، ويبدأ الأسبوع يوم الجمعة
        want += '@week%d' % ((datetime.date.today().toordinal() - 5) // 7)
    try:
        state = json.load(open(STATE, encoding='utf-8'))
    except Exception:
        state = {}

    def keep():
        tmp = STATE + '.tmp'
        json.dump(state, open(tmp, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        os.replace(tmp, STATE)

    stale = any((a.get('versions') or ([[0, a['msg']]] if a.get('msg') else [[0, 0]]))[-1][1] != a.get('ix_done') or a.get('ix_v') != IX
                for r, a in state.get('apps', {}).items() if a.get('msg') and r in dict(APPS))
    if state.get('request') == want and not stale:
        return
    try:  # البوت ليس مشرفًا في القناة بعد: لا يُفعل شيء، ويُعاد في الدورة التالية
        tg('getChat', {'chat_id': CHAT}, tries=1)
    except Exception:
        print('the backup channel does not accept this bot yet')
        return
    new_apps()
    if state.get('request') == want:
        indexes(state, keep)
        return
    apps = state.setdefault('apps', {})
    run = state.get('run') if (state.get('run') or {}).get('id') == want else None
    if not run:
        run = state['run'] = {'id': want, 'sent': [], 'same': [], 'failed': []}

    t0 = time.time()
    today = datetime.date.today()
    day = today.isoformat()
    nice = '%d %s %d' % (today.day, MONTHS[today.month - 1], today.year)
    done = set(run['sent']) | set(run['same']) | set(run['failed'])
    left = False
    for repo, name in APPS:
        if name in done:
            continue
        if time.time() - t0 > LIMIT:
            left = True
            break
        work = tempfile.mkdtemp(prefix='apps-backup-')
        try:
            try:
                sha = gh('/repos/%s/%s/commits/HEAD' % (OWNER, repo), 'application/vnd.github.sha')
                old = apps.get(repo, {})
                if old.get('sha') == sha and not force:
                    run['same'].append(name)
                    continue
                z = os.path.join(work, 'a.zip')
                gh('/repos/%s/%s/zipball/%s' % (OWNER, repo, sha), 'application/vnd.github+json', z)
            except Exception as e:
                print('could not read', repo, type(e).__name__)
                run['failed'].append(name)
                continue
            size = os.path.getsize(z)
            n = max(1, -(-size // PART))
            zname = '%s - الكود - %s.zip' % (name, day)
            first, ok = None, True
            for i in range(1, n + 1):
                cap = '%s - نسخة %s\n%s • %s\n%s %s' % (name, nice, repo, sha[:7], WEEK_TAG, tag(name))
                if n > 1:
                    cap += '\nجزء %d من %d' % (i, n)
                    if i == 1:
                        cap += '\nلجمع الأجزاء على الماك، في مجلدها: cat "%s."* > "%s"' % (zname, zname)
                fields = {'chat_id': CHAT, 'caption': cap, 'disable_notification': 'true'}
                # النسخة الجديدة ردّ على النسخة السابقة للتطبيق نفسه، وأجزاؤها ردّ على جزئها الأول
                to = first or old.get('msg') or SEED.get(repo)
                if to:
                    fields['reply_parameters'] = json.dumps({'message_id': int(to), 'allow_sending_without_reply': True})
                try:
                    m = tg('sendDocument', fields, z, zname if n == 1 else '%s.%03d' % (zname, i),
                           (i - 1) * PART, min(PART, size - (i - 1) * PART))
                except Exception as e:
                    print(name, e)
                    ok = False
                    break
                first = first or m.get('message_id')
                time.sleep(3)
            if ok:
                vs = old.get('versions') or ([[old['day'], old['msg']]] if old.get('msg') else [])
                apps[repo] = dict({k: old[k] for k in ('ix', 'ix_done', 'ix_v') if k in old},
                                  sha=sha, msg=first, day=day, parts=n, versions=vs + [[day, first]])
                run['sent'].append(name)
            else:
                run['failed'].append(name)
            print('%s: %.1f MB, %d part(s), %s' % (repo, size / 1048576, n, 'sent' if ok else 'failed'))
        finally:
            shutil.rmtree(work, ignore_errors=True)
            keep()
    indexes(state, keep)
    if left:
        return  # الباقي في الدورة التالية
    if run['failed'] and not run.get('again'):  # انقطاع عابر لا يؤخّر النسخة أسبوعًا: محاولة ثانية بعد نصف ساعة
        run['failed'], run['again'] = [], True
        keep()
        return
    lines = ['نسخ التطبيقات - %s' % nice]
    if run['sent']:
        lines.append('أُرسل: ' + '، '.join(run['sent']))
    if run['same']:
        lines.append('لم يتغيّر منذ آخر نسخة: ' + '، '.join(run['same']))
    if run['failed']:
        lines.append('تعذّر: ' + '، '.join(run['failed']))
    lines.append(WEEK_TAG)
    if run['sent'] or not (daily or weekly):  # الوقت الذي لم يُرسل فيه شيء يمرّ بلا رسالة
        try:
            tg('sendMessage', {'chat_id': CHAT, 'text': '\n'.join(lines), 'disable_notification': 'true'})
        except Exception as e:
            print(e)
            return  # القناة لا تقبل البوت بعد: يُعاد في الدورة التالية
    state['request'] = want
    state.pop('run', None)
    keep()
    print('\n'.join(lines))


if __name__ == '__main__':
    main()
