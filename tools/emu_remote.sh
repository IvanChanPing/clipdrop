#!/bin/bash
# emu_remote.sh — live, hand-driven session of the REAL ClipDrop Android app on the GitHub Android emulator (2026-12-09)
#
# WHAT: installs the repo-root clipdrop-debug.apk (signed on the box with the app's fixed key), then waits for ONE
# command at a time from the box and answers each with a screenshot + the on-screen element list. Nothing is tapped
# unless a command says so (user rule 2026-12-09: no scripted button presses; every step is chosen from the screen).
#   commands: https://204-168-163-118.sslip.io/trackers/static/emuclip.txt   (box: tracker-bridge/static/emuclip.txt)
#   replies:  anrc-<seq>.png + anrc-<seq>.txt -> /vol-upload/upload            (box: /mnt/HC_Volume_105518598/uploads/)
#   box side: /mnt/HC_Volume_105518598/coord/clipdrop-sim/an.sh "<verb> <args>"
# Lines "<seq> <verb> <args>" (x/y = 0..1 fractions of the screen, top-left origin):
#   launch | tap x y | longpress x y [ms] | swipe x1 y1 x2 y2 [ms] | text <words> | key <KEYCODE_...>
#   notifications | collapse | wait <s> | shot | sh <adb shell command> | applog [n] | quit
#   iphone [nfiles] [code]  — a fake iPhone (tools/mimic_sender.py, checked on the box against the real ClipDropServer
#                             2026-12-09: accept/decline/badcode) sends nfiles test PNGs to the app's armed ClipDrop
#                             port. The link is read from a heap dump of the debug app (no app change); a given code
#                             replaces the real one (wrong-code test). Runs in the background; `iphone-log` shows it.
# WHY: the Android receive screens (consent card / notification -> sheet, progress, Open) had never run anywhere.
# HOW INVOKED: .github/workflows/android-emu-remote.yml (workflow_dispatch) -> android-emulator-runner `script:`.
# STATUS: written 2026-12-09; first run = its first test.
set -u
CMD_URL=https://204-168-163-118.sslip.io/trackers/static/emuclip.txt
UP_URL=https://204-168-163-118.sslip.io/vol-upload/upload
PKG=com.clipdrop.app
ACT=com.clipdrop.app/com.bridge.share.ui.MainActivity
OUT=out
MAX_S=${EMU_MAX_S:-5100}
mkdir -p "$OUT"
exec > >(tee -a "$OUT/session.log") 2>&1

up() { curl -s -m 20 -o /dev/null -F "file=@$1;filename=$2" "$UP_URL" || true; }
px() { awk -v f="$1" -v s="$2" 'BEGIN { printf "%d", f * s }'; }
fetch() { curl -s -m 8 "$CMD_URL?t=$(date +%s%N)" || true; }

adb wait-for-device
setsid nohup adb logcat -v threadtime > "$OUT/logcat.txt" 2>&1 < /dev/null &
adb install -r clipdrop-debug.apk > "$OUT/install.log" 2>&1; cat "$OUT/install.log"
read -r W H < <(adb shell wm size | tr -d '\r' | awk -F'[ x]' '/Physical/ { print $3, $4 }')
echo "screen ${W}x${H} sdk $(adb shell getprop ro.build.version.sdk | tr -d '\r')"

nodes() {  # condensed uiautomator dump: class 'text' desc id [bounds] center=(fx,fy) flags
  python3 - "$1" "$W" "$H" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception as e:
    print("ui dump unreadable:", e); sys.exit(0)
W, H = float(sys.argv[2]), float(sys.argv[3])
for n in root.iter("node"):
    t, d, i = n.get("text", ""), n.get("content-desc", ""), n.get("resource-id", "")
    click = n.get("clickable") == "true"
    if not (t or d or click):
        continue
    m = re.findall(r"\d+", n.get("bounds", ""))
    if len(m) != 4:
        continue
    x1, y1, x2, y2 = map(int, m)
    cls = n.get("class", "").split(".")[-1]
    flags = ",".join(f for f, on in (("click", click), ("checked", n.get("checked") == "true"),
                                     ("off", n.get("enabled") == "false")) if on)
    print(f"{cls} '{t}' desc='{d}' id={i.split('/')[-1]} [{x1},{y1}][{x2},{y2}] "
          f"center=({(x1 + x2) / 2 / W:.3f},{(y1 + y2) / 2 / H:.3f}) {flags}")
PY
}

report() {  # seq result
  local n; n=$(printf %04d "$1")
  adb exec-out screencap -p > "$OUT/shot.png" 2>/dev/null
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1 || adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb pull /sdcard/ui.xml "$OUT/ui.xml" > /dev/null 2>&1
  { echo "seq $1 at $(date +%s)"; echo "result: $2"
    echo "focus: $(adb shell dumpsys window | tr -d '\r' | grep -m1 mCurrentFocus | sed 's/^ *//')"; echo
    nodes "$OUT/ui.xml"; } > "$OUT/rc.txt" 2>&1
  up "$OUT/shot.png" "anrc-$n.png"; up "$OUT/rc.txt" "anrc-$n.txt"
  echo "ANEV $(date +%s) RC $1 $(echo "$2" | head -1)"
}

listening_ports() {
  adb shell cat /proc/net/tcp /proc/net/tcp6 2>/dev/null | tr -d '\r' | python3 -c '
import sys
for line in sys.stdin:
    p = line.split()
    if len(p) > 3 and p[3] == "0A" and ":" in p[1]:
        print(int(p[1].rsplit(":", 1)[1], 16))' | sort -u
}

