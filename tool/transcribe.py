#!/usr/bin/env python3
"""Writes out the sheikh's recordings as text, with the time of each passage.

  python3 transcribe.py <media dir> <tr dir> <shard> <shards>

<tr dir> is a checkout of the `tr` branch. The work is cut into shards so that
several machines write at once; each skips what is already written. Settings
come from tool/transcribe.cfg. The sound is only on the passing machine and is
removed after each recording; only the text is kept.
"""
import json
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tafreegh_common as T  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, 'transcribe.cfg'), encoding='utf-8') as f:
    CFG = json.load(f)

PROMPT = 'بسم الله الرحمن الرحيم، الحمد لله رب العالمين، والصلاة والسلام على رسول الله، أما بعد:'
BIG = 20 * 1024 * 1024  # the Bot API gives files up to 20 MB


def git(out, *args):
    return subprocess.run(('git', '-C', out) + args, capture_output=True, text=True).returncode == 0


def push(out, message):
    git(out, 'add', '-A')
    if git(out, 'diff', '--cached', '--quiet'):
        return
    git(out, 'commit', '-q', '-m', message)
    for _ in range(6):
        if git(out, 'push', '-q', 'origin', 'HEAD:tr'):
            return
        git(out, 'pull', '-q', '--rebase', 'origin', 'tr')
        time.sleep(3)
    print('  could not push', flush=True)


def written(out, it):
    path = T.path_of(out, it)
    if not os.path.exists(path):
        return False
    try:
        with open(path, encoding='utf-8') as f:
            return not json.load(f).get('part')
    except ValueError:
        return False


def _fail_path(out, it):
    return os.path.join(out, '_failed', '%s.json' % it['name'])


def failures(out, it):
    try:
        with open(_fail_path(out, it), encoding='utf-8') as f:
            return int(json.load(f).get('n', 0))
    except (OSError, ValueError):
        return 0


def pending(out, it):
    """Still to write: not written, and not given up on after three failed tries."""
    return not written(out, it) and failures(out, it) < 3


def note_fail(out, it, why, final=False, extra=None):
    os.makedirs(os.path.join(out, '_failed'), exist_ok=True)
    data = {'n': 3 if final else failures(out, it) + 1, 't': it['title'], 'why': why}
    data.update(extra or {})
    with open(_fail_path(out, it), 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False)
    push(out, 'Could not write %s' % it['name'])


def main():
    media_dir, out, shard, shards = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    if not T.TOKEN or not T.CHANNEL:
        print('no bot token or channel yet')
        return
    deadline = time.time() + CFG.get('minutes', 300) * 60
    limit = CFG.get('limit', 0)
    clip = CFG.get('clip', 0)
    only = [str(x) for x in CFG.get('only') or []]

    items = T.items(media_dir)
    if only:
        items = [it for it in items if it['name'] in only]
    mine = [it for i, it in enumerate(items) if i % shards == shard]
    todo = [it for it in mine if pending(out, it)]
    print('shard %d/%d: %d recordings, %d to write' % (shard, shards, len(mine), len(todo)), flush=True)
    if not todo:
        return

    import numpy as np
    from faster_whisper import WhisperModel
    model = WhisperModel(CFG.get('model', 'large-v3-turbo'), device='cpu', compute_type='int8',
                         cpu_threads=os.cpu_count() or 4)
    done = 0
    for it in todo:
        if time.time() > deadline or (limit and done >= limit):
            break
        f = T.file_of(it)
        if not f:
            print('   x telegram', it['name'], flush=True)
            note_fail(out, it, 'forward')
            time.sleep(5)
            continue
        if f.get('none'):
            note_fail(out, it, 'no sound in the post', final=True)
            continue
        if f['size'] > BIG:
            note_fail(out, it, 'big', final=True, extra={'fid': f['fid'], 'k': f['k'], 'size': f['size']})
            print('   big', it['name'], f['size'] // 1048576, 'MB', flush=True)
            continue
        info = T.call('getFile', {'file_id': f['fid']})
        if not info:
            note_fail(out, it, 'getFile')
            continue
        src = '/tmp/in.' + (info['file_path'].rsplit('.', 1)[-1] if '.' in info['file_path'] else 'ogg')
        url = 'https://api.telegram.org/file/bot%s/%s' % (T.TOKEN, info['file_path'])
        if subprocess.run(['curl', '-fsSL', '--retry', '3', '--max-time', '1500', '-o', src, url]).returncode != 0:
            note_fail(out, it, 'download')
            continue
        began = time.time()
        try:
            cmd = ['ffmpeg', '-v', 'error', '-i', src]
            if clip:
                cmd += ['-t', str(clip)]
            cmd += ['-f', 's16le', '-ac', '1', '-ar', '16000', '-']
            raw = subprocess.run(cmd, capture_output=True, check=True).stdout
            sound = np.frombuffer(raw, np.int16).astype(np.float32) / 32768.0
            del raw
            seconds = len(sound) / 16000
            segments, _ = model.transcribe(
                sound, language='ar', beam_size=CFG.get('beam', 5), vad_filter=True,
                initial_prompt=PROMPT, condition_on_previous_text=False)
            rows = []
            for s in segments:
                text = s.text.strip()
                if text:
                    rows.append([int(s.start), text])
                if time.time() > deadline + 1200:
                    raise TimeoutError('too long')
        except Exception as e:  # a broken file must not stop the others
            print('   x', it['name'], repr(e)[:200], flush=True)
            if not isinstance(e, TimeoutError):
                note_fail(out, it, repr(e)[:200])
            continue
        finally:
            if os.path.exists(src):
                os.remove(src)
        took = time.time() - began
        os.makedirs(os.path.join(out, 'a'), exist_ok=True)
        with open(T.path_of(out, it), 'w', encoding='utf-8') as fh:
            json.dump({'t': it['title'], 'sec': int(seconds), 'm': CFG.get('model'), 'k': f['k'], 'fid': f['fid'],
                       'part': bool(clip), 's': rows}, fh, ensure_ascii=False, separators=(',', ':'))
        done += 1
        print('%3d %s  %d min of sound in %d min (x%.1f)' % (
            done, it['name'], seconds / 60, took / 60, seconds / max(took, 1)), flush=True)
        push(out, 'Text of %s' % it['name'])


if __name__ == '__main__':
    main()
