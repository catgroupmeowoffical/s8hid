#!/system/bin/sh
# s8hid mouse v4.3 (CGM) — управление мышью ПК с телефона через /dev/hidg1
# Использование:
#   mouse.sh move <dx> <dy>     — сдвинуть курсор (отрицательные = влево/вверх)
#   mouse.sh click [l|r|m]      — клик (левый по умолчанию)
#   mouse.sh dclick             — двойной клик
#   mouse.sh wheel <n>          — прокрутка (положит. = вверх)
#   mouse.sh rclick             — правый клик (алиас)
# Репорт 4 байта: [кнопки][x][y][колесо], значения со знаком (-128..127)
NODE=/dev/hidg1
oct() { printf '%03o' $(( (v + 256) % 256 )) 2>/dev/null; }

send() { timeout 3 sh -c "printf \"$1\" > $NODE" 2>/dev/null; }

move() {
  dx=$1; dy=$2
  [ -n "$dx" ] || dx=0
  [ -n "$dy" ] || dy=0
  [ -c "$NODE" ] || { echo "нет $NODE — запусти ФИКС в модуле"; exit 1; }
  # большие сдвиги бьём на шаги по 120
  while [ "$dx" != 0 ] || [ "$dy" != 0 ]; do
    sx=$dx; sy=$dy
    [ "$sx" -gt 120 ] 2>/dev/null && sx=120
    [ "$sx" -lt -120 ] 2>/dev/null && sx=-120
    [ "$sy" -gt 120 ] 2>/dev/null && sy=120
    [ "$sy" -lt -120 ] 2>/dev/null && sy=-120
    ox=$(v=$sx; oct); oy=$(v=$sy; oct)
    send "\\000\\$ox\\$oy\\000" || { echo "хост не читает мышь (rc=$?) — кабель в ПК?"; exit 2; }
    dx=$((dx - sx)); dy=$((dy - sy))
    [ "$dx" != 0 ] || [ "$dy" != 0 ] && sleep 0.02
  done
  send "\\000\\000\\000\\000"
  return 0
}

button() {
  b=$1
  send "\\$b\\000\\000\\000" || { echo "хост не читает (rc=$?)"; exit 2; }
  sleep 0.05
  send "\\000\\000\\000\\000"
}

case "$1" in
  move)
    move "$2" "$3"
    echo "мышь: сдвиг ($2,$3) отправлен"
    ;;
  click)
    case "$2" in
      r) B=\002 ;;
      m) B=\004 ;;
      *) B=\001 ;;
    esac
    button "$B"
    echo "мышь: клик отправлен"
    ;;
  rclick) button "\\002"; echo "мышь: правый клик" ;;
  dclick)
    button "\\001"; sleep 0.08; button "\\001"
    echo "мышь: двойной клик"
    ;;
  wheel)
    w=$2
    [ -n "$w" ] || w=1
    [ "$w" -gt 127 ] 2>/dev/null && w=127
    [ "$w" -lt -127 ] 2>/dev/null && w=-127
    ow=$(v=$w; oct)
    send "\\000\\000\\000\\$ow" && sleep 0.05 && send "\\000\\000\\000\\000"
    echo "мышь: колесо $w"
    ;;
  *)
    echo "Использование:"
    echo "  mouse.sh move <dx> <dy>   — сдвиг курсора"
    echo "  mouse.sh click [l|r|m]    — клик"
    echo "  mouse.sh dclick           — двойной клик"
    echo "  mouse.sh wheel <n>        — прокрутка (+вверх/-вниз)"
    ;;
esac
