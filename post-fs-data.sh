#!/system/bin/sh
# s8hid post-fs-data v4.0 (CGM) — prepares configfs hid.0 (no gateway takeover, no writes to hidg0)
LOG=/data/adb/s8hid.log

trim_log() {
  [ -f "$LOG" ] || return 0
  SZ=$(wc -c < "$LOG" 2>/dev/null)
  if [ -n "$SZ" ] && [ "$SZ" -gt 65536 ] 2>/dev/null; then
    tail -n 150 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG" 2>/dev/null
  fi
}

if [ "$1" != "late" ]; then
  trim_log
  echo "=== hid v4.0 post-fs-data $(date) ===" >> "$LOG"
fi

setup_hid() {
  C=/config/usb_gadget/g1
  n=0
  while [ "$n" -lt 30 ]; do
    [ -d "$C/functions" ] && break
    n=$((n + 1))
    sleep 2
  done
  if [ ! -d "$C/functions" ]; then
    echo "$(date) NO_CONFIGFS" >> "$LOG"
    return 1
  fi

  mkdir -p "$C/configs/b.1" "$C/functions/hid.0" 2>/dev/null

  # Write attributes only if hid.0 is not yet linked or not configured
  CUR_LEN=$(cat "$C/functions/hid.0/report_length" 2>/dev/null)
  if [ ! -L "$C/configs/b.1/hid.0" ] || [ "$CUR_LEN" != "8" ]; then
    printf '\005\001\011\006\241\001\005\007\031\340\051\347\025\000\045\001\165\001\225\010\201\002\225\001\165\010\201\001\225\006\165\010\025\000\045\145\005\007\031\000\051\145\201\000\300' > "$C/functions/hid.0/report_desc" 2>/dev/null
    echo 8 > "$C/functions/hid.0/report_length" 2>/dev/null
    echo 1 > "$C/functions/hid.0/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.0/subclass" 2>/dev/null
  fi

  [ -L "$C/configs/b.1/hid.0" ] || ln -s "$C/functions/hid.0" "$C/configs/b.1/hid.0" 2>/dev/null

  i=0
  while [ "$i" -lt 10 ]; do
    [ -r /sys/class/hidg/hidg0/dev ] && break
    i=$((i + 1))
    sleep 2
  done

  if [ -r /sys/class/hidg/hidg0/dev ]; then
    DEV=$(cat /sys/class/hidg/hidg0/dev 2>/dev/null)
    case "$DEV" in
      *:*)
        MAJ=${DEV%%:*}
        MIN=${DEV##*:}
        HW=$(printf '%x:%x' "$MAJ" "$MIN" 2>/dev/null)
        CUR=$(stat -c '%t:%T' /dev/hidg0 2>/dev/null)
        if [ ! -c /dev/hidg0 ] || [ "$CUR" != "$HW" ]; then
          rm -f /dev/hidg0
          mknod /dev/hidg0 c "$MAJ" "$MIN" 2>/dev/null
        fi
        chmod 666 /dev/hidg0 2>/dev/null
        chcon u:object_r:device:s0 /dev/hidg0 2>/dev/null
        echo "$(date) PREPARED hidg0=$DEV" >> "$LOG"
        ;;
    esac
  else
    echo "$(date) PREPARED configfs (hidg0 sysfs pending)" >> "$LOG"
  fi
}

if [ "$1" = "late" ]; then
  setup_hid
else
  setup_hid &
fi
