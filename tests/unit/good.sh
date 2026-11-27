#!/bin/bash
# shellcheck disable=SC2034,SC2317  # variables are read by the sourced core; stubs are called indirectly
# "Verified good" (1.2): the mark a restore drill writes (denetim/iyi/<id>, yol=tatbikat), the hand
# mark at the box (good / ungood, yol=elle), what the box accepts from a file another machine wrote,
# the drill retention class (newest DRILL_KEEP drilled generations), the three-month reminder that
# never touches the light, the page's parser, and that the server has no way to place a mark.
. /src/tests/lib/assert.sh
. /src/tests/lib/box.sh
lab_reset
i1=2026-04-01T03-10Z i2=2026-04-02T03-10Z i3=2026-04-03T03-10Z i4=2026-04-04T03-10Z i5=2026-04-05T03-10Z
first_night "$i1"
night "$i2"; night "$i3"
# the server tries to place a mark: a file named like one, inside its own data
night_activity "$(dayof "$i4")" "$(dowof "$i4")"
mkdir -p /srv/src/dumps/denetim/iyi; printf 'yol=tatbikat\nat=1\nkaynaklar=dumps:eslesti\n' > "/srv/src/dumps/denetim/iyi/$i4"
publish_generation "$i4"; run_box "$i4"
eq "four nights taken" tamam "$(last)"
mount_disk
ok "the server's file landed inside the generation, under nesil/" test -f "$G/gen-$i4/dumps/denetim/iyi/$i4"
ok "... not in the box's audit area" not test -e "$A/iyi/$i4"
ok "the audit area has iyi/" test -d "$A/iyi"
umount_disk
rm -rf /srv/src/dumps/denetim
core
NOW=$(date +%s)
mark() {   # mark <id> <yol> <at> [kaynaklar]: as purser restore --test (or a hostile hand) would write it
  mount_disk; install -d -m 0700 "$A/iyi"
  { printf 'yol=%s\nat=%s\narac=1.2.0\n' "$2" "$3"; [ -n "${4:-}" ] && printf 'kaynaklar=%s\n' "$4"; } > "$A/iyi/$1"
  umount_disk
}
record() { disk_open >/dev/null 2>&1; generations_record; disk_close >/dev/null 2>&1; }
line() { grep "^$1 " "$ST/nesiller" | head -1; }

# --- a drill mark ---
clear_notes
mark "$i2" tatbikat $(( NOW - 86400 )) "pgdemo:acildi,borgdemo:okundu,resticdemo:denetlendi,dumps:eslesti"
record
l=$(line "$i2")
ok "the line carries the drill mark" grep -qw iyi=tatbikat <<< "$l"
ok "... its time" grep -qw "iyi_at=$(( NOW - 86400 ))" <<< "$l"
ok "... what came back" grep -qw "iyi_kaynak=pgdemo:acildi,borgdemo:okundu,resticdemo:denetlendi,dumps:eslesti" <<< "$l"
ok "... kept by the drill class" grep -qw iyi_sabit=1 <<< "$l"
ok "other generations carry no mark" not grep -q iyi= <<< "$(line "$i3")"
eq "the newest drill goes to the SD card (for the reminder)" "$i2 $(( NOW - 86400 ))" "$(kv_get "$ST/tatbikat" id) $(kv_get "$ST/tatbikat" at)"
eq "... with the first generation" "$(id_epoch "$i1")" "$(kv_get "$ST/tatbikat" ilk)"
ok "a new drill is reported" notified "Restore drill passed for generation $i2"
ok "... to the server, as a note" grep -q ' drill_ok$' "$NOTES"
record
eq "... once" 1 "$(ncount "Restore drill passed")"
ok "disk locked again" locked

# --- what the box does not accept ---
mount_disk
printf 'yol=tatbikat\nat=%s\n' "$NOW" > "$A/iyi/$i3"                       # a drill that names nothing
ln -sf "$A/iyi/$i2" "$A/iyi/$i4"                                            # a link
umount_disk
record
ok "a drill mark without results is ignored" not grep -q iyi= <<< "$(line "$i3")"
ok "a link is ignored" not grep -q iyi= <<< "$(line "$i4")"
for bad in "yol=hack" "yol=tatbikat;x" "at=12x" "kaynaklar=a:b;rm"; do
  mount_disk; rm -f "$A/iyi/$i3" "$A/iyi/$i4"
  { printf 'yol=tatbikat\nat=%s\nkaynaklar=dumps:eslesti\n' "$NOW"; echo "$bad"; } > "$A/iyi/$i3"; umount_disk
  core; disk_open >/dev/null 2>&1; g=$(good_read "$i3" || echo none); disk_close >/dev/null 2>&1
  case $bad in kaynaklar=*) eq "bad results ($bad): mark read, results dropped -> not a drill" none "$g" ;;
               *) eq "bad value ($bad) -> ignored" none "$g" ;; esac
