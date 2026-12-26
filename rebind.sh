#!/system/bin/sh
# s8hid rebind v4.3 (CGM) — ЧИСТАЯ пересборка USB в состав «клавиатура + мышь + adb»
# Фиксы, проверенные на живую:
#  1) Samsung USB HAL вешает на конфиг лишние функции (acm, dm, ncm, ptp, rndis...)
#     — hid теряется в лимитах интерфейсов. Вычищаем всё лишнее из configs/b.1.
#  2) Windows кэширует сломанный профиль по VID/PID — ротируем idProduct при каждом фиксе.
#  3) Правильный порядок ребинда: enable 0 -> UDC off -> санитария configfs -> UDC on -> enable 1.
#  4) v4.3: вторая HID-функция hid.1 = МЫШЬ (/dev/hidg1). Особенность ядра 4.4:
#     hidg1 появляется в sysfs после цикла unbind->bind — rebind это и делает.
MODDIR=${0%/*}
[ "$MODDIR" = "$0" ] && MODDIR=.
LOG=/data/adb/s8hid.log
E=/sys/class/android_usb/android0
C=/config/usb_gadget/g1
[ -d "$C/functions" ] || { echo "configfs недоступен"; exit 1; }

echo "$(date) rebind: начало fn=[$(cat $E/functions 2>/dev/null)]" >> "$LOG"

# --- 1. Отключить гаджет (порядок важен! сначала enable, потом UDC) ---
echo 0 > "$E/enable" 2>/dev/null
sleep 2
echo "" > "$C/UDC" 2>/dev/null
sleep 1

# --- 2. Санитария configfs: оставить только hid.0 (клавиатура), hid.1 (мышь), adb ---
for f in accessory.0 audio_source.0 conn_gadget.0 dm.0 acm.0 midi.0 mtp.0 ncm.0 ptp.0 rndis.0; do
  [ -e "$C/configs/b.1/$f" ] && rm -f "$C/configs/b.1/$f" 2>/dev/null
done

# --- 2.1 v4.3: гарантия функции мыши hid.1 ---
if [ ! -d "$C/functions/hid.1" ] || [ ! -L "$C/configs/b.1/hid.1" ]; then
  mkdir -p "$C/functions/hid.1" "$C/configs/b.1" 2>/dev/null
  printf '\005\001\011\002\241\001\011\001\241\000\005\011\031\001\051\003\025\000\045\001\225\003\165\001\201\002\225\001\165\005\201\001\005\001\011\060\011\061\025\201\045\177\165\010\225\002\201\006\011\070\025\201\045\177\165\010\225\001\201\006\300\300' > "$C/functions/hid.1/report_desc" 2>/dev/null
  echo 4 > "$C/functions/hid.1/report_length" 2>/dev/null
  echo 0 > "$C/functions/hid.1/protocol" 2>/dev/null
  echo 1 > "$C/functions/hid.1/subclass" 2>/dev/null
  [ -L "$C/configs/b.1/hid.1" ] || ln -s "$C/functions/hid.1" "$C/configs/b.1/hid.1" 2>/dev/null
  echo "$(date) rebind: hid.1 (мышь) создана" >> "$LOG"
fi

# --- 3. Ротация PID (десятичный вход, hex-парсинг, верхний предел) ---
CURHEX=$(cat "$C/idProduct" 2>/dev/null | tr -dc '0-9a-fA-F' | tr 'A-F' 'a-f')
case "$CURHEX" in ''|*[!0-9a-f]*) CURHEX=1acc ;; esac
NEW=$((0x$CURHEX + 1))
[ "$NEW" -gt 6903 ] && NEW=6860   # 0x1acc
NEWPID=$(printf '0x%x' "$NEW" 2>/dev/null)
[ -n "$NEWPID" ] && echo "$NEWPID" > "$C/idProduct" 2>/dev/null
echo "$(date) rebind: idProduct $CURHEX -> $(cat $C/idProduct 2>/dev/null)" >> "$LOG"

# --- 4. Поднять гаджет ---
echo 10c00000.dwc3 > "$C/UDC" 2>/dev/null
sleep 1
echo 1 > "$E/enable" 2>/dev/null
sleep 6

# --- 5. Узлы /dev/hidg0 и /dev/hidg1 ---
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

# --- 6. Нейтральный проб (release-репорт из нулей: безвреден, клавиш не жмёт) ---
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
  echo "ФИКС ОК: state=$STATE fn=$FN — хост читает, hidg: $(ls /sys/class/hidg/ 2>/dev/null | tr '\n' ' ')"
  exit 0
else
  echo "ФИКС ЧАСТИЧНЫЙ: state=$STATE fn=$FN — хост пока не читает (переткни кабель или повтори)"
  exit 2
fi
