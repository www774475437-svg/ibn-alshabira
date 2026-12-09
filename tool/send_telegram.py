#!/usr/bin/env python3
"""Sends each written-out recording to the texts channel: the sound (with its
title and length), then right after it the text as a file with the same title.

  python3 send_telegram.py <media dir> <tr dir>

Run from a checkout of the `tg` branch; `sent.json` there keeps what was sent,
so nothing is sent twice and none is skipped. Oldest first.
"""
import json
import os
import re
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tafreegh_common as T  # noqa: E402

LIMIT = int(os.environ.get('LIMIT', '30'))
DEADLINE = time.time() + int(os.environ.get('MINUTES', '40')) * 60
STATE = 'sent.json'
SHEIKH = 'الشيخ قايد بن غانم الشابرة'


def text_file(it, data, path):
    lines = [it['title'], SHEIKH, 'المدة: ' + T.clock(data.get('sec', 0)),
             'تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.', '']
    start, buf = 0, ''
    for sec, text in data.get('s', []):
        if not buf:
            start = sec
        buf = (buf + ' ' + text.strip()).strip()
        if len(buf) >= 220:
            lines += ['[%s] %s' % (T.clock(start), buf), '']
            buf = ''
    if buf:
        lines += ['[%s] %s' % (T.clock(start), buf), '']
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))


def save(state, message):
    with open(STATE, 'w', encoding='utf-8') as f:
        json.dump(state, f, ensure_ascii=False, indent=0, sort_keys=True)
    subprocess.run(['git', 'add', STATE])
    if subprocess.run(['git', 'diff', '--cached', '--quiet']).returncode == 0:
        return
    subprocess.run(['git', 'commit', '-q', '-m', message])
    subprocess.run(['git', 'push', '-q', 'origin', 'HEAD:tg'])


def main():
    if not T.TOKEN or not T.CHANNEL:
        print('no bot token or channel yet')
        return
    media_dir, tr_dir = sys.argv[1], sys.argv[2]
    state = {'sent': {}}
    if os.path.exists(STATE):
        with open(STATE, encoding='utf-8') as f:
            state.update(json.load(f))
    sent = state['sent']
    done = 0
    for it in reversed(T.items(media_dir)):  # oldest first
        if done >= LIMIT or time.time() > DEADLINE:
            break
        if it['name'] in sent:
            continue
        path = T.path_of(tr_dir, it)
        if not os.path.exists(path):
            continue
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
        if data.get('part'):
            continue
        sec = int(data.get('sec', 0))
        caption = '🎧 %s\n⏱ %s' % (it['title'], T.clock(sec))
        k, fid = data.get('k'), data.get('fid')
        if k == 'voice':
            first = T.call('sendVoice', {'chat_id': T.CHANNEL, 'voice': fid, 'caption': caption[:1000], 'duration': sec})
        elif k == 'audio':
            first = T.call('sendAudio', {'chat_id': T.CHANNEL, 'audio': fid, 'caption': caption[:1000],
                                         'title': it['title'][:120], 'performer': SHEIKH, 'duration': sec})
        else:
            first = T.call('sendDocument', {'chat_id': T.CHANNEL, 'document': fid, 'caption': caption[:1000]})
        if not first:
            print('   x', it['name'], flush=True)
            break  # Telegram refused: stop, the next run tries again
        time.sleep(3)
        name = re.sub(r'[\\/:*?"<>|\n\r]+', ' ', it['title']).strip()[:80] or it['name']
        doc = name + '.txt'
        text_file(it, data, doc)
        second = T.call('sendDocument', {'chat_id': T.CHANNEL, 'caption': '📄 تفريغ: ' + it['title'][:900],
                                         'reply_to_message_id': first['message_id']}, 'document', doc)
        os.remove(doc)
        sent[it['name']] = [first['message_id'], second['message_id'] if second else 0]
        done += 1
        print('%3d %s' % (done, it['name']), flush=True)
        save(state, 'Sent %d' % len(sent))
        time.sleep(4)
    save(state, 'Sent %d' % len(sent))
    print('sent now: %d of %d' % (len(sent), len(T.items(media_dir))))


if __name__ == '__main__':
    main()
