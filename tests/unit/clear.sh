#!/bin/bash
# shellcheck disable=SC2034  # variables are read by the sourced core
# Clearing a suspicion from the page (1.2.1): the page checks the operation code itself and calls
# clear-nocode <id>; the same mark as the console's clear (temiz/<id>), deletion resumes when no other
# suspect is left, the light and the SD card's suspect state follow, and nothing happens for a generation
# that carries no suspicion or for an id that is not one. The page's request handler checks the id typed back
# before it spends a code attempt.
. /src/tests/lib/assert.sh
. /src/tests/lib/box.sh
lab_reset
i1=2026-05-01T03-10Z i2=2026-05-02T03-10Z i3=2026-05-03T03-10Z
first_night "$i1"; night "$i2"; night "$i3"
eq "three nights taken" tamam "$(last)"
core
record() { disk_open >/dev/null 2>&1; suspect_state_sync; generations_record; disk_close >/dev/null 2>&1; }

# --- two suspects; clearing one keeps deletion paused, clearing both resumes it ---
mount_disk; printf 'borg_segment_changed/borgdemo\n' > "$A/supheli/$i2"; printf 'mass_delete/dumps/80\n' > "$A/supheli/$i3"; umount_disk
record
ok "suspect state on the SD card" test -s "$ST_SUSPECT_FLAG"
eq "... the oldest uncleared suspect" "$i2" "$(cat "$ST_SUSPECT_FLAG")"
clear_notes
$P clear-nocode "$i2" > /run/purser-test/clear.out 2>&1; rc=$?
eq "clear-nocode on a suspect: exit 0" 0 "$rc"
mount_disk
ok "... writes the same mark as the console (temiz/<id>)" test -e "$A/temiz/$i2"
umount_disk
ok "... the disk is locked again" locked
eq "... the other suspect still holds deletion" "$i3" "$(cat "$ST_SUSPECT_FLAG")"
ok "... reported as cleared from the page" notified "was cleared from the box's page"
ok "... the generation list shows it cleared" grep -qw temiz=1 <<< "$(grep "^$i2 " "$ST/nesiller")"
$P clear-nocode "$i3" > /run/purser-test/clear.out 2>&1
ok "clearing the last suspect removes the suspect state" not test -e "$ST_SUSPECT_FLAG"
eq "... and the last sound generation follows the last published one" "$(cat "$ST_LAST_PUBLISHED")" "$(cat "$ST_LAST_SOUND")"

# --- nothing to clear, not an id ---
$P clear-nocode "$i1" > /run/purser-test/clear.out 2>&1; rc=$?
eq "a generation without a suspicion: exit 3" 3 "$rc"
mount_disk
ok "... no mark written" not test -e "$A/temiz/$i1"
umount_disk
for bad in "../../etc/passwd" "2026-05-01" ""; do
  $P clear-nocode "$bad" > /run/purser-test/clear.out 2>&1; rc=$?
  eq "not an id ('$bad'): exit 2" 2 "$rc"
done
ok "disk locked at the end" locked

# --- the page's handler: the id typed back is checked before the code ---
F=/run/purser-test/ui-clear; rm -rf "$F"; mkdir -p "$F/run"
out=$(RUN_DIR=$F/run python3 -I - <<EOF
import importlib.machinery, importlib.util, io, json
ld = importlib.machinery.SourceFileLoader("u", "/usr/local/sbin/purser-ui")
sp = importlib.util.spec_from_loader("u", ld); u = importlib.util.module_from_spec(sp); ld.exec_module(u)
calls = []
u.check_code = lambda code: calls.append(code) or 1
u.status = lambda: {"code_locked_s": 0}
class H(u.Page):
    def __init__(self, body):
        self.path = "/api/action"; self.headers = {"X-Purser": "1", "Content-Length": str(len(body)),
                                                    "Content-Type": "application/json", "Host": "x"}
        self.rfile = io.BytesIO(body); self.client_address = ("192.0.2.9", 1)
    def send(self, code, body, kind=None):
        print(code, body.get("error") or body.get("code"))
for d in ({"action": "clear", "id": "$i1", "confirm": "$i2", "code": "1"},
          {"action": "clear", "id": "../x", "confirm": "../x", "code": "1"},
          {"action": "clear", "id": "$i1", "confirm": "$i1", "code": "1"}):
    H(json.dumps(d).encode()).do_POST()
print("code checks", len(calls))
EOF
)
eq "page: a different id typed back is refused, a bad id too, before any code check; then the code is asked" \
  "400 bad_id 400 bad_id 403 wrong code checks 1" "$(tr '\n' ' ' <<< "$out" | sed 's/ $//')"
ok "the page offers the action for a suspect generation" grep -q 'supheKaldir:"clear"' /usr/local/lib/purser/ui/index.html
done_testing