iphone() {  # [nfiles] [code]
  local nf=${1:-2} pid cands listen port="" code="" p c last=-1 s i
  pid=$(adb shell pidof "$PKG" | tr -d '\r')
  [ -n "$pid" ] || { echo "app not running"; return; }
  adb shell rm -f /data/local/tmp/h.hprof
  adb shell am dumpheap "$pid" /data/local/tmp/h.hprof > /dev/null 2>&1
  for i in $(seq 1 60); do  # am dumpheap returns before the app finishes writing: wait for a stable size
    sleep 1; s=$(adb shell stat -c %s /data/local/tmp/h.hprof 2>/dev/null | tr -d '\r')
    [ -n "$s" ] && [ "$s" = "$last" ] && [ "$s" -gt 0 ] && break; last=$s
  done
  adb pull /data/local/tmp/h.hprof "$OUT/h.hprof" > /dev/null 2>&1; adb shell rm -f /data/local/tmp/h.hprof
  cands=$(python3 - "$OUT/h.hprof" <<'PY'
import re, sys, urllib.parse as u
b = open(sys.argv[1], "rb").read(); seen = []
for m in re.finditer(rb"[\x21-\x7e]{0,600}[?&]code=\d{6}[\x21-\x7e]{0,600}", b):
    s = m.group().decode("ascii", "replace")
    d = dict(u.parse_qsl(s.split("?", 1)[1] if "?" in s else s))
    if "port" in d and "code" in d and (d["port"], d["code"]) not in seen:
        seen.append((d["port"], d["code"]))
for p, c in seen:
    print(p, c)
PY
)
  rm -f "$OUT/h.hprof"
  listen=$(listening_ports)
  while read -r p c; do [ -n "$p" ] && echo "$listen" | grep -qx "$p" && { port=$p; code=$c; }; done <<< "$cands"
  [ -n "$port" ] || { echo "no live link: $(echo "$cands" | grep -c .) candidate(s), none listening (listening: $(echo $listen))"; return; }
  [ -n "${2:-}" ] && code=$2
  adb forward "tcp:$port" "tcp:$port" > /dev/null
  rm -rf "$OUT/iphone-files"; python3 tools/fake_android_peer.py make-pngs "$OUT/iphone-files" "$nf" > /dev/null
  # Background, detached from this command's output so the reply is not held until the transfer ends.
  ( python3 tools/mimic_sender.py --host 127.0.0.1 --port "$port" --code "$code" --files "$OUT"/iphone-files/*.png
    echo "exit=$?"; sha256sum "$OUT"/iphone-files/*.png ) > "$OUT/iphone.log" 2>&1 < /dev/null &
  echo "fake iPhone sending $nf file(s) to port $port (code ending ${code: -2}${2:+, given on purpose})"
}

run() {
  local verb=$1; shift
  case "$verb" in
    launch) adb shell am start -n "$ACT" | tr -d '\r' | tail -1 ;;
    tap) adb shell input tap "$(px "$1" "$W")" "$(px "$2" "$H")"; echo "tapped $1,$2" ;;
    longpress) adb shell input swipe "$(px "$1" "$W")" "$(px "$2" "$H")" "$(px "$1" "$W")" "$(px "$2" "$H")" "${3:-1000}"; echo "long-pressed $1,$2" ;;
    swipe) adb shell input swipe "$(px "$1" "$W")" "$(px "$2" "$H")" "$(px "$3" "$W")" "$(px "$4" "$H")" "${5:-300}"; echo "swiped" ;;
    text) adb shell input text "$(echo "$*" | sed 's/ /%s/g')"; echo "typed" ;;
    key) adb shell input keyevent "$1"; echo "key $1" ;;
    notifications) adb shell cmd statusbar expand-notifications; echo "notification shade opened" ;;
    collapse) adb shell cmd statusbar collapse; echo "shade collapsed" ;;
    wait) sleep "$1"; echo "waited $1" ;;
    shot) echo "screenshot" ;;
    sh) adb shell "$*" 2>&1 | tr -d '\r' | head -c 3000 ;;
    applog) grep -E "ClipDrop|ClipLog|clipdrop|AndroidRuntime" "$OUT/logcat.txt" | tail -n "${1:-30}" | cut -c1-240 ;;
    iphone) iphone "$@" ;;
    iphone-log) tail -c 2500 "$OUT/iphone.log" 2>/dev/null || echo "no fake iPhone run yet" ;;
    *) echo "unknown: $verb $*" ;;
  esac
}

last=$(fetch | awk '{ print $1 }' | grep -E '^[0-9]+$' | sort -n | tail -1); last=${last:-0}
report "$last" "session start: app installed, screen ${W}x${H}"
start=$(date +%s); beat=0
while [ $(( $(date +%s) - start )) -lt "$MAX_S" ]; do
  while read -r seq verb rest; do
    [[ "${seq:-}" =~ ^[0-9]+$ ]] || continue
    [ "$seq" -gt "$last" ] || continue
    last=$seq
    if [ "$verb" = quit ]; then report "$seq" "quit"; exit 0; fi
    echo "ANEV $(date +%s) CMD $seq $verb $rest"
    # shellcheck disable=SC2086 — word splitting of the args is intended
    r=$(run "$verb" $rest 2>&1 | head -c 3000)
    sleep 0.8
    report "$seq" "$r"
  done < <(fetch)
  now=$(date +%s)
  if [ $(( now - beat )) -ge 15 ]; then echo "last $last at $now" > "$OUT/hb.txt"; up "$OUT/hb.txt" anrc-heartbeat.txt; beat=$now; fi
  sleep 1
done
exit 0
