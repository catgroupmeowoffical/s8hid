#!/system/bin/sh
# s8hid rebind v4.3 (CGM) — clean USB rebuild into a "keyboard + mouse + adb" composition
# Fixes verified live:
#  1) The Samsung USB HAL attaches extra functions to the config (acm, dm, ncm, ptp, rndis...)
#     — hid gets lost in the interface limits. We strip all junk from configs/b.1.
#  2) Windows caches a broken profile by VID/PID — we rotate idProduct on every fix.
#  3) Correct rebind order: enable 0 -> UDC off -> configfs sanitation -> UDC on -> enable 1.
#  4) v4.3: the second HID function hid.1 = MOUSE (/dev/hidg1). Kernel 4.4 quirk:
#     hidg1 appears in sysfs only after an unbind->bind cycle — rebind does exactly that.
MODDIR=${0%/*}
[ "$MODDIR" = "$0" ] && MODDIR=.
LOG=/data/adb/s8hid.log
E=/sys/class/android_usb/android0
C=/config/usb_gadget/g1
[ -d "$C/functions" ] || { echo "configfs unavailable"; exit 1; }

echo "$(date) rebind: start fn=[$(cat $E/functions 2>/dev/null)]" >> "$LOG"

# --- 1. Disable the gadget (order matters! enable first, then UDC) ---
echo 0 > "$E/enable" 2>/dev/null
sleep 2
echo "" > "$C/UDC" 2>/dev/null
sleep 1

# --- 2. Configfs sanitation: keep only hid.0 (keyboard), hid.1 (mouse), adb ---
for f in accessory.0 audio_source.0 conn_gadget.0 dm.0 acm.0 midi.0 mtp.0 ncm.0 ptp.0 rndis.0; do
  [ -e "$C/configs/b.1/$f" ] && rm -f "$C/configs/b.1/$f" 2>/dev/null
done

# --- 2.1 v4.3: ensure the mouse function hid.1 ---
if [ ! -d "$C/functions/hid.1" ] || [ ! -L "$C/configs/b.1/hid.1" ]; then
  mkdir -p "$C/functions/hid.1" "$C/configs/b.1" 2>/dev/null
  printf '\005\001\011\002\241\001\011\001\241\000\005\011\031\001\051\003\025\000\045\001\225\003\165\001\201\002\225\001\165\005\201\001\005\001\011\060\011\061\025\201\045\177\165\010\225\002\201\006\011\070\025\201\045\177\165\010\225\001\201\006\300\300' > "$C/functions/hid.1/report_desc" 2>/dev/null
  echo 4 > "$C/functions/hid.1/report_length" 2>/dev/null
  echo 0 > "$C/functions/hid.1/protocol" 2>/dev/null
  echo 1 > "$C/functions/hid.1/subclass" 2>/dev/null
  [ -L "$C/configs/b.1/hid.1" ] || ln -s "$C/functions/hid.1" "$C/configs/b.1/hid.1" 2>/dev/null
  echo "$(date) rebind: hid.1 (mouse) created" >> "$LOG"
fi

# --- 3. PID rotation (decimal input, hex parsing, upper limit) ---
CURHEX=$(cat "$C/idProduct" 2>/dev/null | tr -dc '0-9a-fA-F' | tr 'A-F' 'a-f')
case "$CURHEX" in ''|*[!0-9a-f]*) CURHEX=1acc ;; esac
NEW=$((0x$CURHEX + 1))
[ "$NEW" -gt 6903 ] && NEW=6860   # 0x1acc
NEWPID=$(printf '0x%x' "$NEW" 2>/dev/null)
[ -n "$NEWPID" ] && echo "$NEWPID" > "$C/idProduct" 2>/dev/null
echo "$(date) rebind: idProduct $CURHEX -> $(cat $C/idProduct 2>/dev/null)" >> "$LOG"

# --- 4. Bring the gadget up ---
echo 10c00000.dwc3 > "$C/UDC" 2>/dev/null
sleep 1
echo 1 > "$E/enable" 2>/dev/null
sleep 6

# --- 5. /dev/hidg0 and /dev/hidg1 nodes ---
i=0
while [ "$i" -lt 2 ]; do
  SYS=/sys/class/hidg/hidg$i/dev
  DEV=$(cat "$SYS" 2>/dev/null)
  case "$DEV" in
    *:*)
      NODE=/dev/hidg$i
      HW=$(printf '%x:%x' "${DEV%%:*}" "${DEV##*:}" 2>/dev/null)
      CUR=$(stat -c '%t:%T' "$NODE" 2>/dev/null)
      if [ ! -c "$NODE" ] || [ "$CUR" != "$HW" ]; then
        rm -f "$NODE"
        mknod "$NODE" c "${DEV%%:*}" "${DEV##*:}" 2>/dev/null
        echo "$(date) rebind: node hidg$i fixed -> $DEV" >> "$LOG"
      fi
      chmod 666 "$NODE" 2>/dev/null
      chcon u:object_r:device:s0 "$NODE" 2>/dev/null
      ;;
  esac
  i=$((i + 1))
done

# --- 6. Neutral probe (release report of zeros: harmless, presses no keys) ---
ok=0
i=0
while [ "$i" -lt 3 ]; do
  if timeout 3 sh -c 'printf "\000\000\000\000\000\000\000\000" > /dev/hidg0' 2>/dev/null; then
    ok=1
    break
  fi
  sleep 2
  i=$((i + 1))
done

STATE=$(cat "$E/state" 2>/dev/null)
FN=$(cat "$E/functions" 2>/dev/null)
echo "$(date) rebind: state=[$STATE] fn=[$FN] probe=$ok hidg=[$(ls /sys/class/hidg/ 2>/dev/null | tr '\n' ' ')]" >> "$LOG"
if [ "$ok" = "1" ]; then
  echo "FIX OK: state=$STATE fn=$FN — host is reading, hidg: $(ls /sys/class/hidg/ 2>/dev/null | tr '\n' ' ')"
  exit 0
else
  echo "FIX PARTIAL: state=$STATE fn=$FN — host not reading yet (replug the cable or retry)"
  exit 2
fi
