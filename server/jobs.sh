#!/bin/bash
# المهام المتكررة لتطبيقي «ابن الشابرة» و«العماد» على سيرفر Hetzner بدل GitHub Actions.
# يستدعيها systemd (ملفات *.timer)، كل مهمة: jobs.sh <التطبيق> <المهمة> [full|check]
# المفاتيح في /opt/jobs/.env (لا تُرفع إلى GitHub):
#   GH_TOKEN, IBN_BOT_TOKEN, ALEMAD_BOT_TOKEN
set -uo pipefail
set -a; . /opt/jobs/.env; set +a

APP="$1"; JOB="$2"; MODE="${3:-}"
case "$APP" in
  ibn)    REPO=www774475437-svg/ibn-alshabira; TOKEN="${IBN_BOT_TOKEN:-}" ;;
  alemad) REPO=www774475437-svg/alemad;        TOKEN="${ALEMAD_BOT_TOKEN:-}" ;;
  *) echo "unknown app $APP"; exit 2 ;;
esac
REMOTE="https://x-access-token:${GH_TOKEN}@github.com/${REPO}"
W="/opt/jobs/work/$APP-$JOB"
rm -rf "$W" && mkdir -p "$W" && cd "$W" || exit 1

clone() { # clone <branch> <dir>  (creates an empty branch folder when it does not exist yet)
  git clone -q --depth 1 --branch "$1" "$REMOTE" "$2" 2>/dev/null \
    || { git init -q -b "$1" "$2" && git -C "$2" remote add origin "$REMOTE"; }
}
code() { git clone -q --depth 1 --filter=blob:none --sparse "$REMOTE" code && git -C code sparse-checkout set tool >/dev/null; }

# save <dir> <branch> <name> <message> <files...>: push only the given files, retried on a fresh copy
save() {
  local d="$1" b="$2" who="$3" msg="$4"; shift 4
  ( cd "$d" && git status --porcelain | grep -q . ) || return 0
  mkdir -p out && for f in "$@"; do [ -f "$d/$f" ] && cp "$d/$f" out/; done
  [ -n "$(ls out)" ] || return 0
  for i in 1 2 3; do
    rm -rf m && clone "$b" m && cp out/* m/ && (
      cd m && git config user.name "$who" && git config user.email "$who@users.noreply.github.com"
      git add $(ls ../out) && { git diff --cached --quiet && exit 0; git commit -q -m "$msg" && git push -q origin "HEAD:$b"; }
    ) && return 0
    sleep 5
  done
  return 1
}
pushall() { # pushall <dir> <branch> <message>: push everything changed in that branch folder
  ( cd "$1" && git config user.name "www774475437-svg" && git config user.email "338496743+www774475437-svg@users.noreply.github.com" \
    && git add -A && { git diff --cached --quiet || { git commit -q -m "$3" && git push -q origin "HEAD:$2"; }; } )
}

[ -n "$TOKEN" ] || { echo "missing bot token for $APP"; exit 1; }

case "$JOB" in
  audio)   # تسجيلات الشيخ من تيليجرام (ابن الشابرة)
    clone media media && code
    ( cd media && BOT_TOKEN="$TOKEN" python3 -I ../code/tool/fetch_audio.py && python3 -I ../code/tool/fetch_recordings.py )
    ( cd media && git config user.name recordings-bot && git config user.email recordings-bot@users.noreply.github.com \
      && git add -A && { git diff --cached --quiet || { git commit -q -m "New recordings" && git push -q origin HEAD:media; }; } )
    ;;
  publish) # نشر ما ينشره الشيخ من التطبيق إلى تيليجرام
    git clone -q --depth 1 --branch media "$REMOTE" media || { echo "no media branch yet"; exit 0; }
    code
    ( cd media && BOT_TOKEN="$TOKEN" python3 -I ../code/tool/tg_publish.py )
    [ -f media/posted.json ] && save media media publish-bot "Posted from the app" posted.json
    ;;
  stats)   # الأسئلة والأرقام (check كل نصف ساعة، full أربع مرات يوميًا ويوم الجمعة)
    clone media media && code
    if [ "$MODE" = check ]; then
      ( cd media && CHECK_ONLY=1 python3 -I ../code/tool/build_stats.py )
    else
      ( cd media && CHECK_ONLY=0 python3 -I ../code/tool/build_stats.py; TELEGRAM_BOT_TOKEN="$TOKEN" FULL=0 python3 -I ../code/tool/members.py )
    fi
    save media media stats-bot "Quiz and counts" quiz.json stats.json views.json usage.json stats-state.json leaders.json friday.json profiles.json tours.json daily.json recbooks.json
    ;;
  sync)    # منشورات قناة الشيخ للتطبيقات المثبّتة (ابن الشابرة، كل ساعتين)
    git clone -q --depth 1 "$REMOTE" main && ( cd main && python3 tool/fetch_telegram.py )
    ok=$(python3 -c "import json;s=json.load(open('main/assets/data/sync.json'));print('1' if s.get('ok') and s.get('n',0)>1000 else '0')" 2>/dev/null || echo 0)
    [ "$ok" = 1 ] || { echo "the channel was not read whole; nothing published"; exit 0; }
    git clone -q --depth 1 --branch gh-pages --filter=blob:none --sparse "$REMOTE" site
    git -C site sparse-checkout set --no-cone /sync/ /assets/assets/data/latest.json >/dev/null
    mkdir -p site/sync site/assets/assets/data && rm -f site/sync/*.json
    cp main/assets/data/sync/*.json site/sync/ && cp main/assets/data/sync.json site/sync/index.json && cp main/assets/data/latest.json site/assets/assets/data/
    ( cd site && git add -A sync assets/assets/data/latest.json && { git diff --cached --quiet || { git -c user.name="www774475437-svg" -c user.email="338496743+www774475437-svg@users.noreply.github.com" commit -q -m "channel sync" && git push -q origin HEAD:gh-pages; }; } )
    ;;
  site)    # موقع الشيخ الرسمي ومنشوراته المكتوبة (العماد، كل ساعة)
    code && for b in site books media; do clone $b $b; done
    python3 -I code/tool/fetch_site.py site books || true
    ( cd media && BOT_TOKEN="$TOKEN" python3 ../code/tool/fetch_posts.py ) || true
    for b in books site media; do pushall $b $b "تحديث من الموقع الرسمي والقناة" || true; done
    ;;
  *) echo "unknown job $JOB"; exit 2 ;;
esac
echo "done: $APP $JOB $MODE"
