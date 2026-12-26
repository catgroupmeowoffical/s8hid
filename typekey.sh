#!/system/bin/sh
# s8hid typekey v4.0 (CGM) — CLI утилита для /dev/hidg0
# Использование:
#   ./typekey.sh <m> <k>
#   ./typekey.sh text <ASCII>
#   ./typekey.sh status

DEV=/dev/hidg0
E=/sys/class/android_usb/android0

usage() {
  echo "Usage:"
  echo "  $0 <m> <k>        Send key (m=0..255, k=0..255)"
  echo "  $0 text <ASCII>   Type ASCII text (US layout)"
  echo "  $0 status         Show HID & USB status"
  exit 1
}

is_uint() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
  esac
  [ "$1" -ge 0 ] && [ "$1" -le 255 ] 2>/dev/null
}

show_status() {
  ST=$(cat "$E/state" 2>/dev/null)
  FN=$(cat "$E/functions" 2>/dev/null)
  EN=$(cat "$E/enable" 2>/dev/null)
  UDC=$(cat /config/usb_gadget/g1/UDC 2>/dev/null)
  PID=$(cat /data/adb/s8svc.lock/pid 2>/dev/null)
  ALIVE=0
  if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then
    ALIVE=1
  fi

  if [ -c "$DEV" ]; then
    NODE="OK ($(stat -c '%t:%T' "$DEV" 2>/dev/null))"
    timeout 1 sh -c 'printf "\000\000\000\000\000\000\000\000" > /dev/hidg0' 2>/dev/null
    if [ "$?" = "0" ]; then
      HOST="ACTIVE"
    else
      HOST="NO_HOST"
    fi
  elif [ -e "$DEV" ]; then
    NODE="NOT_CHAR"
    HOST="NO_NODE"
  else
    NODE="MISSING"
    HOST="NO_NODE"
  fi

  echo "NODE=$NODE"
  echo "HOST_READ=$HOST"
  echo "STATE=${ST:-UNKNOWN}"
  echo "FUNCTIONS=${FN:-NONE}"
  echo "ENABLE=${EN:-UNKNOWN}"
  echo "UDC=${UDC:-EMPTY}"
  echo "SERVICE_PID=${PID:-NONE} ALIVE=$ALIVE"
  exit 0
}

send_key() {
  M="$1"
  K="$2"
  is_uint "$M" || { echo "ERR: bad modifier '$M'" >&2; exit 2; }
  is_uint "$K" || { echo "ERR: bad keycode '$K'" >&2; exit 2; }
  [ -c "$DEV" ] || { echo "ERR: $DEV missing" >&2; exit 3; }

  OM=$(printf '%03o' "$M")
  OK=$(printf '%03o' "$K")
  timeout 3 sh -c 'exec 3>"$1" || exit 1; printf "\\$2\\000\\$3\\000\\000\\000\\000\\000" >&3 || exit 2; sleep 0.12; printf "\\000\\000\\000\\000\\000\\000\\000\\000" >&3 || exit 2' _ "$DEV" "$OM" "$OK" 2>/dev/null
  RC=$?
  if [ "$RC" != "0" ]; then
    echo "ERR: host write failed (rc=$RC)" >&2
    exit "$RC"
  fi
  echo "OK ($M,$K)"
}

