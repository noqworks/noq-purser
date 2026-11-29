#!/bin/bash
# shellcheck disable=SC2034,SC2317  # variables are read by the sourced core; stubs are called indirectly
# The page's generation timeline: the summary written at night (size, file count, difference to the
# previous generation, what the server said about its sources), the acks the server took, pin and
# clear refreshing the list at once, summaries made later for generations published before 1.2,
# and the page's parser for old, new and hostile lines.
. /src/tests/lib/assert.sh
. /src/tests/lib/box.sh
lab_reset
i1=2026-03-01T03-10Z i2=2026-03-02T03-10Z i3=2026-03-03T03-10Z i4=2026-03-04T03-10Z
first_night "$i1"
night "$i2"
eq "two nights taken" tamam "$(last)"

# --- what the night wrote, against an independent count from the stored lists and the trees ---
paths() { awk '!/^# / { print substr($0, 67) "\t" substr($0, 1, 64) }' "$1" | LC_ALL=C sort; }
mount_disk
paths "$A/liste/$i1.list" > /run/purser-test/l1; paths "$A/liste/$i2.list" > /run/purser-test/l2
added=$(join -t $'\t' -v 2 /run/purser-test/l1 /run/purser-test/l2 | wc -l)
deleted=$(join -t $'\t' -v 1 /run/purser-test/l1 /run/purser-test/l2 | wc -l)
changed=$(join -t $'\t' /run/purser-test/l1 /run/purser-test/l2 | awk -F'\t' '$2 != $3' | wc -l)
size() { find "$1" -type f -printf '%s\n' | awk '{ b += $1 } END { printf "%.0f", b }'; }
b1=$(size "$G/gen-$i1") b2=$(size "$G/gen-$i2") f2=$(find "$G/gen-$i2" -type f | wc -l)
o=$A/ozet/$i2; cp "$o" /run/purser-test/ozet2
s() { sed -n "s/^$1=//p" "$2"; }
ok "a summary is stored on the disk next to the audit record" test -s "$o"
eq "total size = the tree's bytes" "$b2" "$(s toplam "$o")"
eq "file count = the tree's files" "$f2" "$(s toplam_dosya "$o")"
eq "added = paths only in tonight's list" "$added" "$(s eklenen "$o")"
eq "deleted = paths only in last night's list" "$deleted" "$(s silinen "$o")"
eq "changed = paths whose hash differs" "$changed" "$(s degisen "$o")"
ok "ordinary activity adds, deletes and changes files" test "$added" -gt 0 -a "$deleted" -gt 0 -a "$changed" -gt 0
eq "size difference to the previous generation" "$(( b2 - b1 ))" "$(s fark "$o")"
eq "previous generation named" "$i1" "$(s onceki "$o")"
eq "freshness as the server's list said" "$(sed -n 's/^# fresh=//p' "$A/liste/$i2.list")" "$(s taze "$o")"
eq "the server's own check as its list said" "$(sed -n 's/^# clean=//p' "$A/liste/$i2.list")" "$(s sunucu "$o")"
eq "made at night" gece "$(s kaynak "$o")"
eq "first generation: no previous, everything added" ":$(wc -l < /run/purser-test/l1)" "$(s onceki "$A/ozet/$i1"):$(s eklenen "$A/ozet/$i1")"
ok "no path is written into the summary" not grep -q '/.*/' "$o"
umount_disk

# --- the list on the SD card (the disk is locked while the page is up) ---
l=$(grep "^$i2 gunluk " "$ST/nesiller")
ok "the generation's line keeps the old three fields first" grep -qE "^$i2 gunluk [0-9]+ " <<< "$l"
for k in hukum=tamam "toplam=$b2" "eklenen=$added" "silinen=$deleted" "degisen=$changed" "fark=$(( b2 - b1 ))" "onceki=$i1" kaynak=gece; do
  ok "line carries $k" grep -qw -- "$k" <<< "$l"
done
ok "line carries the read-back count and time" grep -qE ' geri=[0-9]+ .*sure=[0-9]+' <<< "$l"
ok "not pinned yet" not grep -qw pin=1 <<< "$l"

