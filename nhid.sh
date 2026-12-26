#!/system/bin/sh
# s8hid nhid.sh v4.1 (CGM) — NetHunter HID helper (POSIX sh)
# Работает как на стороне Android, так и внутри Kali-чрута.

SYS_HIDG=/sys/class/hidg/hidg0/dev
CR=$(printf '\r')

usage() {
  echo "Использование: $0 <команда>"
  echo "  status             Проверить NetHunter-чрут и узел /dev/hidg0"
  echo "  fix                Создать/обновить /dev/hidg0 внутри чрута"
  echo "  duck <файл.ducky>  Выполнить DuckyScript через /dev/hidg0"
  echo "  test               Демо Ctrl+Shift+Esc через чрут-узел"
  exit 1
}

find_chroot() {
  for d in /data/local/nhsystem/*; do
    [ -d "$d" ] || continue
    B=$(basename "$d")
    # v4.2: авто-расплющивание вложенной распаковки (kali-arm64/kali-arm64)
    if [ -d "$d/$B" ] && [ -f "$d/$B/etc/os-release" ] && [ ! -f "$d/etc/os-release" ]; then
      mv "$d/$B"/* "$d/" 2>/dev/null
      rmdir "$d/$B" 2>/dev/null
      echo "$(date) chroot nested flattened: $d/$B -> $d" >> /data/adb/s8hid.log
    fi
    if [ -f "$d/etc/debian_version" ] || [ -f "$d/etc/os-release" ]; then
      echo "$d"
      return 0
    fi
  done
  if [ ! -d /system/bin ]; then
    if [ -f /etc/debian_version ] || [ -f /etc/os-release ]; then
      echo "/"
      return 0
    fi
  fi
  return 1
}

chroot_dev_path() {
  if [ "$1" = "/" ]; then
    echo "/dev/hidg0"
  else
    echo "$1/dev/hidg0"
  fi
}

chroot_dev_dir() {
  if [ "$1" = "/" ]; then
    echo "/dev"
  else
    echo "$1/dev"
  fi
}

get_sys_dev() {
  [ -r "$SYS_HIDG" ] || return 1
  SYS_DEV=$(cat "$SYS_HIDG" 2>/dev/null)
  case "$SYS_DEV" in *:*) ;; *) return 1 ;; esac
  SYS_MAJ=${SYS_DEV%%:*}
  SYS_MIN=${SYS_DEV##*:}
  SYS_HEX=$(printf '%x:%x' "$SYS_MAJ" "$SYS_MIN" 2>/dev/null)
  [ -n "$SYS_HEX" ]
}

cmd_status() {
  echo "=== CGM NetHunter HID Status ==="
  CHROOT=$(find_chroot)
  if [ -z "$CHROOT" ]; then
    echo "Чрут         : ❌ не найден (/data/local/nhsystem/*)"
    if get_sys_dev; then
      echo "sysfs hidg0  : ✅ $SYS_DEV (hex $SYS_HEX)"
    else
      echo "sysfs hidg0  : ❌ недоступен ($SYS_HIDG)"
    fi
    return 1
  fi

  echo "Чрут         : ✅ найден ($CHROOT)"
  CDEV=$(chroot_dev_path "$CHROOT")
  CDIR=$(chroot_dev_dir "$CHROOT")

  if [ "$CHROOT" != "/" ]; then
    DEV_ROOT=$(stat -c '%d' /dev 2>/dev/null)
    DEV_CHROOT=$(stat -c '%d' "$CDIR" 2>/dev/null)
    if [ -n "$DEV_ROOT" ] && [ "$DEV_ROOT" = "$DEV_CHROOT" ]; then
      echo "dev-маунт    : bind-mount (/dev == $CDIR)"
    else
      echo "dev-маунт    : отдельный ($CDIR)"
    fi
  fi

  SYS_OK=0
  if get_sys_dev; then
    SYS_OK=1
    echo "sysfs hidg0  : ✅ $SYS_DEV (hex $SYS_HEX)"
  else
    echo "sysfs hidg0  : ❌ недоступен ($SYS_HIDG)"
  fi

  if [ -c "$CDEV" ]; then
    CUR_HEX=$(stat -c '%t:%T' "$CDEV" 2>/dev/null)
    echo "Узел в чруте : ✅ $CDEV (char, hex ${CUR_HEX:-?})"
    if [ "$SYS_OK" = "1" ]; then
      if [ "$CUR_HEX" = "$SYS_HEX" ]; then
        echo "Совпадение   : ✅ maj:min совпадает ($SYS_DEV)"
        return 0
      else
        echo "Совпадение   : ❌ maj:min НЕ совпадает (чрут=$CUR_HEX, sysfs=$SYS_HEX)"
        return 1
      fi
    fi
    return 0
  elif [ -e "$CDEV" ]; then
    echo "Узел в чруте : ❌ $CDEV существует, но не char-устройство"
    return 1
  else
    echo "Узел в чруте : ❌ $CDEV отсутствует"
    return 1
  fi
}

cmd_fix() {
  CHROOT=$(find_chroot)
  if [ -z "$CHROOT" ]; then
    echo "❌ NetHunter-чрут не найден"
    return 1
  fi
  CDIR=$(chroot_dev_dir "$CHROOT")
  CDEV=$(chroot_dev_path "$CHROOT")
  if [ ! -d "$CDIR" ]; then
    echo "❌ Каталог $CDIR не найден"
    return 1
  fi
  if ! get_sys_dev; then
    echo "❌ $SYS_HIDG недоступен — сначала подними USB HID (action.sh)"
    return 1
  fi

  if [ "$CHROOT" != "/" ] && [ -d /dev ]; then
    AND_CUR=$(stat -c '%t:%T' /dev/hidg0 2>/dev/null)
    if [ ! -c /dev/hidg0 ] || [ "$AND_CUR" != "$SYS_HEX" ]; then
      rm -f /dev/hidg0
      mknod /dev/hidg0 c "$SYS_MAJ" "$SYS_MIN" 2>/dev/null
      chmod 666 /dev/hidg0 2>/dev/null
      chcon u:object_r:device:s0 /dev/hidg0 2>/dev/null
    fi
  fi

  CUR_HEX=$(stat -c '%t:%T' "$CDEV" 2>/dev/null)
  if [ ! -c "$CDEV" ] || [ "$CUR_HEX" != "$SYS_HEX" ]; then
    rm -f "$CDEV"
    mknod "$CDEV" c "$SYS_MAJ" "$SYS_MIN" 2>/dev/null
    chmod 666 "$CDEV" 2>/dev/null
    CUR_HEX=$(stat -c '%t:%T' "$CDEV" 2>/dev/null)
    if [ -c "$CDEV" ] && [ "$CUR_HEX" = "$SYS_HEX" ]; then
      echo "✅ Узел создан: $CDEV ($SYS_DEV)"
      return 0
    else
      echo "❌ Не удалось создать узел $CDEV"
      return 1
    fi
  else
    chmod 666 "$CDEV" 2>/dev/null
    echo "✅ Узел уже актуален: $CDEV ($SYS_DEV)"
    return 0
  fi
}

cmd_test() {
  CHROOT=$(find_chroot)
  if [ -z "$CHROOT" ]; then
    echo "❌ NetHunter-чрут не найден"
    return 1
  fi
  CDEV=$(chroot_dev_path "$CHROOT")
  if [ ! -c "$CDEV" ]; then
    echo "❌ Узел $CDEV отсутствует (выполни: $0 fix)"
    return 1
  fi
  timeout 3 sh -c 'exec 3>"$1" || exit 1; printf "\003\000\051\000\000\000\000\000" >&3 || exit 2; sleep 0.12; printf "\000\000\000\000\000\000\000\000" >&3 || exit 2' _ "$CDEV" 2>/dev/null
  RC=$?
  if [ "$RC" = "0" ]; then
    echo "✅ Демо Ctrl+Shift+Esc через $CDEV отправлено (ПК принял)"
    return 0
  else
    echo "❌ ПК не ответил через $CDEV (rc=$RC, проверь USB-кабель и state=CONFIGURED)"
    return 1
  fi
}

# === DuckHunter мини-парсер ===
TOTAL_MS=0
MAX_MS=60000
LIMIT_HIT=0

sleep_ms() {
  MS="$1"
  case "$MS" in
    ''|*[!0-9]*) return 0 ;;
  esac
  [ "$MS" -le 0 ] && return 0
  REM=$((MAX_MS - TOTAL_MS))
  if [ "$REM" -le 0 ]; then
    LIMIT_HIT=1
    return 1
  fi
  if [ "$MS" -gt "$REM" ]; then
    MS="$REM"
    LIMIT_HIT=1
  fi
  TOTAL_MS=$((TOTAL_MS + MS))
  SEC=$((MS / 1000))
  RMS=$((MS % 1000))
  if [ "$RMS" -lt 10 ]; then
    FRAC="00$RMS"
  elif [ "$RMS" -lt 100 ]; then
    FRAC="0$RMS"
  else
    FRAC="$RMS"
  fi
  sleep "${SEC}.${FRAC}"
  if [ "$LIMIT_HIT" = "1" ]; then
    return 1
  fi
  return 0
}

map_ascii() {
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
    *) return 1 ;;
  esac
  return 0
}

map_keyname() {
  KN="$1"
  KK=0
  case "$KN" in
    ENTER|RETURN) KK=40 ;;
    ESC|ESCAPE) KK=41 ;;
    BACKSPACE) KK=42 ;;
    TAB) KK=43 ;;
    SPACE) KK=44 ;;
    CAPSLOCK) KK=57 ;;
    F1) KK=58 ;; F2) KK=59 ;; F3) KK=60 ;; F4) KK=61 ;;
    F5) KK=62 ;; F6) KK=63 ;; F7) KK=64 ;; F8) KK=65 ;;
    F9) KK=66 ;; F10) KK=67 ;; F11) KK=68 ;; F12) KK=69 ;;
    PRINTSCREEN) KK=70 ;;
    HOME) KK=74 ;; PAGEUP) KK=75 ;; DEL|DELETE) KK=76 ;; END) KK=77 ;; PAGEDOWN) KK=78 ;;
    RIGHT|RIGHTARROW) KK=79 ;; LEFT|LEFTARROW) KK=80 ;; DOWN|DOWNARROW) KK=81 ;; UP|UPARROW) KK=82 ;;
    *)
      if [ "${#KN}" -eq 1 ]; then
        if map_ascii "$KN"; then
          return 0
        fi
      fi
      return 1
      ;;
  esac
  return 0
}

send_report() {
  OM=$(printf '%03o' "$1")
  OK=$(printf '%03o' "$2")
  printf "\\${OM}\\000\\${OK}\\000\\000\\000\\000\\000" >&3 || return 1
  sleep 0.05
  printf '\000\000\000\000\000\000\000\000' >&3 || return 1
  sleep 0.01
  return 0
}

send_string() {
  S="$1"
  while [ -n "$S" ]; do
    REST="${S#?}"
    CH="${S%"$REST"}"
    S="$REST"
    if map_ascii "$CH"; then
      send_report "$KM" "$KK" || return 1
      TOTAL_MS=$((TOTAL_MS + 60))
      if [ "$TOTAL_MS" -ge "$MAX_MS" ]; then
        LIMIT_HIT=1
        return 1
      fi
    fi
  done
  return 0
}

trim_left() {
  V="$1"
  while :; do
    case "$V" in
      ' '*) V="${V# }" ;;
      '	'*) V="${V#	}" ;;
      *) break ;;
    esac
  done
  printf '%s' "$V"
}

cmd_duck() {
  FILE="$1"
  if [ -z "$FILE" ]; then
    echo "❌ Укажи путь к .ducky файлу"
    return 1
  fi
  if [ ! -f "$FILE" ] || [ ! -r "$FILE" ]; then
    echo "❌ Файл не найден или не читается: $FILE"
    return 1
  fi

  HID_DEV=""
  if [ -c /dev/hidg0 ]; then
    HID_DEV=/dev/hidg0
  else
    CHROOT=$(find_chroot)
    if [ -n "$CHROOT" ]; then
      CDEV=$(chroot_dev_path "$CHROOT")
      [ -c "$CDEV" ] && HID_DEV="$CDEV"
    fi
  fi
  if [ -z "$HID_DEV" ]; then
    echo "❌ /dev/hidg0 не найден"
    return 1
  fi

  timeout 1 sh -c 'printf "\000\000\000\000\000\000\000\000" > "$1"' _ "$HID_DEV" 2>/dev/null || {
    echo "❌ ПК не читает $HID_DEV (проверь кабель и состояние CONFIGURED)"
    return 1
  }

  exec 3>"$HID_DEV" || {
    echo "❌ Не удалось открыть $HID_DEV"
    return 1
  }

  DEFAULT_DELAY=0
  TOTAL_MS=0
  LIMIT_HIT=0
  IN_REM_BLOCK=0
  LINES_EXEC=0

  while IFS= read -r RAW || [ -n "$RAW" ]; do
    LINE="${RAW%"$CR"}"
    LINE=$(trim_left "$LINE")
    [ -n "$LINE" ] || continue

    if [ "$IN_REM_BLOCK" = "1" ]; then
      case "$LINE" in
        END_REM*|'END REM'*) IN_REM_BLOCK=0 ;;
      esac
      continue
    fi

    case "$LINE" in
      REM_BLOCK*|'REM BLOCK'*)
        IN_REM_BLOCK=1
        continue
        ;;
      REM|REM\ *|REM\	*|\#*)
        continue
        ;;
    esac

    # Разделяем команду и аргумент
    CMD="${LINE%%[ 	]*}"
    if [ "$CMD" = "$LINE" ]; then
      ARG=""
    else
      ARG="${LINE#"$CMD"}"
      ARG=$(trim_left "$ARG")
    fi

    DID_DELAY=0
    case "$CMD" in
      DEFAULTDELAY|DEFAULT_DELAY)
        case "$ARG" in
          ''|*[!0-9]*) ;;
          *) DEFAULT_DELAY="$ARG" ;;
        esac
        DID_DELAY=1
        ;;
      DELAY)
        sleep_ms "$ARG" || break
        DID_DELAY=1
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      STRING)
        send_string "$ARG" || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      STRINGLN)
        send_string "$ARG" || break
        send_report 0 40 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      ENTER|RETURN)
        send_report 0 40 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      SPACE)
        send_report 0 44 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      TAB)
        send_report 0 43 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      ESC|ESCAPE)
        send_report 0 41 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      BACKSPACE)
        send_report 0 42 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      DEL|DELETE)
        send_report 0 76 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      CAPSLOCK)
        send_report 0 57 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      UP|UPARROW)
        send_report 0 82 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      DOWN|DOWNARROW)
        send_report 0 81 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      LEFT|LEFTARROW)
        send_report 0 80 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      RIGHT|RIGHTARROW)
        send_report 0 79 || break
        LINES_EXEC=$((LINES_EXEC + 1))
        ;;
      F1|F2|F3|F4|F5|F6|F7|F8|F9|F10|F11|F12)
        if map_keyname "$CMD"; then
          send_report 0 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      GUI|WINDOWS)
        if [ -z "$ARG" ]; then
          send_report 8 0 || break
          LINES_EXEC=$((LINES_EXEC + 1))
        elif map_keyname "$ARG"; then
          send_report 8 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      CTRL|CONTROL)
        if map_keyname "$ARG"; then
          send_report 1 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      ALT)
        if map_keyname "$ARG"; then
          send_report 4 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      SHIFT)
        if map_keyname "$ARG"; then
          send_report 2 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      CTRL-ALT)
        if map_keyname "$ARG"; then
          send_report 5 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      CTRL-SHIFT)
        if map_keyname "$ARG"; then
          send_report 3 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      ALT-SHIFT)
        if [ -z "$ARG" ]; then
          send_report 6 0 || break
          LINES_EXEC=$((LINES_EXEC + 1))
        elif map_keyname "$ARG"; then
          send_report 6 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      CTRL-GUI|GUI-CTRL)
        if map_keyname "$ARG"; then
          send_report 9 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      ALT-GUI)
        if map_keyname "$ARG"; then
          send_report 12 "$KK" || break
          LINES_EXEC=$((LINES_EXEC + 1))
        fi
        ;;
      *)
        echo "⚠ Неизвестная команда: $LINE" >&2
        ;;
    esac

    if [ "$DID_DELAY" = "0" ] && [ "$DEFAULT_DELAY" -gt 0 ] 2>/dev/null; then
      sleep_ms "$DEFAULT_DELAY" || break
    fi
  done < "$FILE"

  printf '\000\000\000\000\000\000\000\000' >&3 2>/dev/null || true
  exec 3>&-

  if [ "$LIMIT_HIT" = "1" ]; then
    echo "⚠ Суммарный лимит 60с достигнут, выполнение остановлено (команд: $LINES_EXEC)"
  else
    echo "✅ Ducky-скрипт выполнен ($LINES_EXEC команд, ${TOTAL_MS} мс)"
  fi
  return 0
}

case "$1" in
  status) cmd_status ;;
  fix)    cmd_fix ;;
  test)   cmd_test ;;
  duck)   cmd_duck "$2" ;;
  *)      usage ;;
esac