done
# a mark on a suspect generation counts only once the suspicion is cleared
mount_disk; rm -f "$A/iyi/$i3"; printf 'mass_delete/dumps/80\n' > "$A/supheli/$i3"; umount_disk
mark "$i3" tatbikat "$NOW" "dumps:eslesti"
record
ok "drill mark on an uncleared suspect: ignored" not grep -q iyi= <<< "$(line "$i3")"
mount_disk; : > "$A/temiz/$i3"; umount_disk
record
ok "... counted once the suspicion is cleared" grep -qw iyi=tatbikat <<< "$(line "$i3")"

# --- the drill class: the newest DRILL_KEEP drilled generations are kept ---
mark "$i1" tatbikat $(( NOW - 3 * 86400 )) "dumps:eslesti"
disk_open >/dev/null 2>&1
eq "drilled, oldest drill first" "$i1 $i2 $i3" "$(drilled | sort -n | cut -d' ' -f2 | tr '\n' ' ' | sed 's/ $//')"
eq "the newest two are kept" "$i2 $i3" "$(drilled_keep | tr '\n' ' ' | sed 's/ $//')"
KEEP_DAILY=1 KEEP_WEEKLY=0 KEEP_MONTHLY=0
k=$(retention_keep)
ok "retention keeps the drilled ones" grep -qx "gen-$i2" <<< "$k"
ok "... both" grep -qx "gen-$i3" <<< "$k"
ok "an older drilled one returns to the calendar" not grep -qx "gen-$i1" <<< "$k"
rm -f "$AUDIT/supheli/$i3" "$AUDIT/temiz/$i3"
retention_apply >/dev/null 2>&1
ok "retention deleted the old drilled generation" not test -d "$GEN_DIR/gen-$i1"
ok "... and kept the two drilled" test -d "$GEN_DIR/gen-$i2" -a -d "$GEN_DIR/gen-$i3"
ok "... and the newest" test -d "$GEN_DIR/gen-$i4"
ok "a mark deletes nothing: its file stays" test -f "$GOOD/$i1"
# disk full: the drilled ones survive too (only the oldest dailies go)
disk_free_pct() { echo 0; }
disk_make_room >/dev/null 2>&1
ok "disk full: drilled generations are kept" test -d "$GEN_DIR/gen-$i2" -a -d "$GEN_DIR/gen-$i3"
unset -f disk_free_pct; core
disk_close >/dev/null 2>&1
KEEP_DAILY=14 KEEP_WEEKLY=8 KEEP_MONTHLY=12

# --- by hand at the box: good / ungood, with the code and the id typed back ---
c=$(code_generate); code_store "$c"
clear_notes
printf '%s\nnope\n' "$c" | $P good "$i4" > "$LOGDIR/good-abort.txt" 2>&1
ok "wrong id typed back: nothing marked" grep -q Cancelled "$LOGDIR/good-abort.txt"
printf '%s\n%s\n' "$c" "$i4" | $P good "$i4" > "$LOGDIR/good.txt" 2>&1
ok "the warning says it is a note, no drill" grep -q 'no drill proved' "$LOGDIR/good.txt"
l=$(line "$i4")
ok "hand mark on the line" grep -qw iyi=elle <<< "$l"
ok "... not kept by the drill class" not grep -qw iyi_sabit=1 <<< "$l"
eq "... and not counted as a drill" "$i3" "$(kv_get "$ST/tatbikat" id)"
ok "hand mark notified" notified "was marked good by hand at the box (no drill)"
ok "disk locked again" locked
printf '%s\n%s\n' "$c" "$i3" | $P good "$i3" > "$LOGDIR/good-drilled.txt" 2>&1
ok "a drilled generation needs no hand mark" grep -q 'already verified good by a restore drill' "$LOGDIR/good-drilled.txt"
mount_disk; printf 'x/y\n' > "$A/supheli/$i4"; rm -f "$A/iyi/$i4"; umount_disk
printf '%s\n%s\n' "$c" "$i4" | $P good "$i4" > "$LOGDIR/good-suspect.txt" 2>&1
ok "an uncleared suspect cannot be marked by hand" grep -q 'cannot be marked good' "$LOGDIR/good-suspect.txt"
mount_disk; ok "... no file" not test -e "$A/iyi/$i4"; rm -f "$A/supheli/$i4"; umount_disk
printf '%s\n%s\n' "$c" "$i4" | $P good 2026-01-01T00-00Z > "$LOGDIR/good-none.txt" 2>&1
ok "no such generation" grep -q 'There is no generation' "$LOGDIR/good-none.txt"
printf '%s\n%s\n' "$c" "$i2" | $P ungood "$i2" > "$LOGDIR/ungood.txt" 2>&1
ok "ungood removes the drill mark" not grep -q iyi= <<< "$(line "$i2")"
ok "... says nothing is deleted" grep -q 'Nothing is deleted' "$LOGDIR/ungood.txt"
ok "... the generation is still there" test -n "$(gens "gen-$i2")"
ok "ungood notified" notified "mark of $i2 was removed at the box"
printf '%s\n%s\n' "$c" "$i4" | $P ungood "$i4" > "$LOGDIR/ungood-none.txt" 2>&1
ok "ungood without a mark" grep -q 'has no verified-good mark' "$LOGDIR/ungood-none.txt"
rm -f "$ST_CODE" "$ST_CODE_LOCK"
ok "the console knows good and ungood (id checked)" grep -q 'clear|pin|good|ungood)' /usr/local/sbin/purser-console