map_ascii() {
  # Sets KM and KK for single char $1; returns 1 if unsupported
  KM=0
  KK=0
  case "$1" in
    a) KK=4 ;; b) KK=5 ;; c) KK=6 ;; d) KK=7 ;; e) KK=8 ;; f) KK=9 ;; g) KK=10 ;;
    h) KK=11 ;; i) KK=12 ;; j) KK=13 ;; k) KK=14 ;; l) KK=15 ;; m) KK=16 ;; n) KK=17 ;;
    o) KK=18 ;; p) KK=19 ;; q) KK=20 ;; r) KK=21 ;; s) KK=22 ;; t) KK=23 ;; u) KK=24 ;;
    v) KK=25 ;; w) KK=26 ;; x) KK=27 ;; y) KK=28 ;; z) KK=29 ;;
    A) KM=2; KK=4 ;; B) KM=2; KK=5 ;; C) KM=2; KK=6 ;; D) KM=2; KK=7 ;; E) KM=2; KK=8 ;;
    F) KM=2; KK=9 ;; G) KM=2; KK=10 ;; H) KM=2; KK=11 ;; I) KM=2; KK=12 ;; J) KM=2; KK=13 ;;
    K) KM=2; KK=14 ;; L) KM=2; KK=15 ;; M) KM=2; KK=16 ;; N) KM=2; KK=17 ;; O) KM=2; KK=18 ;;
    P) KM=2; KK=19 ;; Q) KM=2; KK=20 ;; R) KM=2; KK=21 ;; S) KM=2; KK=22 ;; T) KM=2; KK=23 ;;
    U) KM=2; KK=24 ;; V) KM=2; KK=25 ;; W) KM=2; KK=26 ;; X) KM=2; KK=27 ;; Y) KM=2; KK=28 ;;
    Z) KM=2; KK=29 ;;
    1) KK=30 ;; 2) KK=31 ;; 3) KK=32 ;; 4) KK=33 ;; 5) KK=34 ;;
    6) KK=35 ;; 7) KK=36 ;; 8) KK=37 ;; 9) KK=38 ;; 0) KK=39 ;;
    ' ') KK=44 ;;
    '-') KK=45 ;; '=') KK=46 ;; '[') KK=47 ;; ']') KK=48 ;; '\') KK=49 ;;
    ';') KK=51 ;; "'") KK=52 ;; '`') KK=53 ;; ',') KK=54 ;; '.') KK=55 ;; '/') KK=56 ;;
    '!') KM=2; KK=30 ;; '@') KM=2; KK=31 ;; '#') KM=2; KK=32 ;; '$') KM=2; KK=33 ;;
    '%') KM=2; KK=34 ;; '^') KM=2; KK=35 ;; '&') KM=2; KK=36 ;; '*') KM=2; KK=37 ;;
    '(') KM=2; KK=38 ;; ')') KM=2; KK=39 ;; '_') KM=2; KK=45 ;; '+') KM=2; KK=46 ;;
    '{') KM=2; KK=47 ;; '}') KM=2; KK=48 ;; '|') KM=2; KK=49 ;; ':') KM=2; KK=51 ;;
    '"') KM=2; KK=52 ;; '~') KM=2; KK=53 ;; '<') KM=2; KK=54 ;; '>') KM=2; KK=55 ;;
    '?') KM=2; KK=56 ;;
    '	') KK=43 ;;
    '
') KK=40 ;;
    *) return 1 ;;
  esac
  return 0
}

send_text() {
  [ -c "$DEV" ] || { echo "ERR: $DEV missing" >&2; exit 3; }
  S="$1"
  [ -n "$S" ] || { echo "OK (empty)"; exit 0; }

  # Быстрая проверка, что хост отвечает, чтобы не висеть на длинной строке
  timeout 1 sh -c 'printf "\000\000\000\000\000\000\000\000" > /dev/hidg0' 2>/dev/null || {
    echo "ERR: host not reading" >&2
    exit 4
  }

  exec 3>"$DEV" || { echo "ERR: cannot open $DEV" >&2; exit 3; }
  CNT=0
  SKIP=0
  while [ -n "$S" ]; do
    REST="${S#?}"
    CH="${S%"$REST"}"
    S="$REST"
    if map_ascii "$CH"; then
      OM=$(printf '%03o' "$KM")
      OK=$(printf '%03o' "$KK")
      printf "\\${OM}\\000\\${OK}\\000\\000\\000\\000\\000" >&3 || { exec 3>&-; echo "ERR: write fail" >&2; exit 5; }
      sleep 0.04
      printf '\000\000\000\000\000\000\000\000' >&3 || { exec 3>&-; echo "ERR: release fail" >&2; exit 5; }
      sleep 0.02
      CNT=$((CNT + 1))
    else
      SKIP=$((SKIP + 1))
    fi
  done
  exec 3>&-
  echo "OK typed=$CNT skipped=$SKIP"
}

case "$1" in
  status)
    show_status
    ;;
  text)
    shift
    [ "$#" -ge 1 ] || usage
    send_text "$*"
    ;;
  *)
    [ "$#" -eq 2 ] || usage
    send_key "$1" "$2"
    ;;
esac
