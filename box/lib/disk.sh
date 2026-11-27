# shellcheck shell=bash
# The disk: always attached, LUKS2 + btrfs. Outside the window it is locked and not mounted.
#   open:  find the USB device -> (hung bridge: one USB reset) -> LUKS open -> mount
#   close: sync -> unmount -> LUKS close -> check: no mapper, no mount

disk_dev() { readlink -f "$BY_UUID_DIR/$LUKS_UUID" 2>/dev/null; }
disk_present() { [ -n "$LUKS_UUID" ] && [ -e "$BY_UUID_DIR/$LUKS_UUID" ]; }
disk_is_open() { mountpoint -q "$MNT" 2>/dev/null || [ -e "$MAPPER_DIR/$MAP" ]; }
disk_is_closed() { ! disk_is_open; }

# The device answers a small direct read within 20 s (a hung bridge does not).
disk_readable() {
  local dev; dev=$(disk_dev) || return 1
  [ -b "$dev" ] || return 1
  timeout 20 dd if="$dev" of=/dev/null bs=4096 count=1 iflag=direct status=none 2>/dev/null \
    || timeout 20 dd if="$dev" of=/dev/null bs=4096 count=1 status=none 2>/dev/null
}

disk_wait() {   # disk_wait <seconds>: until the LUKS device is present and readable
  local i
  for (( i = 0; i < $1; i++ )); do disk_present && disk_readable && return 0; sleep 1; done
  disk_present && disk_readable
}

