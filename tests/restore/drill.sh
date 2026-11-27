#!/bin/bash
# Inside the restore-test container (no network): real repositories, a Purser disk layout made from
# them, and purser restore --test against it. Then the box's own reader (good_read) on the mark.
# shellcheck disable=SC2317
set -uo pipefail
R=/src/source/purser-restore
pass=0 fail=0
ok() { local n=$1; shift; if "$@" >/dev/null 2>&1; then echo "  ok    $n"; pass=$((pass+1)); else echo "  FAIL  $n"; fail=$((fail+1)); fi; }
no() { local n=$1; shift; if "$@" >/dev/null 2>&1; then echo "  FAIL  $n"; fail=$((fail+1)); else echo "  ok    $n"; pass=$((pass+1)); fi; }
cd /t || exit 1
install -d -m 0755 /t/src /t/data /t/run
V=$(find /usr/lib/postgresql -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -n | tail -1); PGB=/usr/lib/postgresql/$V/bin
echo "== tools: PostgreSQL $V, $(pgbackrest version), $(borg --version), $(restic version | cut -d' ' -f1-2)"

# --- 1. real repositories ---
echo drill-cipher-pass > /t/pg.pass; echo drill-borg-pass > /t/borg.pass; echo drill-restic-pass > /t/restic.pass
chmod 0600 /t/*.pass
install -d -o postgres -m 0700 /t/pgdata /t/pglog
install -d -o postgres /t/src/pgbackrest /t/run/pgb
export PGBACKREST_CONFIG=/t/run/pgbackrest.conf
cat > "$PGBACKREST_CONFIG" <<C
[global]
repo1-path=/t/src/pgbackrest
repo1-cipher-type=aes-256-cbc
repo1-cipher-pass=drill-cipher-pass
archive-copy=y
start-fast=y
log-path=/t/run/pgb
lock-path=/t/run/pgb
log-level-console=warn
[demo]
pg1-path=/t/pgdata
pg1-socket-path=/t/run
pg1-port=5440
C
chmod 0644 "$PGBACKREST_CONFIG"
runuser -u postgres -- "$PGB/initdb" -D /t/pgdata -A trust >/dev/null
cat >> /t/pgdata/postgresql.conf <<C
listen_addresses = ''
unix_socket_directories = '/t/run'
port = 5440
archive_mode = on
archive_command = 'pgbackrest --config=/t/run/pgbackrest.conf --stanza=demo archive-push %p'
wal_level = replica
C
chmod 1777 /t/run
runuser -u postgres -- "$PGB/pg_ctl" -D /t/pgdata -l /t/pglog/log -w start >/dev/null
runuser -u postgres -- "$PGB/psql" -X -q -h /t/run -p 5440 -d postgres -c "CREATE TABLE tatbikat(k text); INSERT INTO tatbikat VALUES ('purser-drill-ok');"
runuser -u postgres -- pgbackrest --config="$PGBACKREST_CONFIG" --stanza=demo stanza-create
runuser -u postgres -- pgbackrest --config="$PGBACKREST_CONFIG" --stanza=demo --type=full backup
unset PGBACKREST_CONFIG
runuser -u postgres -- "$PGB/pg_ctl" -D /t/pgdata -m fast -w stop >/dev/null
ok "pgBackRest repository with a full backup" test -d /t/src/pgbackrest/backup/demo
printf 'known content %s\n' purser > /t/data/known.txt; head -c 200000 /dev/urandom > /t/data/blob.bin
export BORG_PASSPHRASE=drill-borg-pass BORG_BASE_DIR=/t/run/borg
borg init --encryption=repokey /t/src/borg && (cd /t && borg create /t/src/borg::a1 data)
unset BORG_PASSPHRASE
ok "borg repository with an archive" test -f /t/src/borg/config
RESTIC_PASSWORD=drill-restic-pass restic -q init -r /t/src/restic >/dev/null && (cd /t && RESTIC_PASSWORD=drill-restic-pass restic -q -r /t/src/restic backup data >/dev/null)
ok "restic repository with a snapshot" test -d /t/src/restic/snapshots
install -d /t/src/dumps; echo dump > /t/src/dumps/d.sql

# --- 2. a Purser disk made from them ---
mkdisk() {   # mkdisk <root> <id> [long]
  local root=$1 id=$2 g
  install -d "$root/nesil" "$root/denetim/liste" "$root/denetim/meta" "$root/denetim/supheli" "$root/denetim/temiz" "$root/denetim/pin" "$root/denetim/ozet" "$root/denetim/iyi"
  g=$root/nesil/gen-$id; [ "${3:-}" = long ] && g=$root/nesil/uzun-$id
  install -d "$g"; cp -a /t/src/pgbackrest /t/src/borg /t/src/restic /t/src/dumps "$g/"
  { echo "# purser-list 1"; echo "# generation=$id"; (cd "$g" && find . -type f -printf '%P\n' | sort | xargs -d '\n' sha256sum); } > "$root/denetim/liste/$id.list"
  printf 'bayt=1\ndosya=1\nsure=1\n' > "$root/denetim/meta/$id"
}
D=/t/disk; GOOD_ID=2026-11-20T01-40Z SUS_ID=2026-11-21T01-40Z BAD_ID=2026-11-22T01-40Z LONG_ID=2026-11-15T01-40Z
mkdisk $D $GOOD_ID; mkdisk $D $SUS_ID; mkdisk $D $BAD_ID; mkdisk $D $LONG_ID long
echo "suspect_reason" > $D/denetim/supheli/$SUS_ID
seg=$(find $D/nesil/gen-$BAD_ID/borg/data -type f | sort | tail -1); printf 'XXXX' | dd of="$seg" bs=1 seek=100 conv=notrunc status=none
OPTS=(--pg-start --pg-query "SELECT k FROM tatbikat" --pg-cipher-pass-file /t/pg.pass --borg-pass-file /t/borg.pass --restic-pass-file /t/restic.pass)

# --- 3. the drill on a read-only mount: passes, cannot write the mark ---
install -d /t/ro; mount --bind $D /t/ro && mount -o remount,bind,ro /t/ro
bash $R --mounted /t/ro --test $GOOD_ID "${OPTS[@]}" > /t/out-ro.txt 2>&1; rc=$?
sed 's/^/    | /' /t/out-ro.txt
ok "drill on a read-only disk passes" test $rc = 0
ok "  PostgreSQL opened and the known row came back" grep -q purser-drill-ok /t/out-ro.txt
ok "  every source has its result" grep -q 'DRILL PASSED: .*borg:okundu,dumps:eslesti,pgbackrest:acildi,restic:denetlendi' /t/out-ro.txt
ok "  read-only: no mark, the way to write it is printed" grep -q 'mark was not written' /t/out-ro.txt
no "  read-only: the disk got no file" test -e $D/denetim/iyi/$GOOD_ID
ok "  the scratch space is gone" sh -c '! ls -d /var/tmp/purser-drill.* 2>/dev/null'
ok "  no secret printed" sh -c '! grep -q "drill-cipher-pass\|drill-borg-pass\|drill-restic-pass" /t/out-ro.txt'
umount /t/ro

# --- 4. the drill on the read-write disk writes the mark ---
bash $R --mounted $D --test $GOOD_ID "${OPTS[@]}" --borg-extract data/known.txt > /t/out-rw.txt 2>&1; rc=$?
ok "drill passes and writes the mark" test $rc = 0 -a -f $D/denetim/iyi/$GOOD_ID
ok "  borg path extracted for real" grep -q 'borg:cikarildi' $D/denetim/iyi/$GOOD_ID
ok "  mark form: yol=tatbikat, at=, kaynaklar=, arac=" sh -c "grep -qx yol=tatbikat $D/denetim/iyi/$GOOD_ID && grep -qE '^at=[0-9]+$' $D/denetim/iyi/$GOOD_ID && grep -qE '^arac=' $D/denetim/iyi/$GOOD_ID"
ok "  the generation itself is untouched" sh -c "cd $D/nesil/gen-$GOOD_ID && grep -v '^#' $D/denetim/liste/$GOOD_ID.list | sha256sum --quiet -c"

# --- 5. suspect: drilled, never marked ---
bash $R --mounted $D --test $SUS_ID "${OPTS[@]}" > /t/out-sus.txt 2>&1; rc=$?
ok "suspect generation: the drill runs and passes" test $rc = 0
ok "  but no mark (suspicion not cleared)" sh -c "! test -e $D/denetim/iyi/$SUS_ID && grep -q 'not cleared' /t/out-sus.txt"

# --- 6. damaged: the list check fails; without it, borg fails ---
bash $R --mounted $D --test $BAD_ID "${OPTS[@]}" > /t/out-bad.txt 2>&1; rc=$?
ok "damaged generation: drill fails" test $rc != 0
ok "  list check reports it" grep -q 'DOES NOT MATCH' /t/out-bad.txt
no "  no mark" test -e $D/denetim/iyi/$BAD_ID
bash $R --mounted $D --test $BAD_ID "${OPTS[@]}" --no-list-check > /t/out-bad2.txt 2>&1; rc=$?
sed -n '/borg/p' /t/out-bad2.txt | sed 's/^/    | /'
ok "  without the list check the tool itself finds it" test $rc != 0
no "  still no mark" test -e $D/denetim/iyi/$BAD_ID

# --- 7. wrong cipher pass: fails, no mark ---
echo wrong > /t/pg.wrong
bash $R --mounted $D --test $LONG_ID --pg-start --pg-cipher-pass-file /t/pg.wrong --borg-pass-file /t/borg.pass --restic-pass-file /t/restic.pass > /t/out-wrong.txt 2>&1; rc=$?
ok "wrong pgBackRest cipher pass: drill fails, no mark" sh -c "[ $rc != 0 ] && ! test -e $D/denetim/iyi/$LONG_ID"

# --- 8. weekly/monthly copy: --type=none ---
bash $R --mounted $D --test $LONG_ID "${OPTS[@]}" > /t/out-long.txt 2>&1; rc=$?
grep -E 'type=|PostgreSQL|PASSED|FAILED' /t/out-long.txt | sed 's/^/    | /'
ok "long-retention copy: restored with --type=none, opened, marked" sh -c "[ $rc = 0 ] && grep -q 'type=none' /t/out-long.txt && test -f $D/denetim/iyi/$LONG_ID"

# --- 9. the list ---
bash $R --mounted $D --list > /t/out-list.txt 2>&1
sed 's/^/    | /' /t/out-list.txt
bash /src/source/purser restore --mounted $D --list > /t/out-list2.txt 2>&1
ok "the purser command runs it without an installation (unpacked package, repository)" cmp -s /t/out-list.txt /t/out-list2.txt
ok "list shows the drill mark and the suspect" sh -c "grep -q '$GOOD_ID.*verified-good(drill' /t/out-list.txt && grep -q '$SUS_ID.*SUSPECT' /t/out-list.txt"

# --- 10. the box reads the mark the tool wrote ---
(
  export PURSER_LIB=/src/box/lib PURSER_CONF=/nonexistent MNT=$D
  # shellcheck source=/dev/null
  # shellcheck source=/dev/null
  . /src/box/lib/common.sh
  # shellcheck source=/dev/null
  . /src/box/lib/retention.sh
  load_config; MNT=$D; frozen_names
  logger() { :; }
  g=$(good_read $GOOD_ID) && [ "${g%% *}" = tatbikat ] && echo "box reads: $g" && ! good_read $SUS_ID && [ "$(drilled_keep | sort | tr '\n' ' ')" = "$LONG_ID $GOOD_ID " ]
) > /t/out-box.txt 2>&1; rc=$?
sed 's/^/    | /' /t/out-box.txt
ok "the box's good_read accepts the tool's mark, keeps both drilled generations" test $rc = 0

# --- 11. the real disk path: LUKS2 + btrfs on a loop device, --disk ---
truncate -s 1200M /t/luks.img
L=$(losetup -f | grep -o "/dev/loop[0-9]*"); [ -e "$L" ] || mknod "$L" b 7 "${L#/dev/loop}"
losetup "$L" /t/luks.img
printf 'recovery-words-for-drill' | cryptsetup luksFormat -q --type luks2 --pbkdf pbkdf2 --pbkdf-force-iterations 1000 --key-file=- "$L"
printf 'recovery-words-for-drill' | cryptsetup open --key-file=- "$L" pt
mkfs.btrfs -q /dev/mapper/pt; install -d /t/m; mount /dev/mapper/pt /t/m
cp -a $D/. /t/m/; rm -f /t/m/denetim/iyi/*; sync; umount /t/m; cryptsetup close pt
before=$(sha256sum /t/luks.img | cut -c1-64)
printf 'wrong-words\n' | bash $R --disk "$L" --list > /t/out-luks0.txt 2>&1; rc=$?
ok "--disk: a wrong passphrase is refused" sh -c "[ $rc != 0 ] && grep -q 'did not open' /t/out-luks0.txt"
printf 'recovery-words-for-drill\n' | bash $R --disk "$L" --test $GOOD_ID --no-mark "${OPTS[@]}" > /t/out-luks1.txt 2>&1; rc=$?
ok "--disk --no-mark: drill passes" test $rc = 0
ok "  --no-mark: the disk is bit for bit unchanged (opened read-only)" test "$(sha256sum /t/luks.img | cut -c1-64)" = "$before"
printf 'recovery-words-for-drill\n' | bash $R --disk "$L" --test $GOOD_ID "${OPTS[@]}" > /t/out-luks2.txt 2>&1; rc=$?
tail -3 /t/out-luks2.txt | sed 's/^/    | /'
printf 'recovery-words-for-drill' | cryptsetup open --readonly --key-file=- "$L" pt && mount -o ro /dev/mapper/pt /t/m
ok "--disk: drill passes, the mark is on the disk" sh -c "[ $rc = 0 ] && grep -qx yol=tatbikat /t/m/denetim/iyi/$GOOD_ID"
ok "  the passphrase is never printed" sh -c '! grep -q recovery-words /t/out-luks*.txt'
umount /t/m; cryptsetup close pt
ok "  nothing left open (no mapping, no mount)" sh -c '! test -e /dev/mapper/purser-restore && ! grep -q purser-restore /proc/mounts'
losetup -d "$L"

echo "restore drill tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
