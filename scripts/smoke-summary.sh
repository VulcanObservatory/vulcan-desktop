#!/bin/bash
# Writes the smoke result into the Action summary. Always exits 0: the summary
# must show up even when the run failed.
#
# usage: smoke-summary.sh <output-dir>

OUT="${1:-out}"
RESULTS="$OUT/results.tsv"

echo "### Smoke test — Linux app (Xvfb, real AppImage)"
echo

if [ ! -s "$RESULTS" ]; then
  echo "No measurements were written. The app did not start far enough to be tested."
  echo
  echo "App log:"
  echo '```'
  tail -30 "$OUT/app.log" 2>/dev/null
  echo '```'
  exit 0
fi

fails=$(grep -c 'FAIL' "$RESULTS" 2>/dev/null || true)
total=$(wc -l < "$RESULTS")

if [ "${fails:-0}" -gt 0 ]; then
  echo "**${fails} of ${total} checks failed.** This step does not block the release; the binaries above are published anyway."
else
  echo "**All ${total} checks passed:** the app opened, painted the site, and every main screen rendered."
fi
echo
echo "| Screen | Screenshot | Colours | Mean brightness | Result |"
echo "| --- | --- | --- | --- | --- |"
while IFS=$'\t' read -r route shot colors mean verdict; do
  [ -z "$route" ] && continue
  echo "| \`${route}\` | ${shot} | ${colors} | ${mean} | ${verdict} |"
done < "$RESULTS"

echo
echo "A blank or white window measures 1-2 colours; a rendered screen measures hundreds or thousands."
