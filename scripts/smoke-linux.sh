#!/bin/bash
# Smoke test for the Linux build, run on a headless runner (Xvfb).
#
# It answers one question: does the app people download actually open and paint
# the site? The app under test is the real bundle from the linux job — the
# AppImage, with the WebKit and GStreamer copies it ships — not a debug build.
#
# The app walks its main screens by itself when VULCAN_SMOKE_OUT is set (see
# src-tauri/src/lib.rs): it writes "step /route" before each navigation and
# "done" at the end. This script screenshots every screen it announces and
# measures the pixels.
#
# usage: smoke-linux.sh <artifact-dir> <output-dir>

set -uo pipefail

DIST="${1:-dist}"
OUT="${2:-out}"
mkdir -p "$OUT"
# The app is started with VULCAN_SMOKE_OUT pointing at this directory, and it
# does not run with the caller's working directory: a relative path there lands
# nowhere. Everything the script and the app have to agree on is absolute.
OUT=$(cd "$OUT" && pwd)
DIST=$(cd "$DIST" && pwd)
RESULTS="$OUT/results.tsv"
: > "$RESULTS"
LOG="$OUT/smoke.log"
APP_LOG="$OUT/app.log"

note() { printf '%s\n' "$*"; }

appimage=$(find "$DIST" -maxdepth 3 -type f -name '*.AppImage' | head -1)
if [ -z "$appimage" ]; then
  note "FAIL no AppImage in $DIST" | tee -a "$RESULTS"
  exit 1
fi
appimage=$(readlink -f "$appimage")
note "appimage: $appimage"

chmod +x "$appimage"
work=$(mktemp -d)
# FUSE is not guaranteed on runners; an extracted AppImage runs the same bytes.
( cd "$work" && "$appimage" --appimage-extract >/dev/null 2>&1 )
if [ ! -x "$work/squashfs-root/AppRun" ]; then
  note "FAIL could not extract the AppImage" | tee -a "$RESULTS"
  exit 1
fi
note "bundle size: $(du -sh "$work/squashfs-root" | cut -f1)"
note "bundled gst plugins: $(find "$work/squashfs-root" -path '*gst-plugins*' -name '*.so' | wc -l) libraries"

export DISPLAY=:99
# The screen is the window size, so a screenshot is the app and nothing else.
Xvfb :99 -screen 0 1280x860x24 >"$OUT/xvfb.log" 2>&1 &
XVFB=$!
sleep 2

# The runner is a container: it cannot create the user namespaces WebKit's web
# process sandbox needs, and WebKit then logs "internallyFailedLoadTimerFired"
# while some subresources fail. That is the runner, not the app, so the sandbox
# is off for the smoke run and the screenshots show what a desktop shows.
VULCAN_SMOKE_OUT="$LOG" WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 \
  dbus-run-session -- "$work/squashfs-root/AppRun" >"$APP_LOG" 2>&1 &
APP=$!
sleep 3

# scrot is the fast path; ImageMagick's import is the fallback. Without either
# there are no pixels to judge, so say so instead of reporting a flat image.
if command -v scrot >/dev/null 2>&1; then
  shot() { scrot "$1" >/dev/null 2>&1 || true; }
elif command -v import >/dev/null 2>&1; then
  shot() { import -window root "$1" >/dev/null 2>&1 || true; }
else
  printf '/\t-\t0\t1\tFAIL no screenshot tool (scrot or imagemagick import)\n' >> "$RESULTS"
  note "FAIL no screenshot tool on this runner"
  exit 1
fi

# ImageMagick 6 (identify/convert) on ubuntu-22.04, ImageMagick 7 (magick) elsewhere.
if command -v magick >/dev/null 2>&1; then
  img_colors() { magick identify -format '%k' "$1" 2>/dev/null || echo 0; }
  img_mean()   { magick "$1" -colorspace gray -format '%[fx:mean]' info: 2>/dev/null || echo 1; }
else
  img_colors() { identify -format '%k' "$1" 2>/dev/null || echo 0; }
  img_mean()   { convert "$1" -colorspace gray -format '%[fx:mean]' info: 2>/dev/null || echo 1; }
fi

measure() { # file -> "colors mean"
  local f=$1
  if [ ! -s "$f" ]; then printf '0 1'; return; fi
  printf '%s %s' "$(img_colors "$f")" "$(img_mean "$f")"
}

verdict_for() { # colors mean
  local colors=$1 mean=$2
  if [ "$colors" -lt 200 ]; then echo "FAIL flat image ($colors colours)"; return; fi
  if awk "BEGIN{exit !($mean > 0.7)}"; then echo "FAIL near-white (mean $mean)"; return; fi
  echo "OK"
}

fails=0
cursor=0
finished=0
deadline=$(( $(date +%s) + 200 ))

while [ "$(date +%s)" -lt "$deadline" ]; do
  if [ -f "$LOG" ]; then
    total=$(wc -l < "$LOG")
    while [ "$cursor" -lt "$total" ]; do
      cursor=$((cursor + 1))
      line=$(sed -n "${cursor}p" "$LOG")
      case "$line" in
        step*)
          route=${line#step }
          [ -z "$route" ] && route=/
          sleep 1   # the app only announces a screen once it has painted
          slug=$(printf '%s' "$route" | tr '/' '_' | sed 's/^_//;s/_$//')
          [ -z "$slug" ] && slug=home
          name=$(printf '%02d-%s.png' "$cursor" "$slug")
          shot "$OUT/$name"
          read -r colors mean <<<"$(measure "$OUT/$name")"
          if [ "$colors" -lt 200 ]; then
            # A screen caught mid-paint is not a broken screen: look again.
            sleep 3
            shot "$OUT/$name"
            read -r colors mean <<<"$(measure "$OUT/$name")"
          fi
          verdict=$(verdict_for "$colors" "$mean")
          case "$verdict" in FAIL*) fails=$((fails + 1));; esac
          printf '%s\t%s\t%s\t%s\t%s\n' "$route" "$name" "$colors" "$mean" "$verdict" >> "$RESULTS"
          ;;
        done) finished=1 ;;
      esac
    done
  fi
  [ "$finished" = 1 ] && break
  sleep 2
done

if ! pgrep -f 'WebKitWebProcess' >/dev/null; then
  printf '/\t-\t0\t1\tFAIL web process died (white window)\n' >> "$RESULTS"
  fails=$((fails + 1))
fi
if [ "$finished" != 1 ]; then
  printf 'walk\t-\t0\t1\tFAIL walk did not finish in time\n' >> "$RESULTS"
  fails=$((fails + 1))
fi

shot "$OUT/99-final.png"
kill "$APP" 2>/dev/null; sleep 1; pkill -f vulcan-desktop 2>/dev/null
kill "$XVFB" 2>/dev/null
wait 2>/dev/null

note "--- app log (tail)"
tail -15 "$APP_LOG" 2>/dev/null | sed 's/^/  /'

if [ "$fails" -gt 0 ]; then
  note "smoke: $fails check(s) failed"
  exit 1
fi
note "smoke: every screen rendered"
