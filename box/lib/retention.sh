# shellcheck shell=bash
# Retention: 14 daily, 8 weekly, 12 monthly generations (defaults). History is deleted only by
# the box, on its own calendar; nothing the server says grants deletion.

generations() { find "$GEN_DIR" -mindepth 1 -maxdepth 1 -name "$1" -printf '%f\n' 2>/dev/null | LC_ALL=C sort; }

# Deletion is paused while any suspect generation has not been cleared at the console.
uncleared_suspects() {
  local s
  for s in "$AUDIT"/supheli/*; do
    [ -e "$s" ] || continue
    [ -e "$AUDIT/temiz/$(basename "$s")" ] || basename "$s"
  done
}
deletion_paused() { [ -n "$(uncleared_suspects | head -1)" ]; }

# While the disk is open: copy the suspect state to the SD card, so "status" can show the
# reason with the disk locked. The last sound generation is the one before the first uncleared
# suspect (an older core advanced it past a suspect; an adopted disk is corrected here).
suspect_state_sync() {
  local first sound
  first=$(uncleared_suspects | LC_ALL=C sort | head -1)
  if [ -z "$first" ]; then rm -f "$ST_SUSPECT_REASONS"; return 0; fi
  echo "$first" > "$ST_SUSPECT_FLAG"
  tr -d '\000-\010\013-\037\177' < "$AUDIT/supheli/$first" | head -20 > "$ST_SUSPECT_REASONS"
  sound=$(cat "$ST_LAST_SOUND" 2>/dev/null || true)
  if [ -z "$sound" ] || [[ ! $sound < $first ]]; then
    sound=$(find "$AUDIT/meta" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' | grep -E "$ID_RE" | LC_ALL=C sort \
            | awk -v f="$first" '$0 < f' | tail -1)
    if [ -n "$sound" ]; then echo "$sound" > "$ST_LAST_SOUND"; else rm -f "$ST_LAST_SOUND"; fi
  fi
}

# Weekly/monthly copies are cut from the first generation on or after the long-retention day
# of each week (the day the weekly full backup exists).
#
# Retention never trusts a date. Generation ids come from the server and the box clock comes
# from the network, so both may lie; what cannot lie is how many nights the box has published.
# A weekly cut therefore also needs LONG_MIN_NIGHTS published generations since the previous
# cut, and a monthly pick needs MONTHLY_MIN_WEEKS weekly cuts since the previous pick. Forged
# dates can only make the box keep history longer, never delete it faster.
published_since() {   # published_since <id|""> -> generations published after that id
  find "$AUDIT/meta" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | grep -E "$ID_RE" \
    | awk -v a="$1" '$0 > a' | awk 'END { print NR }'
}
long_cut_due() {   # long_cut_due <id>
  local id=$1 d back ref newest
  d=$(id_dow "$id")
  back=$(( (d - LONG_DOW + 7) % 7 ))
  ref=$(date -u -d "${id:0:10} -$back days" +%F)
  [ -e "$GEN_DIR/uzun-$id" ] && return 1
  newest=$(generations 'uzun-*' | tail -1); newest=${newest#uzun-}
  if [ -n "$newest" ] && [ "$(published_since "$newest")" -lt "$LONG_MIN_NIGHTS" ]; then return 1; fi
  ! generations 'uzun-*' | awk -v r="uzun-$ref" '$0 >= r { f = 1 } END { exit !f }'
}

# Monthly copies: the first weekly copy of each month, at least MONTHLY_MIN_WEEKS weekly copies
# after the previous monthly one.
monthly_picks() {
  generations 'uzun-*' | awk -v gap="$MONTHLY_MIN_WEEKS" '
    { m = substr($0, 6, 7)
      if (last == "" || (m != lastm && NR - last >= gap)) { print; last = NR; lastm = m } }'
}

# The privileged part only snapshots and flips the read-only flag; pruning inside the copy is
# done by the unprivileged sandbox, which never sees anything but that copy.
long_cut() {   # long_cut <id>
  local id=$1 kd
  [ -e "$LONG_TMP" ] && btrfs -q subvolume delete "$LONG_TMP"
  btrfs -q subvolume snapshot "$GEN_DIR/gen-$id" "$LONG_TMP"
  for kd in $KINDS; do
    [ "$(kind_type "$kd")" = pgbackrest ] || continue
    [ -d "$LONG_TMP/$(kind_dir "$kd")" ] || continue
    sandbox "$RSYNC_USER" "$LONG_TMP" 3600 nonet -- "$VERIFY_BIN" prune-pgbackrest "$LONG_TMP/$(kind_dir "$kd")"
  done
  btrfs -q property set -ts "$LONG_TMP" ro true
  mv "$LONG_TMP" "$GEN_DIR/uzun-$id"
  log "long-retention copy uzun-$id cut"
}

pinned() { find "$AUDIT/pin" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | grep -E "$ID_RE" || true; }

# "Verified good" (denetim/iyi/<id>). Earned by a restore drill: "purser restore --test" writes it
# on the restore machine (yol=tatbikat) once every source of the generation came back. By hand,
# "good <id>" at the box writes yol=elle: a note, shown apart, that keeps nothing and does not
# count as a drill. The file may come from another machine, so it is read against a fixed form;
# anything else is ignored, and so is a mark on a generation whose suspicion was not cleared.
# A mark only ever keeps: it deletes nothing, clears nothing and silences no signal. The server
# has no way to write one (the gate has no such verb; generations land under nesil/, not here).
good_read() {   # good_read <id> -> "<tatbikat|elle> <epoch> <results|->"; 1 when there is no valid mark
  local id=$1 f how at res
  valid_id "$id" || return 1
  f=$GOOD/$id
  [ -f "$f" ] && [ ! -L "$f" ] && [ "$(stat -c %s "$f" 2>/dev/null || echo 9999)" -le 2048 ] || return 1
  if [ -e "$AUDIT/supheli/$id" ] && [ ! -e "$AUDIT/temiz/$id" ]; then return 1; fi
  how=$(kv_get "$f" yol); at=$(kv_get "$f" at); res=$(kv_get "$f" kaynaklar)
  [[ $how =~ ^(tatbikat|elle)$ ]] && [[ $at =~ ^[0-9]{1,12}$ ]] || return 1
  [[ $res =~ ^[A-Za-z0-9._+-]{1,64}:[a-z_]{1,20}(,[A-Za-z0-9._+-]{1,64}:[a-z_]{1,20}){0,15}$ ]] || res=-
  # a drill mark names what came back; one without results is not a drill
  [ "$how" = elle ] || [ "$res" != - ] || return 1
  printf '%s %s %s\n' "$how" "$at" "$res"
}

# Generations with a valid drill mark, oldest first (by the drill's time, then id).
drilled() {
  local id g
  while read -r id; do
    [ -d "$GEN_DIR/gen-$id" ] || [ -d "$GEN_DIR/uzun-$id" ] || continue
    g=$(good_read "$id") || continue
    [ "${g%% *}" = tatbikat ] && printf '%s %s\n' "$(cut -d' ' -f2 <<< "$g")" "$id"
  done < <(find "$GOOD" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | grep -E "$ID_RE" | LC_ALL=C sort)
  return 0
}
# The newest DRILL_KEEP drilled generations are kept whatever the calendar does: a proven way back.
# Older drilled ones return to the normal calendar (their mark stays as history while they exist).
drilled_keep() { drilled | LC_ALL=C sort -n -k1,1 -k2,2 | tail -n "$DRILL_KEEP" | cut -d' ' -f2; }

retention_keep() {
  local d x; d=$(drilled_keep)
  { generations 'gen-*' | tail -n "$KEEP_DAILY"
    generations 'uzun-*' | tail -n "$KEEP_WEEKLY"
    monthly_picks | tail -n "$KEEP_MONTHLY"
    pinned | sed 's/^/gen-/'; pinned | sed 's/^/uzun-/'
    [ -z "$d" ] || while read -r x; do printf 'gen-%s\nuzun-%s\n' "$x" "$x"; done <<< "$d"
    generations 'gen-*' | tail -1; } | LC_ALL=C sort -u
}

# While the disk is open: the newest drill and the first generation go to the SD card, for the
# three-month reminder (the hourly tick runs with the disk locked). A drill not seen before is
# reported once. The reminder never touches the light.
drill_sync() {
  local newest at id first
  newest=$(drilled | LC_ALL=C sort -n -k1,1 -k2,2 | tail -1)
  at=${newest%% *}; id=${newest#* }
  first=$(find "$AUDIT/meta" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | grep -E "$ID_RE" | LC_ALL=C sort | head -1)
  { if [ -n "$newest" ]; then printf 'id=%s\nat=%s\n' "$id" "$at"; fi
    if [ -n "$first" ]; then printf 'ilk=%s\n' "$(id_epoch "$first")"; fi; } > "$ST_DRILL.new" 2>/dev/null || return 0
  chmod 0644 "$ST_DRILL.new"; mv -f "$ST_DRILL.new" "$ST_DRILL"
  if [ -n "$newest" ] && [ "$at $id" != "$(cat "$ST_DRILL.sent" 2>/dev/null)" ]; then
    echo "$at $id" > "$ST_DRILL.sent"
    notify drill_ok default N_DRILL_OK "$id" "$(date -d "@$at" +%F)"
  fi
  return 0
}

# Days since the newest drill, or since the first generation when there was none. 1: unknown.
drill_age_days() {
  local ref
  ref=$(kv_get "$ST_DRILL" at); [ -n "$ref" ] || ref=$(kv_get "$ST_DRILL" ilk)
  [[ $ref =~ ^[0-9]+$ ]] || return 1
  echo $(( ( $(now) - ref ) / 86400 ))
}
drill_reminder() {   # hourly; a notification at most every 30 days, and the page shows it. No light.
  local d
  d=$(drill_age_days) || return 0
  [ "$d" -ge "$DRILL_MAX_DAYS" ] || return 0
  due_once drill_old $(( 30 * 86400 )) || return 0
  if [ -n "$(kv_get "$ST_DRILL" at)" ]; then notify drill_old default N_DRILL_OLD "$d"
  else notify drill_old default N_DRILL_NEVER "$d"; fi
}

retention_apply() {
  if deletion_paused; then log "suspect generation present; deletion paused"; return 0; fi
  local keep g
  keep=$(retention_keep)
  for g in $(generations 'gen-*'; generations 'uzun-*'); do
    grep -qx "$g" <<< "$keep" && continue
    btrfs -q subvolume delete "$GEN_DIR/$g" && log "retention: $g deleted"
  done
}

# Disk full: with no suspect, only the oldest daily generations go (never weekly, monthly,
# pinned or the newest). With a suspect present nothing is deleted.
disk_make_room() {   # returns 0 when there is room for a new generation
  local g keep
  [ "$(disk_free_pct)" -ge "$DISK_MIN_FREE_PCT" ] && return 0
  deletion_paused && return 1
  keep=$( { pinned | sed 's/^/gen-/'; drilled_keep | sed 's/^/gen-/'; generations 'gen-*' | tail -1; } | LC_ALL=C sort -u)
  for g in $(generations 'gen-*'); do
    [ "$(disk_free_pct)" -ge "$DISK_MIN_FREE_PCT" ] && return 0
    grep -qx "$g" <<< "$keep" && continue
    btrfs -q subvolume delete "$GEN_DIR/$g"
    btrfs -q subvolume sync "$GEN_DIR" 2>/dev/null || true
    log "disk full: oldest daily generation $g deleted"
  done
  [ "$(disk_free_pct)" -ge "$DISK_MIN_FREE_PCT" ]
}
