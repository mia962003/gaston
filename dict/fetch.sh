#!/usr/bin/env bash
# Downloads the sources for dict/build.py into /tmp. Tries kaikki's known file names,
# then any .jsonl link on the French index page.
set -euo pipefail
UA="gaston-dictionary (https://github.com/mia962003/gaston)"
BASE="https://kaikki.org/dictionary/French"
got=""
for f in kaikki.org-dictionary-French.jsonl.gz kaikki.org-dictionary-French.jsonl; do
  if curl -fsSL -A "$UA" -o "/tmp/$f" "$BASE/$f"; then got="/tmp/$f"; break; fi
done
if [ -z "$got" ]; then
  link=$(curl -fsSL -A "$UA" "$BASE/index.html" | grep -oE 'href="[^"]+\.jsonl(\.gz)?"' | head -1 | cut -d'"' -f2)
  [ -n "$link" ] && curl -fsSL -A "$UA" -o /tmp/kaikki.jsonl "$BASE/$link" && got=/tmp/kaikki.jsonl
fi
[ -z "$got" ] && { echo "could not download kaikki French data"; exit 1; }
case "$got" in *.gz) gunzip -c "$got" > /tmp/fr.jsonl ;; *) mv "$got" /tmp/fr.jsonl ;; esac
echo "kaikki: $(du -h /tmp/fr.jsonl | cut -f1), $(wc -l < /tmp/fr.jsonl) lines"
curl -fsSL -A "$UA" -o /tmp/freq.txt https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/fr/fr_50k.txt
echo "frequency list: $(wc -l < /tmp/freq.txt) words"
