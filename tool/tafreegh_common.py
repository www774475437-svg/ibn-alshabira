"""Shared by the writing and the sending of the recordings' texts.

The recordings are those of the sheikh's audio channel (t.me/QaidSandVe), as
listed in recordings.json on the `media` branch. A recording's text is kept as
`<tr>/a/<message id>.json`:
  {"t": title, "sec": length, "m": model, "k": "voice"|"audio"|"document",
   "fid": Telegram file id, "s": [[start second, "text"], ...]}
"""
import json
import os
import subprocess
import time

TOKEN = os.environ.get('BOT_TOKEN', '').strip()
API = 'https://api.telegram.org/bot%s/' % TOKEN
SOURCE = '@QaidSandVe'
CHANNEL = os.environ.get('CHANNEL', '').strip()
# A private channel nobody follows, where each file is fetched (forwarded, then removed),
# so nothing ever flashes in the texts channel itself.
SCRATCH = os.environ.get('SCRATCH', '').strip() or '-1005835218669'


def call(method, fields, file_field=None, path=None, quiet=False):
    cmd = ['curl', '-sS', '--max-time', '600', API + method]
    for k, v in fields.items():
        cmd += ['--form-string', '%s=%s' % (k, v)]
    if file_field:
        cmd += ['-F', '%s=@%s' % (file_field, path)]
    for _ in range(5):
        r = subprocess.run(cmd, capture_output=True, text=True)
        try:
            data = json.loads(r.stdout)
        except ValueError:
            data = {'ok': False, 'description': 'no answer'}
        if data.get('ok'):
            return data['result']
        wait = (data.get('parameters') or {}).get('retry_after')
        if not wait:
            if not quiet:
                print('  telegram:', method, data.get('description'), flush=True)
            return None
        time.sleep(int(wait) + 2)
    return None


def items(media_dir):
    """The channel's recordings, newest first."""
    with open(os.path.join(media_dir, 'recordings.json'), encoding='utf-8') as f:
        data = json.load(f)
    out = []
    for it in data.get('items', []):
        out.append({'id': it['id'], 'name': str(it['id']), 'title': (it.get('t') or '').strip() or 'تسجيل صوتي',
                    'date': it.get('d', ''), 'kind': it.get('k', 'a')})
    out.sort(key=lambda x: -x['id'])
    return out


def path_of(tr_dir, it):
    return os.path.join(tr_dir, 'a', '%s.json' % it['id'])


def clock(sec):
    h, m, s = sec // 3600, sec % 3600 // 60, sec % 60
    return '%d:%02d:%02d' % (h, m, s) if h else '%02d:%02d' % (m, s)


def media_of(msg):
    for k in ('voice', 'audio', 'document', 'video', 'video_note'):
        if msg.get(k):
            return k, msg[k]
    return None, None


def file_of(it):
    """Brings the recording's Telegram file: forwards it silently into the private scratch
    channel, notes its file id, and removes the forward at once."""
    if not CHANNEL:
        return None
    m = call('forwardMessage', {'chat_id': SCRATCH, 'from_chat_id': SOURCE, 'message_id': it['id'],
                                'disable_notification': 'true'})
    if not m:
        return None
    call('deleteMessage', {'chat_id': SCRATCH, 'message_id': m['message_id']}, quiet=True)
    kind, media = media_of(m)
    if not media:
        return {'none': True}
    return {'k': kind, 'fid': media['file_id'], 'size': media.get('file_size', 0),
            'sec': media.get('duration', 0)}
