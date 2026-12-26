#!/system/bin/sh
# s8hid action v4.3.1 (CGM) — SELF-CONTAINED: the rebuild is built in, no external files required
MODDIR=${0%/*}
[ "$MODDIR" = "$0" ] && MODDIR=.

echo "=== CGM HID v4.3.1 (keyboard + mouse) ==="

E=/sys/class/android_usb/android0
C=/config/usb_gadget/g1

KBD_DESC='\005\001\011\006\241\001\005\007\031\340\051\347\025\000\045\001\165\001\225\010\201\002\225\001\165\010\201\001\225\006\165\010\025\000\045\145\005\007\031\000\051\145\201\000\300'
MOUSE_DESC='\005\001\011\002\241\001\011\001\241\000\005\011\031\001\051\003\025\000\045\001\225\003\165\001\201\002\225\001\165\005\201\001\005\001\011\060\011\061\025\201\045\177\165\010\225\002\201\006\011\070\025\201\045\177\165\010\225\001\201\006\300\300'

# ===== REBUILD (built in, calls only sh itself) =====
do_rebuild() {
  # 1. disable the gadget
  echo 0 > "$E/enable" 2>/dev/null
  sleep 2
  echo "" > "$C/UDC" 2>/dev/null
  sleep 1

  # 2. drop the HAL junk
  for f in accessory.0 audio_source.0 conn_gadget.0 dm.0 acm.0 midi.0 mtp.0 ncm.0 ptp.0 rndis.0; do
    [ -e "$C/configs/b.1/$f" ] && rm -f "$C/configs/b.1/$f" 2>/dev/null
  done

  # 3. ensure functions (descriptor BEFORE linking!)
  if [ ! -d "$C/functions/hid.0" ] || [ ! -L "$C/configs/b.1/hid.0" ]; then
    mkdir -p "$C/functions/hid.0" "$C/configs/b.1" 2>/dev/null
    printf "$KBD_DESC" > "$C/functions/hid.0/report_desc" 2>/dev/null
    echo 8 > "$C/functions/hid.0/report_length" 2>/dev/null
    echo 1 > "$C/functions/hid.0/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.0/subclass" 2>/dev/null
    ln -sf "$C/functions/hid.0" "$C/configs/b.1/hid.0" 2>/dev/null
  fi
  if [ ! -d "$C/functions/hid.1" ] || [ ! -L "$C/configs/b.1/hid.1" ]; then
    mkdir -p "$C/functions/hid.1" "$C/configs/b.1" 2>/dev/null
    printf "$MOUSE_DESC" > "$C/functions/hid.1/report_desc" 2>/dev/null
    echo 4 > "$C/functions/hid.1/report_length" 2>/dev/null
    echo 0 > "$C/functions/hid.1/protocol" 2>/dev/null
    echo 1 > "$C/functions/hid.1/subclass" 2>/dev/null
    ln -sf "$C/functions/hid.1" "$C/configs/b.1/hid.1" 2>/dev/null
    echo "[R] hid.1 (mouse) created"
  fi

  # 4. PID rotation (Windows driver cache)
  CURHEX=$(cat "$C/idProduct" 2>/dev/null | tr -dc '0-9a-fA-F' | tr 'A-F' 'a-f')
  case "$CURHEX" in ''|*[!0-9a-f]*) CURHEX=1acc ;; esac
  NEW=$((0x$CURHEX + 1))
  [ "$NEW" -gt 6903 ] && NEW=6860
  echo "$(printf '0x%x' "$NEW")" > "$C/idProduct" 2>/dev/null
  echo "[R] PID: $CURHEX -> $(cat "$C/idProduct" 2>/dev/null)"

  # Samsung shim: activates BOTH hid.* with one word (make_usb_func_link). Only when enable=0!
  echo "hid,adb" > "$E/functions" 2>/dev/null
  sleep 1

  # 5. bring the gadget up
  echo 10c00000.dwc3 > "$C/UDC" 2>/dev/null
  sleep 2
  echo 1 > "$E/enable" 2>/dev/null
  sleep 6

  # 6. /dev/hidg* nodes
  i=0
  while [ "$i" -lt 2 ]; do
    DEV=$(cat "/sys/class/hidg/hidg$i/dev" 2>/dev/null)
    case "$DEV" in
      *:*)
        NODE=/dev/hidg$i
        HW=$(printf '%x:%x' "${DEV%%:*}" "${DEV##*:}" 2>/dev/null)
        CUR=$(stat -c '%t:%T' "$NODE" 2>/dev/null)
        if [ ! -c "$NODE" ] || [ "$CUR" != "$HW" ]; then
          rm -f "$NODE"; mknod "$NODE" c "${DEV%%:*}" "${DEV##*:}" 2>/dev/null
        fi
        chmod 666 "$NODE" 2>/dev/null
        chcon u:object_r:device:s0 "$NODE" 2>/dev/null
        ;;
    esac
    i=$((i + 1))
  done

  # 7. KERNEL 4.4 QUIRK: if hidg1 did not appear — unbind->bind cycle (empirically creates it)
  if [ ! -e "/sys/class/hidg/hidg1/dev" ]; then
    echo "[R] hidg1 did not appear — UDC re-pickup (4.4 quirk)"
    echo 0 > "$E/enable" 2>/dev/null
    sleep 1
    echo "" > "$C/UDC" 2>/dev/null
    sleep 2
    echo 10c00000.dwc3 > "$C/UDC" 2>/dev/null
    sleep 3
    echo 1 > "$E/enable" 2>/dev/null
    sleep 5
    i=0
    while [ "$i" -lt 2 ]; do
      DEV=$(cat "/sys/class/hidg/hidg$i/dev" 2>/dev/null)
      case "$DEV" in
        *:*)
          NODE=/dev/hidg$i
          HW=$(printf '%x:%x' "${DEV%%:*}" "${DEV##*:}" 2>/dev/null)
          CUR=$(stat -c '%t:%T' "$NODE" 2>/dev/null)
          if [ ! -c "$NODE" ] || [ "$CUR" != "$HW" ]; then
            rm -f "$NODE"; mknod "$NODE" c "${DEV%%:*}" "${DEV##*:}" 2>/dev/null
          fi
          chmod 666 "$NODE" 2>/dev/null
          chcon u:object_r:device:s0 "$NODE" 2>/dev/null
          ;;
      esac
      i=$((i + 1))
    done
  fi
}

echo "[R] clean USB rebuild -> keyboard+mouse+adb"
do_rebuild
echo "[R] rebuild finished"

# ===== NetHunter: nodes inside the chroot =====
find_nh_chroot() {
  for d in /data/local/nhsystem/*; do
    [ -d "$d" ] || continue
    B=$(basename "$d")
    if [ -d "$d/$B" ] && [ -f "$d/$B/etc/os-release" ] && [ ! -f "$d/etc/os-release" ]; then
      mv "$d/$B"/* "$d/" 2>/dev/null
      rmdir "$d/$B" 2>/dev/null
    fi
    if [ -f "$d/etc/debian_version" ] || [ -f "$d/etc/os-release" ]; then
      echo "$d"
      return 0
    fi
  done
  return 1
}

NH_STATUS="❌ chroot not found"
CHROOT=$(find_nh_chroot) && {
  [ -d "$CHROOT/dev" ] && {
    OKK=0; TOT=0
    i=0
    while [ "$i" -lt 2 ]; do
      DEV=$(cat "/sys/class/hidg/hidg$i/dev" 2>/dev/null)
      case "$DEV" in
        *:*)
          TOT=$((TOT + 1))
          CHROOT_DEV="$CHROOT/dev/hidg$i"
          if [ ! -c "$CHROOT_DEV" ] || [ "$(stat -c '%t:%T' "$CHROOT_DEV" 2>/dev/null)" != "$(printf '%x:%x' "${DEV%%:*}" "${DEV##*:}")" ]; then
            rm -f "$CHROOT_DEV"
            mknod "$CHROOT_DEV" c "${DEV%%:*}" "${DEV##*:}" 2>/dev/null
          fi
          chmod 666 "$CHROOT_DEV" 2>/dev/null
          [ -c "$CHROOT_DEV" ] && OKK=$((OKK + 1))
          ;;
      esac
      i=$((i + 1))
    done
    NH_STATUS="✅ $CHROOT | nodes $OKK/$TOT"
  }
}

# ===== DEMO =====
if [ -c /dev/hidg0 ]; then
  timeout 3 sh -c 'exec 3>/dev/hidg0 || exit 1; printf "\003\000\051\000\000\000\000\000" >&3 || exit 2; sleep 0.12; printf "\000\000\000\000\000\000\000\000" >&3 || exit 2' 2>/dev/null
  [ "$?" = "0" ] && echo "[D] Demo Ctrl+Shift+Esc -> SENT" || echo "[D] Keyboard demo -> PC did not respond (cable?)"
else
  echo "[D] /dev/hidg0 missing"
fi

if [ -c /dev/hidg1 ]; then
  timeout 4 sh -c 'exec 4>/dev/hidg1 || exit 1; printf "\000\015\000\000" >&4 || exit 2; sleep 0.1; printf "\000\000\000\000" >&4 || exit 2; sleep 0.1; printf "\000\365\000\000" >&4 || exit 2; sleep 0.1; printf "\000\000\000\000" >&4 || exit 2' 2>/dev/null
  [ "$?" = "0" ] && echo "[D] Mouse demo -> SENT (cursor moved)" || echo "[D] Mouse demo -> PC did not respond (cable?)"
else
  echo "[D] /dev/hidg1 missing — see the rebuild output above"
fi

# ===== SUMMARY =====
echo "--- SUMMARY ---"
echo "state     : $(cat "$E/state" 2>/dev/null)"
echo "functions : $(cat "$E/functions" 2>/dev/null)"
echo "idProduct : $(cat "$C/idProduct" 2>/dev/null)"
echo "hidg sysfs: $(ls /sys/class/hidg/ 2>/dev/null | tr '\n' ' ')"
echo "config    : $(ls "$C/configs/b.1/" 2>/dev/null | grep -E 'hid|ffs' | tr '\n' ' ')"
echo "mouse     : sh $MODDIR/mouse.sh move 100 0 | click | wheel 3"
echo "NetHunter : $NH_STATUS"