# --- acks the server took; one that could not be sent; sent the next night ---
eq "both acks recorded with their verdict" "$i1 tamam|$i2 tamam" "$(awk '{ print $1, $2 }' "$ST/onaylar" | paste -sd'|')"
ok "ack time recorded" grep -qE "^$i2 tamam [0-9]{10}$" "$ST/onaylar"
night_activity 20260303 2; publish_generation "$i3"
chmod 0550 /srv/server/ack; run_box "$i3"; chmod 0770 /srv/server/ack
ok "a failed ack is not recorded as taken" not grep -q "^$i3 " "$ST/onaylar"
ok "... it is pending" grep -q "^$i3 tamam" "$ST/bekleyen-ack"

# --- the page's parser on the real state ---
py() {   # py <<< script: runs it with the installed purser-ui loaded as module "u"
  python3 -I - <<EOF
import importlib.machinery, importlib.util, json, os, sys
ld = importlib.machinery.SourceFileLoader("u", "/usr/local/sbin/purser-ui")
sp = importlib.util.spec_from_loader("u", ld); u = importlib.util.module_from_spec(sp); ld.exec_module(u)
$(cat)
EOF
}
out=$(py <<'EOF'
g = {x["id"]: x for x in u.generations()}
print(" ".join(sorted(g)))
for i in sorted(g):
    x = g[i]; print(i, x.get("verdict"), (x.get("ack") or {}).get("state"), x.get("added") is not None, x.get("total") is not None)
EOF
)
printf '%s\n' "$out" > "$LOGDIR/timeline-page.txt"
eq "the page lists the published generations, oldest first" "$i1 $i2 $i3" "$(head -1 <<< "$out")"
eq "night 2: verdict, ack taken, counts and size" "$i2 ok sent True True" "$(grep "^$i2 " <<< "$out")"
eq "night 3: ack waiting" "$i3 ok pending True True" "$(grep "^$i3 " <<< "$out")"
night "$i4"
ok "the pending ack is sent first the next night and recorded" grep -q "^$i3 tamam " "$ST/onaylar"
ok "... and tonight's too" grep -q "^$i4 tamam " "$ST/onaylar"
ok "no ack waiting" not test -e "$ST/bekleyen-ack"

# --- pin at the box: the list shows it at once, not only after the next night ---
core
c=$(code_generate); code_store "$c"
printf '%s\n' "$c" | $P pin "$i2" > "$LOGDIR/timeline-pin.txt" 2>&1
ok "pin marks the generation's line" grep -qE "^$i2 gunluk .* pin=1( |$)" "$ST/nesiller"
ok "other lines not pinned" not grep -qE "^$i4 .* pin=1( |$)" "$ST/nesiller"
ok "disk locked again" locked
rm -f "$ST_CODE" "$ST_CODE_LOCK"

# --- generations published before 1.2: the summary is made later from the stored lists ---
mount_disk; rm -f "$A/ozet/$i1" "$A/ozet/$i2"; umount_disk
disk_open >/dev/null 2>&1; generations_record; o2=$(cat "$A/ozet/$i2" 2>/dev/null); disk_close >/dev/null 2>&1
eq "made later: the same figures as at night" "$(grep -v '^kaynak=' /run/purser-test/ozet2)" "$(grep -v '^kaynak=' <<< "$o2")"
eq "... and says so" sonradan "$(sed -n 's/^kaynak=//p' <<< "$o2")"
ok "the list shows it" grep -qE "^$i2 gunluk .* kaynak=sonradan" "$ST/nesiller"
ok "disk locked again" locked

# --- the server's note: stale sources become counts and names, nothing else ---
d=/run/purser-test/tl; rm -rf "$d"; mkdir -p "$d/tree/a"; printf 'x%.0s' $(seq 1 100) > "$d/tree/a/f"
h=$(sha256sum "$d/tree/a/f" | cut -c1-64)
{ echo "# purser-list 1"; echo "# fresh=no"; echo "# clean=unknown"
  echo "# note=pgdemo hardlink;pgdemo stale 31h;borg.x stale 7h; evil stale 1h /etc;dumps verify FAIL"; echo "$h  a/f"; } > "$d/new.list"
out=$(summary_lines "$d/tree" "$d/new.list" "" /dev/null gece)
eq "summary of a crafted list" "toplam=100|toplam_dosya=1|eklenen=1|silinen=0|degisen=0|taze=no|sunucu=unknown|bayat=pgdemo/31|bayat=borg.x/7|kaynak=gece" "$(paste -sd'|' <<< "$out")"
{ echo "# purser-list 1"; echo "# fresh=maybe"; echo "# clean=yes;rm"; echo "$h  a/f"; } > "$d/odd.list"
eq "unknown header values are left out" "toplam=100|toplam_dosya=1|eklenen=1|silinen=0|degisen=0|kaynak=gece" "$(summary_lines "$d/tree" "$d/odd.list" "" /dev/null gece | paste -sd'|')"
eq "previous list missing: no counts (they would read as everything added)" "" \
  "$(summary_lines "$d/tree" "$d/new.list" 2026-02-28T03-10Z "$d/none.list" gece | grep -E '^(eklenen|silinen|degisen)=')"

