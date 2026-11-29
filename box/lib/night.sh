# shellcheck shell=bash
# The nightly window. Success means: a new generation was checked, verified, published and the
# disk was locked again. Re-processing, sending a pending ack or a partial transfer is not success.
#
#   clock check -> pending ack -> ask "latest" (disk locked) -> fetch + check the list (disk locked)
#   -> find the USB disk -> LUKS open -> mount -> sync -> verify -> publish -> retention
#   -> maintenance -> unmount -> LUKS close -> ack -> alarm if needed

record_run() {   # record_run <result> [id] [bytes] [seconds] [detail]
  printf 'result=%s\nid=%s\nbytes=%s\nseconds=%s\ndetail=%s\nat=%s\n' \
    "$1" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "$(now)" > "$ST_LAST_RUN"
}

send_pending_ack() {
  local p
  p=$(cat "$ST_PENDING_ACK" 2>/dev/null || true)
  [ -n "$p" ] || return 0
  # shellcheck disable=SC2086  # "<id> <verdict>"
  if [[ $p =~ ^[0-9TZ-]+( (tamam|uyari|supheli))?$ ]] && remote ack $p >/dev/null; then ack_record $p; rm -f "$ST_PENDING_ACK"; fi
}

# The acks the server took, one line each ("<id> <verdict> <epoch>"), for the page's timeline.
# Kept on the SD card: the ack is sent after the disk is locked.
ack_record() {   # ack_record <id> [verdict]
  valid_id "$1" || return 0
  { tail -n 199 "$ST_ACKS" 2>/dev/null || true; printf '%s %s %s\n' "$1" "${2:-tamam}" "$(now)"; } > "$ST_ACKS.new"
  chmod 0644 "$ST_ACKS.new"; mv -f "$ST_ACKS.new" "$ST_ACKS"
}

# Ask for the newest published generation until the end of the polling interval.
wait_for_generation() {   # prints the new id; returns 1 when none arrived
  local last=$1 first_fill=$2 deadline id
  deadline=$(date -d "$(date -d "@$(now)" +%F) $POLL_UNTIL" +%s)
  while :; do
    id=$(remote latest 2>/dev/null | head -1 || true)
    if valid_id "$id" && [[ $id > $last ]] && [ "$(id_epoch "$id")" -le $(( $(now) + 3600 )) ]; then
      echo "$id"; return 0
    fi
    [ -n "$first_fill" ] && return 1
    [ "$(now)" -lt "$deadline" ] || return 1
    sleep "$POLL_EVERY"
  done
}

budget_left() {   # seconds left in the window, minus a reserve
  local start=$1 reserve=$2
  [ -n "${FIRST_FILL:-}" ] && { echo 172800; return; }
  echo $(( MAX_MIN * 60 - ( $(now) - start ) - reserve ))
}