# One software reset of the USB device(s) behind the disk, then wait again.
disk_reset_bridge() {
  local p ports=() did=0
  p=$(cat "$ST_USB_PORT" 2>/dev/null || true)
  [[ $p =~ ^[0-9]+-[0-9.]+$ ]] && ports+=("$p")
  [ ${#ports[@]} -gt 0 ] || mapfile -t ports < <(usb_storage_ports)
  for p in "${ports[@]}"; do usb_reset "$p" && did=1; done
  kv_set "$ST_MAINT" usb_reset_at "$(now)"
  [ $did = 1 ] || { log "no USB device could be reset"; return 1; }
  settle
  disk_wait "$DISK_WAIT"
}

disk_find() {   # 0 when the disk is present and readable; resets a hung bridge once
  disk_wait "$DISK_WAIT" && return 0
  log "disk $LUKS_UUID not present or not readable; resetting the USB bridge once"
  if disk_reset_bridge; then
    log "disk is back after the USB reset"
    kv_set "$ST_MAINT" usb_reset_ok "$(now)"
    return 0
  fi
  notify disk_not_seen urgent N_DISK_NOT_SEEN
  return 1
}

# Did the disk drop off USB during the window? Its USB device number changes on every re-enumeration;
# after a drop to USB 1.1 the port is gone altogether. Marked when the disk opens.
disk_mark_usb() {
  local p; p=$(cat "$ST_USB_PORT" 2>/dev/null) || { DISK_USB_AT=; return 0; }
  DISK_USB_AT="$p:$(cat "$SYS_DIR/bus/usb/devices/$p/devnum" 2>/dev/null)"
}
disk_dropped() {
  [ -n "${DISK_USB_AT:-}" ] || return 1
  local p=${DISK_USB_AT%%:*}
  [ "$p:$(cat "$SYS_DIR/bus/usb/devices/$p/devnum" 2>/dev/null)" != "$DISK_USB_AT" ]
}

disk_open() {
  need_config LUKS_UUID
  local dev port
  disk_find || return 1
  dev=$(disk_dev)
  port=$(usb_port_of "$dev" 2>/dev/null || true)
  [ -n "$port" ] && [ "$port" != "$(cat "$ST_USB_PORT" 2>/dev/null)" ] && echo "$port" > "$ST_USB_PORT"
  [ -e "$MAPPER_DIR/$MAP" ] || cryptsetup open --key-file "$LUKS_KEY" "$dev" "$MAP"
  install -d -m 0755 "$MNT"
  mountpoint -q "$MNT" || mount -o noatime "$MAPPER_DIR/$MAP" "$MNT"
  install -d -m 0755 "$GEN_DIR" "$AUDIT"
  disk_mark_usb
  audit_dirs
  disk_usage_record
}

# Returns 0 only when the disk is really closed afterwards (no mapper device, no mount).
disk_close() {
  sync
  if mountpoint -q "$MNT" 2>/dev/null; then umount "$MNT" || umount -l "$MNT" || true; fi
  if [ -e "$MAPPER_DIR/$MAP" ]; then cryptsetup close "$MAP" || { sleep 3; cryptsetup close "$MAP"; } || true; fi
  if ! disk_is_closed; then
    notify disk_not_closed urgent N_DISK_NOT_CLOSED
    return 1
  fi
  return 0
}

disk_free_pct() { df -P "$MNT" | awk 'NR == 2 { gsub("%", "", $5); print 100 - $5 }'; }

disk_usage_record() {
  local used total
  read -r total used < <(df -P -B1 "$MNT" | awk 'NR == 2 { print $2, $3 }')
  printf 'used=%s\ntotal=%s\nat=%s\n' "$used" "$total" "$(now)" > "$ST_DISK_USAGE"
}

# Published generations as the page shows them. The disk is locked most of the time, so the list is
# written while it is open (after publish and retention, and after pin / clear at the box). The
# transfer history is not this list: it skips the first generation and keeps ids that retention
# already removed. A line: "<id> <gunluk|uzun> <bytes read back> key=value ...", the keys from the
# audit record (meta, verdict, reason codes), the box's marks (temiz, pin, iyi) and the summary (ozet/).
generations_record() {
  local d id kind b t monthly kept
  summary_backfill || true
  monthly=$(monthly_picks); kept=$(drilled_keep)
  t=$(mktemp "$ST_GENERATIONS.XXXXXX")
  for d in "$GEN_DIR"/gen-* "$GEN_DIR"/uzun-*; do
    [ -d "$d" ] || continue
    id=${d##*/}; kind=gunluk
    case $id in uzun-*) kind=uzun ;; esac
    id=${id#*-}
    valid_id "$id" || continue
    b=$(kv_get "$AUDIT/meta/$id" "$META_BYTES"); b=$(LC_ALL=C printf %.0f "${b:-0}" 2>/dev/null) || b=0   # awk sums may be 7.05e+11
    printf '%s %s %s%s\n' "$id" "$kind" "${b:-0}" "$(generation_fields "$id" "$kind" "$monthly" "$kept")"
  done | sort > "$t"
  chmod 0644 "$t"; mv -f "$t" "$ST_GENERATIONS"
  drill_sync
}

generation_fields() {   # generation_fields <id> <kind> <monthly picks> <drilled and kept> -> " key=value ..." (one line)
  local id=$1 m=$AUDIT/meta/$1 verdict=tamam v g how at res
  grep -q "^$META_WARN=." "$m" 2>/dev/null && verdict=uyari
  grep -q "^$META_SUSPECT=." "$m" 2>/dev/null && verdict=supheli
  printf ' hukum=%s' "$verdict"
  [ -e "$AUDIT/temiz/$id" ] && printf ' temiz=1'
  [ -e "$AUDIT/pin/$id" ] && printf ' pin=1'
  if [ "$2" = uzun ] && grep -qx "uzun-$id" <<< "$3"; then printf ' aylik=1'; fi
  # verified good (good_read checked every value against its form)
  if g=$(good_read "$id"); then
    read -r how at res <<< "$g"
    printf ' iyi=%s iyi_at=%s' "$how" "$at"
    [ "$res" = - ] || printf ' iyi_kaynak=%s' "$res"
    if grep -qx "$id" <<< "${4:-}"; then printf ' iyi_sabit=1'; fi
  fi
  v=$(kv_get "$m" "$META_FILES"); [[ $v =~ ^[0-9]+$ ]] && printf ' geri=%s' "$v"
  v=$(kv_get "$m" "$META_SECONDS"); [[ $v =~ ^[0-9]+$ ]] && printf ' sure=%s' "$v"
  # reason codes ("code/arg/arg") and the summary; one token each, in a fixed alphabet
  { sed -n "s/^\($META_WARN\|$META_SUSPECT\)=\(..*\)/\1=\2/p" "$m" 2>/dev/null | head -40
    grep -E '^(toplam|toplam_dosya|eklenen|silinen|degisen|fark|onceki|taze|sunucu|bayat|kaynak)=' "$SUMMARY/$id" 2>/dev/null | head -40
  } | tr -cd 'A-Za-z0-9._/+=\n-' | awk 'length($0) <= 160 { printf " %s", $0 }'
  return 0
}

# Generations published before 1.2 have no summary: it is made once from the stored lists and the
# read-only tree (at most 8 per window; the rest follow in the next ones).
summary_backfill() {
  local id prev="" plist n=0 tree
  install -d -m 0700 "$SUMMARY"
  while read -r id; do
    # a weekly / monthly copy whose daily is gone: its size is that of the copy (pgBackRest pruned)
    tree=$GEN_DIR/gen-$id; [ -d "$tree" ] || tree=$GEN_DIR/uzun-$id
    if [ "$n" -lt 8 ] && [ ! -s "$SUMMARY/$id" ] && [ -d "$tree" ] && [ -f "$AUDIT/liste/$id.list" ]; then
      plist=/dev/null; [ -n "$prev" ] && plist=$AUDIT/liste/$prev.list
      summary_lines "$tree" "$AUDIT/liste/$id.list" "$prev" "$plist" sonradan > "$SUMMARY/.$id.tmp" \
        && mv -f "$SUMMARY/.$id.tmp" "$SUMMARY/$id"
      n=$(( n + 1 ))
    fi
    prev=$id
  done < <(find "$AUDIT/meta" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | grep -E "$ID_RE" | LC_ALL=C sort)
  rm -f "$SUMMARY"/.*.tmp 2>/dev/null || true
}

# Monthly SMART reading through the USB-SATA bridge (SAT pass-through).
smart_read() {
  local dev out health hours realloc pending life temp
  dev=$(disk_dev) || return 0
  command -v smartctl >/dev/null 2>&1 || { log "smartctl not installed"; return 0; }
  out=$(smartctl -d sat -H -A "$dev" 2>/dev/null || true)
  health=$(awk -F': *' '/overall-health self-assessment test result/ { print $2 }' <<< "$out" | tr -cd '[:upper:]')
  hours=$(awk '$2 == "Power_On_Hours" { print $10 }' <<< "$out")
  realloc=$(awk '$2 == "Reallocated_Sector_Ct" { print $10 }' <<< "$out")
  pending=$(awk '$2 == "Current_Pending_Sector" { print $10 }' <<< "$out")
  life=$(awk '$2 ~ /Percent_Lifetime_Remain|Wear_Leveling_Count|SSD_Life_Left/ { print $4 + 0; exit }' <<< "$out")
  temp=$(awk '$2 ~ /^Temperature_Celsius|^Airflow_Temperature_Cel/ { print $10; exit }' <<< "$out")
  printf 'health=%s\nhours=%s\nrealloc=%s\npending=%s\nlife=%s\ntemp=%s\nat=%s\n' \
    "${health:-UNKNOWN}" "${hours:-}" "${realloc:-}" "${pending:-}" "${life:-}" "${temp:-}" "$(now)" > "$ST_SMART"
  kv_set "$ST_MAINT" smart_at "$(now)"
  if [ -n "$health" ] && [ "$health" != PASSED ]; then
    notify smart_failed urgent N_SMART_FAILED "$health"
  elif [[ ${realloc:-0} =~ ^[0-9]+$ ]] && [[ ${pending:-0} =~ ^[0-9]+$ ]] && [ $(( ${realloc:-0} + ${pending:-0} )) -gt 0 ]; then
    notify smart_sectors high N_SMART_SECTORS "${realloc:-0}" "${pending:-0}"
  fi
}

# Files whose allocated blocks are clearly fewer than their size: parts of them were never written
# (an interrupted night, a disk that dropped off USB, a power cut before the data reached the disk).
# rsync never makes sparse files (no --sparse) and the disk is mounted without compression, so on a
# Purser disk such a file is always damaged. Small files can live inline in btrfs metadata: skipped.
holes_find() {   # holes_find <dir>  -> relative paths, one per line
  ( cd "$1" && find . -xdev -type f -size +64k -printf '%s %b %P\n' ) |
    awk '{ s = $1; b = $2; sub(/^[0-9]+ [0-9]+ /, ""); if (b * 512 + 65536 < s) print }'
}