# --- the parser: old lines, new lines, hostile values ---
S=/run/purser-test/tl/state; mkdir -p "$S"
{ echo "2026-01-01T03-10Z uzun 1200"
  echo "2026-01-02T03-10Z gunluk 34 hukum=uyari toplam=5000 toplam_dosya=7 eklenen=3 silinen=1 degisen=0 fark=-200 onceki=2026-01-01T03-10Z taze=no sunucu=no bayat=pg/31 uyari=stale_source/pg/2 uyari=big_transfer/4 uyari=prune_mass_delete/pg/87/29 pin=1 kaynak=gece"
  echo "2026-01-03T03-10Z gunluk 9 hukum=hack toplam=1e9 eklenen=12;rm fark=--3 onceki=../../x taze=maybe sunucu=sure bayat=../../etc/1 uyari=<b>x</b> suphe=mass_delete/ALL/62 suphe=Mass/x pin=yes temiz=1 x=1 kaynak=web"
  echo "2026-01-03T03-10Z uzun 9 aylik=1"
  echo "../2026-01-04 gunluk 1"; echo "2026-01-05T03-10Z gunluk -1"; echo "2026-01-06T03-10Z other 1"; } > "$S/nesiller"
printf '2026-01-02T03-10Z uyari 1767323400\nbad line\n' > "$S/onaylar"
out=$(STATE=$S py <<'EOF'
print(json.dumps(u.generations(), sort_keys=True))
EOF
)
printf '%s\n' "$out" > "$LOGDIR/timeline-parse.txt"
j() { python3 -I -c "import json,sys; g={x['id']: x for x in json.loads(sys.argv[1])}; print($2)" "$out"; }
eq "only well-formed ids and kinds are listed" "2026-01-01T03-10Z 2026-01-02T03-10Z 2026-01-03T03-10Z" "$(j "$out" '" ".join(sorted(g))')"
eq "old line: weekly copy, no details (the page shows —)" "True None None None" "$(j "$out" 'g["2026-01-01T03-10Z"].get("long"), g["2026-01-01T03-10Z"].get("verdict"), g["2026-01-01T03-10Z"].get("total"), g["2026-01-01T03-10Z"].get("ack")')"
eq "new line: every field" "warning 5000 7 3 1 0 -200 2026-01-01T03-10Z False no True ['stale_source/pg/2', 'big_transfer/4', 'prune_mass_delete/pg/87/29'] [{'h': 31, 'name': 'pg'}] sent" \
  "$(j "$out" '" ".join(str(x) for x in (lambda r: (r["verdict"], r["total"], r["files"], r["added"], r["deleted"], r["changed"], r["delta"], r["prev"], r["fresh"], r["server_check"], r["pinned"], r["warn"], r["stale"], r["ack"]["state"]))(g["2026-01-02T03-10Z"]))')"
eq "hostile values dropped; only the valid suspect code and the cleared mark stay" "['mass_delete/ALL/62'] True True" \
  "$(j "$out" '" ".join(str(x) for x in (lambda r: (r["suspect"], r.get("cleared"), r.get("monthly")))(g["2026-01-03T03-10Z"]))')"
eq "... nothing else of that line reached the page" "ack bytes cleared daily id long monthly stale suspect warn" \
  "$(j "$out" '" ".join(sorted(k for k in g["2026-01-03T03-10Z"]))')"
eq "published after the first recorded ack and never taken: missing" "missing" "$(j "$out" 'g["2026-01-03T03-10Z"]["ack"]["state"]')"
eq "the timeline writes box values as text only (one innerHTML: the fixed icons)" 1 \
  "$(sed -n '/^const NM=/,/^async function gonder/p' /usr/local/lib/purser/ui/index.html | grep -o 'innerHTML' | wc -l)"
eq "timeline strings in Turkish and English" 2 "$(grep -c 'nesilSay:"' /usr/local/lib/purser/ui/index.html)"
done_testing
