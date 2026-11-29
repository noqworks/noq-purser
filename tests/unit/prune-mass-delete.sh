#!/bin/bash
# shellcheck disable=SC2034,SC2317  # variables are read by the sourced core
# A pgBackRest weekly expire may remove most of a repository. It is a warning only when every
# deleted path is a complete old backup label or the oldest edge of the WAL archive.
. /src/tests/lib/assert.sh
. /src/tests/lib/box.sh
lab_reset
core
W=$(mktemp -d)
KINDS="pgbackrest:pgdemo:7"

label_paths() {   # label_paths <file> <label> <count>
  local out=$1 label=$2 count=$3 i
  for ((i = 1; i <= count; i++)); do printf 'pgdemo/backup/demo/%s/pg_data/base/1/%04d.zst\n' "$label" "$i"; done >> "$out"
  printf 'pgdemo/backup/demo/%s/backup.manifest\n' "$label" >> "$out"
}
wal_path() { printf 'pgdemo/archive/demo/16-1/0000000100000000/%024X-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.zst\n' "$1"; }
make_list() {   # make_list <id> <paths> <list>
  local id=$1 paths=$2 out=$3
  {
    printf '# purser-list 1\n# generation=%s\n# clean=yes\n# fresh=yes\n' "$id"
    awk '{ printf "%064d  %s\n", 1, $0 }' "$paths"
  } > "$out"
}
run_signals() {   # run_signals <id>
  WARN=() SUSPECT=()
  rm -f "$W"/{added,changed,deleted,k.added,k.changed,k.deleted,k.newpaths,new.ph,prev.ph,prune.deleted}
  signals "$W/prev" "$W/new" "$1" 1 "$W" >/dev/null 2>&1
}
base_paths() {   # base_paths <prev paths> <new paths>
  local prev=$1 new=$2 i
  : > "$prev"; : > "$new"
  printf 'pgdemo/backup/demo/backup.info\npgdemo/backup/demo/backup.info.copy\n' >> "$prev"
  printf 'pgdemo/backup/demo/backup.info\npgdemo/backup/demo/backup.info.copy\n' >> "$new"
  label_paths "$prev" 20261115-013500F 24
  label_paths "$new" 20261129-013500F 24
  printf 'pgdemo/archive/demo/16-1/0000000000000000/00000001.history-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.zst\n' >> "$prev"
  for i in 1 2 3 4 5 6; do wal_path "$i" >> "$prev"; done
  for i in 5 6 7 8; do wal_path "$i" >> "$new"; done
}
prepare() {   # prepare <id> <prev paths> <new paths>
  LC_ALL=C sort -u -o "$2" "$2"; LC_ALL=C sort -u -o "$3" "$3"
  make_list 2026-11-26T01-35Z "$2" "$W/prev"
  make_list "$1" "$3" "$W/new"
}

# Reduced 29 November incident: one new full remains, the prior full and the oldest WAL edge go.
base_paths "$W/pp" "$W/np"
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
eq "ordinary weekly expire is not suspect" "" "${SUSPECT[*]}"
ok "ordinary weekly expire has the prune mass warning" bash -c '[[ $1 == prune_mass_delete/pgdemo/* ]]' _ "${WARN[*]}"
eq "weekly cleanup warning text" "weekly cleanup: 30 files (88 percent) were deleted, in pgBackRest's normal pattern" \
  "$(reasons_text "$(printf '%s\n' "${WARN[@]}")")"
LANG_UI="tr"; load_messages
eq "haftalık temizlik uyarı metni" "haftalık temizlik: 30 dosya (yüzde 88) silindi, pgBackRest'in olağan kalıbında" \
  "$(reasons_text "$(printf '%s\n' "${WARN[@]}")")"
LANG_UI="en"; load_messages

# A label that still has one file in the new generation was cut from the inside.
base_paths "$W/pp" "$W/np"
printf 'pgdemo/backup/demo/20261115-013500F/backup.manifest\n' >> "$W/np"
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "deleting inside a label stays suspect" bash -c '[[ " $1 " == *" pgb_delete_in_label/pgdemo "* && " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# A newer WAL segment disappears while an older one remains.
base_paths "$W/pp" "$W/np"
wal_path 3 >> "$W/np"
sed -i "\|$(wal_path 6)|d" "$W/np"
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "deleting from the middle of WAL stays suspect" bash -c '[[ " $1 " == *" pgb_delete_mid_archive/pgdemo "* && " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# A large set outside pgBackRest's label/archive forms is not excused.
base_paths "$W/pp" "$W/np"
for i in $(seq 1 24); do printf 'pgdemo/unrecognised/%04d\n' "$i" >> "$W/pp"; done
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "out-of-pattern mass deletion stays suspect" bash -c '[[ " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# The same otherwise ordinary expire on Monday is not a weekly cleanup.
base_paths "$W/pp" "$W/np"
prepare 2026-11-30T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-30T01-35Z
ok "ordinary shape outside the prune day stays suspect" bash -c '[[ " $1 " == *" pgb_delete_offday/pgdemo "* && " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# Cleanup camouflage must not allow the attacker to remove every backup label.
: > "$W/pp"; : > "$W/np"
printf 'pgdemo/backup/demo/backup.info\n' >> "$W/pp"; printf 'pgdemo/backup/demo/backup.info\n' >> "$W/np"
label_paths "$W/pp" 20261122-013500F 24
for i in 1 2 3 4; do wal_path "$i" >> "$W/pp"; done
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "deleting every backup label stays suspect" bash -c '[[ " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# Another stanza cannot hide that the touched stanza has no full backup left.
: > "$W/pp"; : > "$W/np"
printf 'pgdemo/backup/demo/backup.info\n' >> "$W/pp"; printf 'pgdemo/backup/demo/backup.info\n' >> "$W/np"
label_paths "$W/pp" 20261122-013500F 24
printf 'pgdemo/backup/other/20261201-013500F/backup.manifest\n' >> "$W/pp"
printf 'pgdemo/backup/other/20261201-013500F/backup.manifest\n' >> "$W/np"
for i in 1 2 3 4 5 6; do wal_path "$i" >> "$W/pp"; done
for i in 5 6 7 8; do wal_path "$i" >> "$W/np"; done
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "another stanza cannot stand in for the deleted stanza" bash -c '[[ " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# An intact archive stream cannot hide that another stream was removed in full.
base_paths "$W/pp" "$W/np"
sed -i '\|pgdemo/archive/demo/16-1/|d' "$W/np"
for i in 100 101 102 103; do
  wal_path "$i" | sed 's|/16-1/|/17-1/|' >> "$W/np"
done
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "another archive stream cannot hide a removed stream" bash -c '[[ " $1 " == *" pgb_delete_mid_archive/pgdemo "* && " $1 " == *" mass_delete/pgdemo/"* ]]' _ "${SUSPECT[*]}"

# Only the verified pgBackRest paths leave ALL; another source's mass deletion still trips it.
base_paths "$W/pp" "$W/np"
for i in $(seq 1 100); do
  printf 'dumps/old-%04d\n' "$i" >> "$W/pp"
  [ "$i" -le 4 ] && printf 'dumps/old-%04d\n' "$i" >> "$W/np"
done
KINDS="pgbackrest:pgdemo:7 dir:dumps"
prepare 2026-11-29T01-35Z "$W/pp" "$W/np"
run_signals 2026-11-29T01-35Z
ok "ALL still sees non-prune mass deletion" bash -c '[[ " $1 " == *" mass_delete/ALL/"* ]]' _ "${SUSPECT[*]}"

done_testing