night_run() {   # night_run [first-fill]
  need_config SERVER LUKS_UUID
  FIRST_FILL=${1:-}
  take_lock
  if disk_is_open; then disk_close || true; fi
  # Without a clock it can believe the box takes nothing tonight (and does not ask the server).
  local clock
  clock=$(clock_check)
  if [ "$clock" != ok ]; then
    record_run clock_untrusted "" "" "" "$clock"
    notify clock_untrusted high N_CLOCK_UNTRUSTED "$(msg "CLOCK_${clock^^}")"
    led_update; return 0
  fi
  send_pending_ack
  paused_report

  local last id w start
  last=$(cat "$ST_LAST_PUBLISHED" 2>/dev/null || true)
  if ! id=$(wait_for_generation "$last" "$FIRST_FILL"); then
    record_run no_generation
    [ -z "$FIRST_FILL" ] && notify no_generation high N_NO_GENERATION "${last:-none}"
    led_update; return 0
  fi

  # The list is fetched and checked while the disk is still locked.
  w=$RUN_DIR/work; rm -rf "$w"; install -d -m 0755 "$w"
  install -d -o "$RSYNC_USER" -g "$RSYNC_USER" -m 0755 "$INCOMING"
  find "$INCOMING" -mindepth 1 -delete
  rsync_opts
  if ! sandbox "$RSYNC_USER" "$INCOMING" 600 net -- "${RSYNC_OPTS[@]}" --max-size="$LIST_MAX_SIZE" \
       -e "$(ssh_e)" "$SERVER_USER@$SERVER:$id.list" "$INCOMING/" || [ ! -f "$INCOMING/$id.list" ]; then
    record_run list_fetch_failed "$id"; notify list_fetch high N_LIST_FETCH "$id"; led_update; return 1
  fi
  install -m 0644 "$INCOMING/$id.list" "$w/list"
  local reason
  if ! reason=$(verify list "$w/list" "$id"); then
    [[ $reason =~ ^LIST_[A-Z_]+$ ]] || reason=LIST_ERROR
    record_run list_rejected "$id" "" "" "$reason"; notify list_rejected high N_LIST_REJECTED "$id" "$reason"
    led_update; return 1
  fi

  start=$(now)
  disk_open || { record_run disk_error "$id"; led_update; return 1; }
  if [ -d "$GEN_DIR/gen-$id" ]; then
    publish_recover "$id"
    if [ -s "$AUDIT/meta/$id" ]; then log "$id is already published; finishing the remaining steps"; finish "$id" "$start"; return 0; fi
  fi
  if ! disk_make_room; then
    disk_close || true
    record_run disk_full "$id"; notify disk_full urgent N_DISK_FULL; led_update; return 1
  fi
  if ! transfer_and_verify "$id" "$last" "$w" "$start"; then return 1; fi
  finish "$id" "$start"
}

