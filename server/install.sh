#!/bin/bash
# يثبّت المهام المتكررة على السيرفر: نسخة من jobs.sh وملفات systemd لكل مهمة.
set -e
install -d -m 700 /opt/jobs
install -m 700 "$(dirname "$0")/jobs.sh" /opt/jobs/jobs.sh
[ -f /opt/jobs/.env ] || { echo "missing /opt/jobs/.env"; exit 1; }
chmod 600 /opt/jobs/.env

unit() { # unit <name> <args> <OnCalendar...>
  local n="jobs-$1" args="$2"; shift 2
  cat > /etc/systemd/system/$n.service <<U
[Unit]
Description=Repeating job $n
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=/opt/jobs/jobs.sh $args
TimeoutStartSec=50min
Nice=5
U
  {
    echo "[Unit]"; echo "Description=Timer for $n"
    echo "[Timer]"
    for c in "$@"; do echo "OnCalendar=$c"; done
    echo "Persistent=false"; echo "RandomizedDelaySec=30"
    echo "[Install]"; echo "WantedBy=timers.target"
  } > /etc/systemd/system/$n.timer
}

# «ابن الشابرة»
unit ibn-audio       "ibn audio"         "*:0/10"
unit ibn-publish     "ibn publish"       "*:0/5"
unit ibn-stats-check "ibn stats check"   "*:0/30"
unit ibn-stats-full  "ibn stats full"    "*-*-* 01,07,13,19:23:00" "Fri *-*-* 17:23:00" "Fri *-*-* 18:41:00"
unit ibn-sync        "ibn sync"          "*-*-* 0/2:17:00"
# «العماد»
unit alemad-site       "alemad site"       "*:17"
unit alemad-publish    "alemad publish"    "*:0/30"
unit alemad-stats-check "alemad stats check" "*:0/30"
unit alemad-stats-full "alemad stats full" "*-*-* 01,07,13,19:23:00" "Fri *-*-* 17:23:00" "Fri *-*-* 18:41:00"

systemctl daemon-reload
for t in /etc/systemd/system/jobs-*.timer; do systemctl enable --now "$(basename "$t")" >/dev/null; done

# The old GitHub runner on this server is no longer used (its jobs are above now).
for r in $(systemctl list-units --type=service --all --no-legend 'actions.runner.*' | awk '{print $1}'); do
  systemctl disable --now "$r" >/dev/null 2>&1 || true
done

echo "== timers =="
systemctl list-timers 'jobs-*' --no-pager | head -20
echo "== first test: ibn publish =="
systemctl start jobs-ibn-publish.service && journalctl -u jobs-ibn-publish -n 5 --no-pager -o cat
echo INSTALL-DONE
