#!/system/bin/sh
# s8hid service v4.3 (CGM) — keyboard hid.0 + MOUSE hid.1 + auto-recovery
# v4.3: 1) ensure_hid_configfs creates BOTH functions (hid.0 keyboard, hid.1 mouse)
#       2) ensure_nethunter serves hidg0 and hidg1 in the chroot
#       3) auto-rebind driven by host probes (zero probes, harmless)
MODDIR=${0%/*}
[ "$MODDIR" = "$0" ] && MODDIR=.

LOG=/data/adb/s8hid.log
LOCK=/data/adb/s8svc.lock
mkdir -p /data/adb "$LOCK" 2>/dev/null

trim_log() {
  [ -f "$LOG" ] || return 0
  SZ=$(wc -c < "$LOG" 2>/dev/null)
  if [ -n "$SZ" ] && [ "$SZ" -gt 65536 ] 2>/dev/null; then
    tail -n 200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG" 2>/dev/null
  fi
}

trim_log
echo "$(date) s8hid v4.3 service start (pid=$$)" >> "$LOG"

# Safe single-instance guard
OLD=$(cat "$LOCK/pid" 2>/dev/null)
if [ -n "$OLD" ] && [ "$OLD" != "$$" ] && kill -0 "$OLD" 2>/dev/null; then
  if grep -qa "s8hid" "/proc/$OLD/cmdline" 2>/dev/null || grep -qa "service.sh" "/proc/$OLD/cmdline" 2>/dev/null; then
    echo "$(date) already running pid=$OLD, exiting" >> "$LOG"
    exit 0
  fi
fi
echo $$ > "$LOCK/pid"

hex() { printf '%x:%x' "${1%%:*}" "${1##*:}" 2>/dev/null; }

KBD_DESC='\005\001\011\006\241\001\005\007\031\340\051\347\025\000\045\001\165\001\225\010\201\002\225\001\165\010\201\001\225\006\165\010\025\000\045\145\005\007\031\000\051\145\201\000\300'
MOUSE_DESC='\005\001\011\002\241\001\011\001\241\000\005\011\031\001\051\003\025\000\045\001\225\003\165\001\201\002\225\001\165\005\201\001\005\001\011\060\011\061\025\201\045\177\165\010\225\002\201\006\011\070\025\201\045\177\165\010\225\001\201\006\300\300'

ensure_hid_configfs() {
  C=/config/usb_gadget/g1
  [ -d "$C/functions" ] || return 1
  mkdir -p "$C/configs/b.1" 2>/dev/null
  # keyboard hid.0
  if [ ! -L "$C/configs/b.1/hid.0" ] || [ ! -d "$C/functions/hid.0" ]; then
    mkdir -p "$C/functions/hid.0" 2>/dev/null
    printf "$KBD_DESC" > "$C/functions/hid.0/report_desc" 2>/dev/null
    echo 8 > "$C/functions/hid.0/report_length" 2>/dev/null
    echo 1 > "$C/functions/hid.0/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.0/subclass" 2>/dev/null
    [ -L "$C/configs/b.1/hid.0" ] || ln -s "$C/functions/hid.0" "$C/configs/b.1/hid.0" 2>/dev/null
    echo "$(date) configfs hid.0 (keyboard) restored" >> "$LOG"
  fi
  # mouse hid.1 (v4.3)
  if [ ! -L "$C/configs/b.1/hid.1" ] || [ ! -d "$C/functions/hid.1" ]; then
    mkdir -p "$C/functions/hid.1" 2>/dev/null
    printf "$MOUSE_DESC" > "$C/functions/hid.1/report_desc" 2>/dev/null
    echo 4 > "$C/functions/hid.1/report_length" 2>/dev/null
    echo 0 > "$C/functions/hid.1/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.1/subclass" 2>/dev/null
    [ -L "$C/configs/b.1/hid.1" ] || ln -s "$C/functions/hid.1" "$C/configs/b.1/hid.1" 2>/dev/null
    echo "$(date) configfs hid.1 (mouse) restored" >> "$LOG"
  fi
  return 0
}

fix_node() {
  N=$1
  SYS=/sys/class/hidg/hidg$N/dev
  [ -r "$SYS" ] || return 0
  DEV=$(cat "$SYS" 2>/dev/null)
  case "$DEV" in *:*) ;; *) return 0 ;; esac
  HW=$(hex "$DEV")
  [ -n "$HW" ] || return 0
  NODE=/dev/hidg$N
  BAD=0
  [ -c "$NODE" ] || BAD=1
  if [ "$BAD" = "0" ]; then
    CUR=$(stat -c '%t:%T' "$NODE" 2>/dev/null)
    [ "$CUR" = "$HW" ] || BAD=1
  fi
  if [ "$BAD" = "1" ]; then
    rm -f "$NODE"
    mknod "$NODE" c "${DEV%%:*}" "${DEV##*:}" 2>/dev/null
    echo "$(date) node hidg$N fixed -> $DEV" >> "$LOG"
  fi
  chmod 666 "$NODE" 2>/dev/null
  chcon u:object_r:device:s0 "$NODE" 2>/dev/null
}

find_nh_chroot() {
  for d in /data/local/nhsystem/*; do
    [ -d "$d" ] || continue
    B=$(basename "$d")
    if [ -d "$d/$B" ] && [ -f "$d/$B/etc/os-release" ] && [ ! -f "$d/etc/os-release" ]; then
      mv "$d/$B"/* "$d/" 2>/dev/null
      rmdir "$d/$B" 2>/dev/null
      echo "$(date) chroot nested flattened: $d/$B -> $d" >> "$LOG"
    fi
    if [ -f "$d/etc/debian_version" ] || [ -f "$d/etc/os-release" ]; then
      echo "$d"
      return 0
    fi
  done
  return 1
}

# v4.3: the chroot gets hidg0 AND hidg1
ensure_nethunter() {
  CHROOT=$(find_nh_chroot) || return 0
  [ -d "$CHROOT/dev" ] || return 0
  i=0
  while [ "$i" -lt 2 ]; do
    SYS=/sys/class/hidg/hidg$i/dev
    [ -r "$SYS" ] || { i=$((i + 1)); continue; }
    DEV=$(cat "$SYS" 2>/dev/null)
    case "$DEV" in
      *:*)
        MAJ=${DEV%%:*}
        MIN=${DEV##*:}
        HW=$(hex "$DEV")
        [ -n "$HW" ] || { i=$((i + 1)); continue; }
        CHROOT_DEV="$CHROOT/dev/hidg$i"
        DEV_ROOT=$(stat -c '%d' /dev 2>/dev/null)
        DEV_CHROOT=$(stat -c '%d' "$CHROOT/dev" 2>/dev/null)
        SHARED=0
        [ -n "$DEV_ROOT" ] && [ "$DEV_ROOT" = "$DEV_CHROOT" ] && SHARED=1
        BAD=0
        [ -c "$CHROOT_DEV" ] || BAD=1
        if [ "$BAD" = "0" ]; then
          CUR=$(stat -c '%t:%T' "$CHROOT_DEV" 2>/dev/null)
          [ "$CUR" = "$HW" ] || BAD=1
        fi
        if [ "$SHARED" = "1" ] && [ -e "$CHROOT_DEV" ]; then
          if [ "$BAD" = "0" ]; then
            chmod 666 "$CHROOT_DEV" 2>/dev/null
            i=$((i + 1)); continue
          fi
        fi
        if [ "$BAD" = "1" ]; then
          rm -f "$CHROOT_DEV"
          mknod "$CHROOT_DEV" c "$MAJ" "$MIN" 2>/dev/null
          chmod 666 "$CHROOT_DEV" 2>/dev/null
          echo "$(date) nethunter node fixed -> $CHROOT_DEV ($DEV)" >> "$LOG"
        else
          chmod 666 "$CHROOT_DEV" 2>/dev/null
        fi
        ;;
    esac
    i=$((i + 1))
  done
}

probe_host() {
  timeout 2 sh -c 'printf "\000\000\000\000\000\000\000\000" > /dev/hidg0' 2>/dev/null
}

# Smart boot wait (up to 3 min)
n=0
while [ "$n" -lt 90 ]; do
  fix_node 0
  fix_node 1
  [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && break
  sleep 2
  n=$((n + 1))
done

# Give the HAL up to 10s to stabilize USB
s=0
while [ "$s" -lt 5 ]; do
  sleep 2
  s=$((s + 1))
  fix_node 0
  fix_node 1
  if [ "$s" -ge 2 ]; then
    FN=$(cat /sys/class/android_usb/android0/functions 2>/dev/null)
    EN=$(cat /sys/class/android_usb/android0/enable 2>/dev/null)
    case "$FN" in
      *hid*) [ "$EN" = "1" ] && break ;;
    esac
  fi
done

# Built-in rebuild (v4.3.1 — does not depend on rebind.sh)
do_rebuild_inline() {
  E=/sys/class/android_usb/android0
  C=/config/usb_gadget/g1
  echo 0 > "$E/enable" 2>/dev/null
  sleep 2
  echo "" > "$C/UDC" 2>/dev/null
  sleep 1
  for f in accessory.0 audio_source.0 conn_gadget.0 dm.0 acm.0 midi.0 mtp.0 ncm.0 ptp.0 rndis.0; do
    [ -e "$C/configs/b.1/$f" ] && rm -f "$C/configs/b.1/$f" 2>/dev/null
  done
  if [ ! -L "$C/configs/b.1/hid.0" ] || [ ! -d "$C/functions/hid.0" ]; then
    mkdir -p "$C/functions/hid.0" "$C/configs/b.1" 2>/dev/null
    printf "$KBD_DESC" > "$C/functions/hid.0/report_desc" 2>/dev/null
    echo 8 > "$C/functions/hid.0/report_length" 2>/dev/null
    echo 1 > "$C/functions/hid.0/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.0/subclass" 2>/dev/null
    ln -sf "$C/functions/hid.0" "$C/configs/b.1/hid.0" 2>/dev/null
  fi
  if [ ! -L "$C/configs/b.1/hid.1" ] || [ ! -d "$C/functions/hid.1" ]; then
    mkdir -p "$C/functions/hid.1" "$C/configs/b.1" 2>/dev/null
    printf "$MOUSE_DESC" > "$C/functions/hid.1/report_desc" 2>/dev/null
    echo 4 > "$C/functions/hid.1/report_length" 2>/dev/null
    echo 0 > "$C/functions/hid.1/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.1/subclass" 2>/dev/null
    ln -sf "$C/functions/hid.1" "$C/configs/b.1/hid.1" 2>/dev/null
  fi
  CURHEX=$(cat "$C/idProduct" 2>/dev/null | tr -dc '0-9a-fA-F' | tr 'A-F' 'a-f')
  case "$CURHEX" in ''|*[!0-9a-f]*) CURHEX=1acc ;; esac
  NEW=$((0x$CURHEX + 1))
  [ "$NEW" -gt 6903 ] && NEW=6860
  echo "$(printf '0x%x' "$NEW")" > "$C/idProduct" 2>/dev/null
  echo "$(date) inline-rebuild: PID $CURHEX -> $(cat $C/idProduct 2>/dev/null)" >> "$LOG"
  # Samsung shim: android0/functions moves BOTH hid.* from linked_func to the active list
  # (make_usb_func_link: the single word "hid" activates hid.0 AND hid.1). Works only when enable=0!
  echo "hid,adb" > "$E/functions" 2>/dev/null
  sleep 1
  echo 10c00000.dwc3 > "$C/UDC" 2>/dev/null
  sleep 2
  echo 1 > "$E/enable" 2>/dev/null
  sleep 6
  # 4.4 quirk: hidg1 may appear only after an unbind->bind cycle
  if [ ! -e "/sys/class/hidg/hidg1/dev" ]; then
    echo "$(date) inline-rebuild: no hidg1, UDC re-pickup" >> "$LOG"
    echo 0 > "$E/enable" 2>/dev/null
    sleep 1
    echo "" > "$C/UDC" 2>/dev/null
    sleep 2
    echo 10c00000.dwc3 > "$C/UDC" 2>/dev/null
    sleep 3
    echo 1 > "$E/enable" 2>/dev/null
    sleep 5
  fi
}

# v4.4: default UsbDeviceManager composition = hid,adb — the HAL will not restore mtp/ptp on cable replug
setprop persist.sys.usb.config "hid,adb" 2>/dev/null

assert_usb() {
  E=/sys/class/android_usb/android0
  [ -d "$E" ] || return 1
  F=$(cat "$E/functions" 2>/dev/null)
  EN=$(cat "$E/enable" 2>/dev/null)
  if [ "$EN" = "1" ]; then
    case "$F" in
      *hid,hid*) return 1 ;;
      *hid*) echo "$(date) assert: found only ONE hid ($F) -> rebuild" >> "$LOG" ;;
    esac
  fi
  ensure_hid_configfs
  echo "$(date) assert: functions=[$F] enable=[$EN] -> inline rebuild" >> "$LOG"
  do_rebuild_inline
  fix_node 0
  fix_node 1
  ensure_nethunter
  echo "$(date) assert done: state=$(cat $E/state 2>/dev/null) fn=$(cat $E/functions 2>/dev/null)" >> "$LOG"
  return 0
}

LAST_ASSERT=0
LAST_REBIND=0
PROBE_FAIL=0
TICK=0
while true; do
  fix_node 0
  fix_node 1
  ensure_nethunter
  NOW=$(date +%s 2>/dev/null)
  case "$NOW" in
    ''|*[!0-9]*) NOW=0 ;;
  esac

  if [ "$NOW" -gt 0 ] && [ $((NOW - LAST_ASSERT)) -ge 60 ]; then
    assert_usb && LAST_ASSERT=$NOW
  fi

  # auto-recovery: the host stopped reading the keyboard (2 probes in a row)
  ST=$(cat /sys/class/android_usb/android0/state 2>/dev/null)
  EN=$(cat /sys/class/android_usb/android0/enable 2>/dev/null)
  if [ "$ST" = "CONFIGURED" ] && [ "$EN" = "1" ] && [ -c /dev/hidg0 ]; then
    if probe_host; then
      PROBE_FAIL=0
    else
      PROBE_FAIL=$((PROBE_FAIL + 1))
      echo "$(date) probe fail #$PROBE_FAIL (host not reading)" >> "$LOG"
      if [ "$PROBE_FAIL" -ge 2 ] && [ "$NOW" -gt 0 ] && [ $((NOW - LAST_REBIND)) -ge 120 ]; then
        echo "$(date) AUTO-REBIND started" >> "$LOG"
        do_rebuild_inline >> "$LOG" 2>&1
        fix_node 0
        fix_node 1
        ensure_nethunter
        LAST_REBIND=$NOW
        PROBE_FAIL=0
        sleep 10
      fi
    fi
  else
    PROBE_FAIL=0
  fi

  TICK=$((TICK + 1))
  if [ $((TICK % 30)) -eq 0 ]; then
    trim_log
  fi
  sleep 10
done