# --- the three-month reminder: notification and page, never the light ---
core; clear_notes
printf 'id=%s\nat=%s\nilk=%s\n' "$i3" $(( NOW - 91 * 86400 )) $(( NOW - 200 * 86400 )) > "$ST/tatbikat"
rm -f "$ST_SENT_PREFIX"drill_old
led_update; before=$(cat /run/purser/light)
drill_reminder
ok "a drill older than 90 days is reminded" notified "The last restore drill was 91 days ago"
drill_reminder
eq "... at most once a month" 1 "$(ncount "The last restore drill was")"
led_update
eq "the light does not change for it" "$before" "$(cat /run/purser/light)"
s=$($P status 2>&1)
ok "status: the last drill" grep -q "^Last restore drill: .*, generation $i3 (91 days ago)" <<< "$s"
ok "status: due" grep -q '^Restore drill due: more than 90 days' <<< "$s"
printf 'ilk=%s\n' $(( NOW - 95 * 86400 )) > "$ST/tatbikat"; rm -f "$ST_SENT_PREFIX"drill_old
drill_reminder
ok "never drilled, 95 days after the first generation: reminded" notified "No restore drill yet, 95 days after the first generation"
printf 'id=%s\nat=%s\n' "$i3" $(( NOW - 10 * 86400 )) > "$ST/tatbikat"; rm -f "$ST_SENT_PREFIX"drill_old; clear_notes
drill_reminder
ok "a recent drill: no reminder" not notified "restore drill"

# --- the page ---
record
py() {
  python3 -I - <<EOF
import importlib.machinery, importlib.util, json, os, sys
ld = importlib.machinery.SourceFileLoader("u", "/usr/local/sbin/purser-ui")
sp = importlib.util.spec_from_loader("u", ld); u = importlib.util.module_from_spec(sp); ld.exec_module(u)
$(cat)
EOF
}
out=$(py <<'EOF'
g = {x["id"]: x for x in u.generations()}
for i in sorted(g):
    print(i, json.dumps(g[i].get("good"), sort_keys=True))
EOF
)
printf '%s\n' "$out" > "$LOGDIR/good-page.txt"
ok "page: drilled generation" grep -q "^$i3 {\"at\": [0-9]*, \"how\": \"drill\", \"kept\": true, \"sources\": \[{\"name\": \"dumps\", \"result\": \"eslesti\"}\]}" <<< "$out"
ok "page: no mark is null" grep -q "^$i4 null" <<< "$out"
cp "$ST/nesiller" /run/purser-test/nesiller.keep
{ echo "$i1 gunluk 5 hukum=tamam iyi=hack iyi_at=1"
  echo "$i2 gunluk 5 hukum=tamam iyi_at=5 iyi_sabit=1"
  echo "$i3 gunluk 5 hukum=tamam iyi=elle iyi_at=7 iyi_kaynak=a:b,<x>:y"
  echo "$i4 gunluk 5 hukum=tamam iyi=tatbikat iyi_at=9 iyi_kaynak=pg:acildi"; } > "$ST/nesiller"
out=$(py <<'EOF'
for x in u.generations():
    print(x["id"], json.dumps(x.get("good"), sort_keys=True))
EOF
)
eq "page parser: unknown kind / missing kind / bad results / good" \
  "$i1 null|$i2 null|$i3 {\"at\": 7, \"how\": \"hand\"}|$i4 {\"at\": 9, \"how\": \"drill\", \"sources\": [{\"name\": \"pg\", \"result\": \"acildi\"}]}" "$(paste -sd'|' <<< "$out")"
cp /run/purser-test/nesiller.keep "$ST/nesiller"
printf 'id=%s\nat=%s\nilk=%s\n' "$i3" $(( NOW - 100 * 86400 )) $(( NOW - 200 * 86400 )) > "$ST/tatbikat"
out=$(py <<'EOF'
d = u.drill(u.conf()); print(d["id"], d["days"], d["due"], d["never"], d["max_days"])
EOF
)
eq "page: the drill and the reminder" "$i3 100 True False 90" "$out"
printf 'ilk=%s\n' $(( NOW - 20 * 86400 )) > "$ST/tatbikat"
eq "page: never drilled, not due yet" "None 20 False True" "$(py <<< 'd = u.drill(u.conf()); print(d["id"], d["days"], d["due"], d["never"])')"
ok "page: the hand mark has its own look" grep -q 'isaret("iyi",NM.iyiEl,"elle")' /usr/local/lib/purser/ui/index.html
ok "page: drill values are written as text" not grep -qE 'innerHTML[^;]*(tb\.|good\.)' /usr/local/lib/purser/ui/index.html

done_testing
