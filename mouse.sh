#!/system/bin/sh
# s8hid mouse v4.3 (CGM) — control the PC mouse from the phone via /dev/hidg1
# Usage:
#   mouse.sh move <dx> <dy>     — move the cursor (negative = left/up)
#   mouse.sh click [l|r|m]      — click (left by default)
#   mouse.sh dclick             — double click
#   mouse.sh wheel <n>          — scroll (positive = up)
#   mouse.sh rclick             — right click (alias)
# 4-byte report: [buttons][x][y][wheel], signed values (-128..127)
NODE=/dev/hidg1
oct() { printf '%03o' $(( (v + 256) % 256 )) 2>/dev/null; }

send() { timeout 3 sh -c "printf \"$1\" > $NODE" 2>/dev/null; }

move() {
  dx=$1; dy=$2
  [ -n "$dx" ] || dx=0
  [ -n "$dy" ] || dy=0
  [ -c "$NODE" ] || { echo "$NODE missing — run FIX in the module"; exit 1; }
  # split large deltas into steps of 120
  while [ "$dx" != 0 ] || [ "$dy" != 0 ]; do
    sx=$dx; sy=$dy
    [ "$sx" -gt 120 ] 2>/dev/null && sx=120
    [ "$sx" -lt -120 ] 2>/dev/null && sx=-120
    [ "$sy" -gt 120 ] 2>/dev/null && sy=120
    [ "$sy" -lt -120 ] 2>/dev/null && sy=-120
    ox=$(v=$sx; oct); oy=$(v=$sy; oct)
    send "\\000\\$ox\\$oy\\000" || { echo "host not reading the mouse (rc=$?) — is the cable plugged into the PC?"; exit 2; }
    dx=$((dx - sx)); dy=$((dy - sy))
    [ "$dx" != 0 ] || [ "$dy" != 0 ] && sleep 0.02
  done
  send "\\000\\000\\000\\000"
  return 0
}

button() {
  b=$1
  send "\\$b\\000\\000\\000" || { echo "host not reading (rc=$?)"; exit 2; }
  sleep 0.05
  send "\\000\\000\\000\\000"
}

case "$1" in
  move)
    move "$2" "$3"
    echo "mouse: move ($2,$3) sent"
    ;;
  click)
    case "$2" in
      r) B=\002 ;;
      m) B=\004 ;;
      *) B=\001 ;;
    esac
    button "$B"
    echo "mouse: click sent"
    ;;
  rclick) button "\\002"; echo "mouse: right click" ;;
  dclick)
    button "\\001"; sleep 0.08; button "\\001"
    echo "mouse: double click"
    ;;
  wheel)
    w=$2
    [ -n "$w" ] || w=1
    [ "$w" -gt 127 ] 2>/dev/null && w=127
    [ "$w" -lt -127 ] 2>/dev/null && w=-127
    ow=$(v=$w; oct)
    send "\\000\\000\\000\\$ow" && sleep 0.05 && send "\\000\\000\\000\\000"
    echo "mouse: wheel $w"
    ;;
  *)
    echo "Usage:"
    echo "  mouse.sh move <dx> <dy>   — move the cursor"
    echo "  mouse.sh click [l|r|m]    — click"
    echo "  mouse.sh dclick           — double click"
    echo "  mouse.sh wheel <n>        — scroll (+up/-down)"
    ;;
esac
