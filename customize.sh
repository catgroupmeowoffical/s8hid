#!/system/bin/sh
# s8hid customize v4.3 (CGM) — KernelSU/Magisk installer hook
D="${MODPATH:-${MODDIR:-/data/adb/modules/s8hid}}"

ui_print "- S8 HID Keyboard v4.3 (CGM)"
ui_print "- Останавливаю старый демон..."
if [ -f /data/adb/s8svc.lock/pid ]; then
  OLD=$(cat /data/adb/s8svc.lock/pid 2>/dev/null)
  if [ -n "$OLD" ] && kill -0 "$OLD" 2>/dev/null; then
    if grep -qa "s8hid" "/proc/$OLD/cmdline" 2>/dev/null || grep -qa "service.sh" "/proc/$OLD/cmdline" 2>/dev/null; then
      kill "$OLD" 2>/dev/null
      sleep 1
      kill -9 "$OLD" 2>/dev/null
    fi
  fi
fi
pkill -f "/data/adb/modules/s8hid/service.sh" 2>/dev/null
rm -rf /data/adb/s8svc.lock

ui_print "- Выставляю права на скрипты..."
chmod 755 "$D/action.sh" "$D/typekey.sh" "$D/nhid.sh" "$D/service.sh" "$D/post-fs-data.sh" "$D/uninstall.sh" "$D/rebind.sh" "$D/mouse.sh" 2>/dev/null
chmod 644 "$D/module.prop" 2>/dev/null

ui_print "- Готово! Нажми ▶ (Действие) или перезагрузи телефон, затем открой WebUI."