# Returns 1 after it has recorded, notified and closed the disk itself.
transfer_and_verify() {   # <id> <last published> <work dir> <start>
  local id=$1 last=$2 w=$3 start=$4 prev=/dev/null t
  [ -n "$last" ] && [ -f "$AUDIT/liste/$last.list" ] && prev=$AUDIT/liste/$last.list
  # staging: writable snapshot of the last published generation; a half-filled one is kept
  if [ ! -d "$STAGING" ]; then
    if [ -n "$last" ] && [ -d "$GEN_DIR/gen-$last" ]; then btrfs -q subvolume snapshot "$GEN_DIR/gen-$last" "$STAGING"
    else btrfs -q subvolume create "$STAGING"; fi
  fi
  find -P "$STAGING" -xdev ! -user "$RSYNC_USER" -exec chown -h "$RSYNC_USER:$RSYNC_USER" {} + 2>/dev/null || true
  # damaged copies (holes) are removed so tonight's transfer pulls them again; size and mtime alone
  # would let rsync skip them for ever. Pulled again, they are read back below like any touched file.
  holes_find "$STAGING" > "$w/holes" || true
  if [ -s "$w/holes" ]; then
    log "staging: $(count "$w/holes") damaged file(s) with holes, pulled again tonight"
    ( cd "$STAGING" && tr '\n' '\0' < "$w/holes" | xargs -0 -r rm -f -- )
  fi
  touch "$w/t0"; sleep 1
  cp "$w/t0" "$ST_MARK" 2>/dev/null || true
  # bytes used on the disk as the transfer starts (after disk_make_room): the page shows the growth since
  df -P -B1 "$MNT" 2>/dev/null | awk 'NR == 2 { print $3 }' > "$w/used0" || true

  t=$(budget_left "$start" 900)
  if [ "$t" -le 300 ]; then
    abort_window partial "$id" N_NO_TIME "$id"; return 1
  fi
  rsync_opts
  light_set pulling
  if ! sandbox "$RSYNC_USER" "$STAGING" "$t" net -- "${RSYNC_OPTS[@]}" -e "$(ssh_e)" "$SERVER_USER@$SERVER:$id/" "$STAGING/"; then
    # why it stopped: the disk dropped off USB, the first fill is unfinished, or the night's time ran out
    if disk_dropped; then abort_window disk_error "$id" N_DISK_DROPPED
    elif [ -n "$FIRST_FILL" ]; then abort_window partial "$id" N_FIRST_FILL_PARTIAL
    else abort_window partial "$id" N_PARTIAL "$MAX_MIN"; fi
    return 1
  fi

  local r
  light_set checking
  if ! r=$(verify tree "$STAGING" "$w/list"); then
    if [ "$r" = TREE_TYPE ]; then
      btrfs -q subvolume delete "$STAGING" || true; rm -f "$ST_READBACK"
      abort_window rejected_tree "$id" N_TREE_TYPE "$id"
    else
      abort_window tree_mismatch "$id" N_TREE_MISMATCH "$id"
    fi
    return 1
  fi

  # what to read back: list difference (new or other hash) + everything the transfer touched
  list_diff "$prev" "$w/list" "$w"
  cat "$w/changed" "$w/added" | LC_ALL=C sort -u > "$w/listdiff"
  verify ctime "$STAGING" "$w/t0" > "$w/ctime"
  LC_ALL=C sort -u "$w/listdiff" "$w/ctime" > "$w/verify"
  cp "$w/verify" "$ST_VERIFY_SET"

  t=$(budget_left "$start" 300)
  [ "$t" -gt 60 ] || { abort_window partial "$id" N_NO_TIME "$id"; return 1; }
  # The read-back resumes across windows: a file read back in an earlier window and not touched
  # since (same ctime and size) keeps its hash. Before, a read-back set larger than one window
  # (a big first difference over USB 2) ran out of time every night and never finished.
  readback_split "$w"
  log "read-back: $(count "$w/cached") file(s) already read back in an earlier window, $(count "$w/todo") to read"
  local todo=$w/todo cut=0 rc=0 hs hb
  if [ "${PURSER_FAULT:-}" = readback_cut ]; then   # test: the window ends halfway through the read-back
    head -n $(( ( $(count "$w/todo") + 1 ) / 2 )) "$w/todo" > "$w/todo.cut"; todo=$w/todo.cut; cut=1
  fi
  # read back from the disk, not from memory: without this the hash reads the page cache rsync just
  # filled, and data that never reached the disk still verifies (seen on the bench box, Nov 2026)
  sync; { echo 3 > /proc/sys/vm/drop_caches; } 2>/dev/null || true
  hs=$(now)
  VERIFY_TIMEOUT=$t verify hash "$STAGING" < "$todo" > "$w/hashed" || rc=$?
  readback_save "$w"
  if [ "$rc" -ne 0 ] || [ "$cut" = 1 ]; then
    if [ "$cut" = 1 ] || [ $(( $(now) - hs )) -ge $(( t - 15 )) ]; then
      abort_window partial "$id" N_READBACK_PARTIAL "$id"; return 1
    fi
    abort_window verify_failed "$id" N_VERIFY_FAILED "$id"; return 1
  fi
  hb=$(sed -n 's/^#bytes //p' "$w/hashed"); hb=$(LC_ALL=C printf %.0f "${hb:-0}" 2>/dev/null) || hb=0   # may be 7.05e+11
  BYTES=$(( hb + $(cat "$w/cached.bytes") ))
  { grep -v '^#' "$w/hashed" || true; cat "$w/cached"; echo "#bytes $BYTES"; } > "$w/actual"
  hash_compare "$w"

  # list hash changed but the file was not transferred (size and mtime kept): pull it again
  # by checksum; if the content then matches, the server changed it silently.
  local stale lied other
  stale=$(count "$w/bad.stale"); lied=$(count "$w/bad.lied")
  if [ "$stale" -gt 0 ]; then
    t=$(budget_left "$start" 300)
    sandbox "$RSYNC_USER" "$STAGING" "$t" net -- "${RSYNC_OPTS[@]}" -c --files-from="$w/bad.stale" \
      -e "$(ssh_e)" "$SERVER_USER@$SERVER:$id/" "$STAGING/" || true
    VERIFY_TIMEOUT=$t verify hash "$STAGING" < "$w/bad.stale" > "$w/actual2" || true
    awk -v st="$w/bad.stale" 'BEGIN { while ((getline l < st) > 0) want[l] = 1 }
         NR == FNR { if (!/^#/) a[substr($0, 67)] = substr($0, 1, 64); next }
         !/^# / { p = substr($0, 67); if ((p in want) && (!(p in a) || a[p] != substr($0, 1, 64))) print p }' \
      "$w/actual2" "$w/list" > "$w/bad.still"
    cat "$w/bad.still" >> "$w/bad.other"
  fi
  holes_find "$STAGING" >> "$w/bad.other" || true
  other=$(count "$w/bad.other")
  if [ "$other" -gt 0 ]; then
    abort_window verify_failed "$id" N_VERIFY_FAILED "$id"; return 1
  fi

  WARN=() SUSPECT=()
  signals "$prev" "$w/list" "$id" "$BYTES" "$w"
  [ "$lied" -gt 0 ] && SUSPECT+=("list_hash_lie/$lied")
  if [ "$stale" -gt 0 ] && [ "$(count "$w/bad.still")" -eq 0 ]; then SUSPECT+=("silent_change/$stale"); fi

  # The stored list describes what is on the disk: hashes the server lied about are replaced.
  awk -v lies="$w/bad.lied" 'BEGIN { while ((getline l < lies) > 0) lie[l] = 1 }
       NR == FNR { if (!/^#/) a[substr($0, 67)] = substr($0, 1, 64); next }
       /^# / { print; next }
       { p = substr($0, 67); if (p in lie) print a[p] "  " p; else print }' "$w/actual" "$w/list" > "$w/stored.list"
  publish "$id" "$w" "$start" "$last" "$prev"
}

# What the page's timeline shows about a generation besides its audit record (meta): total size
# and file count, the difference to the generation published before it, and what the server's
# list said about its sources. Counts and source names only, never a path. Written at publish
# time (origin "gece"); generations published before 1.2 get one from their stored lists
# (origin "sonradan", summary_backfill).
tree_size() {   # tree_size <dir> -> "<bytes> <files>"
  ( cd "$1" && find -P . -xdev -type f -printf '%s\n' ) | awk '{ b += $1; n++ } END { printf "%.0f %d\n", b, n }'
}
list_header() { sed -n "s/^# $2=//p" "$1" | head -1; }   # list_header <list> <key>

summary_lines() {   # summary_lines <tree> <list> <previous id|""> <previous list|/dev/null> <origin>
  local tree=$1 list=$2 prev=$3 plist=$4 origin=$5 d bytes files pb v
  read -r bytes files < <(tree_size "$tree")
  printf 'toplam=%s\ntoplam_dosya=%s\n' "$bytes" "$files"
  [ -n "$prev" ] && printf 'onceki=%s\n' "$prev"
  # without the previous list (removed by hand) the counts would read as "everything added"
  if [ -z "$prev" ] || [ -f "$plist" ]; then
    if [ -s "$plist" ]; then
      install -d -m 0755 "$RUN_DIR"
      d=$(mktemp -d "$RUN_DIR/ozet.XXXXXX") || { printf 'kaynak=%s\n' "$origin"; return 0; }   # a summary never stops a night
      list_diff "$plist" "$list" "$d"
      printf 'eklenen=%s\nsilinen=%s\ndegisen=%s\n' "$(count "$d/added")" "$(count "$d/deleted")" "$(count "$d/changed")"
      rm -rf "$d"
    else   # first generation (list_diff's NR == FNR cannot tell an empty first file from the second)
      printf 'eklenen=%s\nsilinen=0\ndegisen=0\n' "$(awk '!/^# / { n++ } END { print n + 0 }' "$list")"
    fi
  fi
  if [ -n "$prev" ]; then
    pb=$(kv_get "$SUMMARY/$prev" toplam)
    if ! [[ $pb =~ ^[0-9]+$ ]] && [ -d "$GEN_DIR/gen-$prev" ]; then read -r pb _ < <(tree_size "$GEN_DIR/gen-$prev"); fi
    if [[ $pb =~ ^[0-9]+$ ]]; then printf 'fark=%s\n' "$(( bytes - pb ))"; fi
  fi
  v=$(list_header "$list" fresh); [[ $v =~ ^(yes|no)$ ]] && printf 'taze=%s\n' "$v"
  v=$(list_header "$list" clean); [[ $v =~ ^(yes|no|unknown)$ ]] && printf 'sunucu=%s\n' "$v"
  # the "<source> stale <N>h" parts of the server's note (written in its own alphabet A-Za-z0-9:._;, -)
  list_header "$list" note | tr ';' '\n' \
    | sed -n 's/^ *\([A-Za-z0-9._+-]\{1,64\}\) stale \([0-9]\{1,6\}\)h *$/bayat=\1\/\2/p' | head -20
  printf 'kaynak=%s\n' "$origin"
}

# Read-back progress kept across windows, one line per file of the staging area read back in an
# earlier window: "<ctime> <size> <sha256> <path>". A line counts only while the file's ctime and
# size are unchanged: any write by the transfer moves the ctime, and the rsync user cannot set it
# back. Paths have no spaces (the list check allows [A-Za-z0-9._/+-] only).
readback_split() {   # <work dir>: verify -> todo (paths to read), cached (sha256sum lines), cached.bytes
  local w=$1
  ( cd "$STAGING" && find -P . -xdev -type f -printf '%C@ %s %P\n' ) > "$w/stat"
  touch "$ST_READBACK"
  awk -v st="$w/stat" -v rb="$ST_READBACK" -v todo="$w/todo" -v cached="$w/cached" -v cb="$w/cached.bytes" '
    BEGIN { while ((getline l < st) > 0) { split(l, f, " "); c[f[3]] = f[1]; s[f[3]] = f[2] }
            while ((getline l < rb) > 0) { if (split(l, f, " ") == 4) { rc[f[4]] = f[1]; rs[f[4]] = f[2]; rh[f[4]] = f[3] } }
            printf "" > todo; printf "" > cached; b = 0 }
    { p = $0
      if ((p in rh) && (p in c) && rc[p] == c[p] && rs[p] == s[p]) { print rh[p] "  " p > cached; b += s[p] }
      else print p > todo }
    END { printf "%.0f\n", b > cb }' "$w/verify"
}

readback_save() {   # <work dir>: adds the files read back tonight (complete lines only) to the kept progress
  local w=$1
  awk -v st="$w/stat" '
    BEGIN { while ((getline l < st) > 0) { split(l, f, " "); c[f[3]] = f[1]; s[f[3]] = f[2] } }
    FILENAME == ARGV[1] { if (split($0, f, " ") == 4) keep[f[4]] = $0; next }
    length($0) > 66 && substr($0, 65, 2) == "  " && substr($0, 1, 64) !~ /[^0-9a-f]/ {
      p = substr($0, 67); if (p in c) keep[p] = c[p] " " s[p] " " substr($0, 1, 64) " " p }
    END { for (p in keep) print keep[p] }' "$ST_READBACK" "$w/hashed" > "$ST_READBACK.new"
  mv -f "$ST_READBACK.new" "$ST_READBACK"
}

# actual vs. list for the read-back set: lied = list claims "unchanged" but the content was
# transferred and differs; stale = list says changed but nothing was transferred; other = rest.
hash_compare() {   # <work dir>
  local w=$1
  awk -v ld="$w/listdiff" -v ct="$w/ctime" -v lied="$w/bad.lied" -v stale="$w/bad.stale" -v other="$w/bad.other" '
    BEGIN { while ((getline l < ld) > 0) d[l] = 1; while ((getline l < ct) > 0) c[l] = 1
            printf "" > lied; printf "" > stale; printf "" > other }
    NR == FNR { if (!/^#/) a[substr($0, 67)] = substr($0, 1, 64); next }
    !/^# / { p = substr($0, 67); h = substr($0, 1, 64)
      if (!((p in d) || (p in c))) next
      if (!(p in a)) { print p > other; next }
      if (a[p] == h) next
      if ((p in c) && !(p in d)) print p > lied
      else if ((p in d) && !(p in c)) print p > stale
      else print p > other }' "$w/actual" "$w/list"
}

abort_window() {   # abort_window <result> <id> <message key> [args]
  local result=$1 id=$2 key=$3; shift 3
  disk_close || true
  record_run "$result" "$id"
  case $result in partial) notify partial default "$key" "$@" ;; *) notify "$result" high "$key" "$@" ;; esac
  led_update
}

# Publish order survives a power cut: audit files are written as .pending first, then the
# read-only snapshot, then the audit files are renamed. A generation without audit files is
# finished from the .pending files or removed.
publish() {   # <id> <work dir> <start> <last published id|""> <its stored list|/dev/null>
  local id=$1 w=$2 start=$3 last=${4:-} prev=${5:-/dev/null} r
  {
    printf '%s=%s\n%s=%s\n%s=%s\n' "$META_BYTES" "$BYTES" "$META_FILES" "$(count "$w/verify")" "$META_SECONDS" "$(( $(now) - start ))"
    for r in "${WARN[@]}"; do printf '%s=%s\n' "$META_WARN" "$r"; done
    for r in "${SUSPECT[@]}"; do printf '%s=%s\n' "$META_SUSPECT" "$r"; done
  } > "$AUDIT/meta/.$id.pending"
  cp "$w/stored.list" "$AUDIT/liste/.$id.list.pending"
  install -d -m 0700 "$SUMMARY"
  summary_lines "$STAGING" "$w/stored.list" "$last" "$prev" gece > "$SUMMARY/.$id.pending"
  if [ ${#SUSPECT[@]} -gt 0 ]; then printf '%s\n' "${SUSPECT[@]}" > "$AUDIT/supheli/.$id.pending"; fi
  sync
  btrfs -q subvolume snapshot -r "$STAGING" "$GEN_DIR/gen-$id"
  [ "${PURSER_FAULT:-}" = after_snapshot ] && { log "fault injection: stopping after the snapshot"; exit 99; }
  publish_recover "$id"
  btrfs -q subvolume delete "$STAGING"
  rm -f "$ST_READBACK"
}

publish_recover() {   # finish renaming the audit files of a published generation
  local id=$1
  [ -e "$AUDIT/liste/.$id.list.pending" ] && mv -f "$AUDIT/liste/.$id.list.pending" "$AUDIT/liste/$id.list"
  [ -e "$AUDIT/supheli/.$id.pending" ] && mv -f "$AUDIT/supheli/.$id.pending" "$AUDIT/supheli/$id"
  [ -e "$SUMMARY/.$id.pending" ] && mv -f "$SUMMARY/.$id.pending" "$SUMMARY/$id"
  [ -e "$AUDIT/meta/.$id.pending" ] && mv -f "$AUDIT/meta/.$id.pending" "$AUDIT/meta/$id"
  if [ -d "$GEN_DIR/gen-$id" ] && [ ! -s "$AUDIT/meta/$id" ]; then
    log "gen-$id has no audit record; removing it so it is taken again"
    btrfs -q subvolume delete "$GEN_DIR/gen-$id"
  fi
  return 0
}

# After publishing: long-retention copy, retention, maintenance, disk locked, state, ack, alarm.
# Everything is read back from the meta file so an interrupted run resumes here.
finish() {   # <id> <start>
  local id=$1 start=$2 bytes warn suspect closed=1 verdict=tamam gb min left
  bytes=$(kv_get "$AUDIT/meta/$id" "$META_BYTES")
  warn=$(sed -n "s/^$META_WARN=\(..*\)/\1/p" "$AUDIT/meta/$id")
  suspect=$(sed -n "s/^$META_SUSPECT=\(..*\)/\1/p" "$AUDIT/meta/$id")
  cp "$AUDIT/liste/$id.list" "$ST_LAST_LIST"
  if long_cut_due "$id"; then long_cut "$id"; fi
  retention_apply
  left=$(budget_left "$start" $(( RESERVE_MIN * 60 )))
  # First generation: everything was just written and checked file by file against the list.
  # Reading the whole disk again (scrub, scan slice) adds hours and proves nothing new; the
  # monthly cycle starts from here.
  if [ ! -s "$ST_LAST_PUBLISHED" ]; then
    kv_set "$ST_MAINT" scrub_state "done"; kv_set "$ST_MAINT" scrub_done "$(now)"
    log "first generation: whole-disk read skipped, monthly scrub cycle starts now"
  else
    maintenance "$id" "$left"
  fi
  disk_usage_record
  generations_record
  cache_suspects
  suspect_state_sync
  disk_close || closed=0
  echo "$id" > "$ST_LAST_PUBLISHED"
  if [ -n "$(uncleared_suspects_cached)" ]; then uncleared_suspects_cached | head -1 > "$ST_SUSPECT_FLAG"
  else rm -f "$ST_SUSPECT_FLAG"; kv_set "$ST_MAINT" paused_since ""; echo "$id" > "$ST_LAST_SOUND"; fi
  [ -n "$warn" ] && verdict=uyari
  [ -n "$suspect" ] && verdict=supheli
  if remote ack "$id" "$verdict" >/dev/null 2>&1; then ack_record "$id" "$verdict"; else echo "$id $verdict" > "$ST_PENDING_ACK"; fi
  gb=$(human_gb "$bytes"); min=$(( ( $(now) - start + 59 ) / 60 ))
  local tail_key=N_TAIL_NONE
  [ $closed = 1 ] && tail_key=N_TAIL_DISK_LOCKED
  record_run "$verdict" "$id" "$bytes" "$(( $(now) - start ))" "$(printf "%s %s" "$suspect" "$warn" | tr "\n" " ")"
  if [ -n "$suspect" ]; then
    notify suspect urgent N_SUSPECT "$id" "$(reasons_text "$suspect")" "$(msg "$tail_key")"
  elif [ -n "$warn" ]; then
    notify warning default N_WARNING "$gb" "$min" "$(reasons_text "$warn")" "$(msg "$tail_key")"
  else
    log "$(msg N_DONE "$gb" "$min" "$(msg "$tail_key")")"
  fi
  led_update
}

# finish() runs after disk_close; the suspect list is cached while the disk is still open.
uncleared_suspects_cached() { cat "$RUN_DIR/uncleared" 2>/dev/null || true; }
cache_suspects() { install -d -m 0755 "$RUN_DIR"; uncleared_suspects > "$RUN_DIR/uncleared"; }

# Every night while deletion is paused: how long it has been.
paused_report() {
  local first since days
  first=$(cat "$ST_SUSPECT_FLAG" 2>/dev/null || true)
  [ -n "$first" ] || return 0
  since=$(kv_get "$ST_MAINT" paused_since)
  [ -n "$since" ] || { since=$(now); kv_set "$ST_MAINT" paused_since "$since"; }
  days=$(( ( $(now) - since ) / 86400 ))
  if [ "$days" -ge 1 ]; then notify deletion_paused high N_DELETION_PAUSED "$days"; fi
  return 0
}

reasons_text() {   # reasons_text "<code>\n<code>..." -> "text; text"
  local r out=() code rest a b c
  while IFS= read -r r; do
    [ -n "$r" ] || continue
    code=${r%%/*}; rest=${r#"$code"}; rest=${rest#/}
    IFS=/ read -r a b c <<< "$rest"
    local args=(); [ -n "${a:-}" ] && args+=("$a"); [ -n "${b:-}" ] && args+=("$b"); [ -n "${c:-}" ] && args+=("$c")
    if [ "$code" = prune_mass_delete ] && [ -n "${MSG[R_PRUNE_MASS_DELETE]:-}" ]; then
      out+=("$(msg R_PRUNE_MASS_DELETE "$c" "$b")")
    elif [[ $code =~ ^[a-z_]+$ ]] && [ -n "${MSG[R_${code^^}]:-}" ]; then out+=("$(msg "R_${code^^}" "${args[@]}")")
    else out+=("$(printf '%s' "$r" | tr -d '\000-\037\177|')"); fi   # reason text written by an older core
  done <<< "$1"
  local IFS=';'; printf '%s' "${out[*]}" | sed 's/;/; /g'
}
