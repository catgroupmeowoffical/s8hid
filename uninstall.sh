#!/system/bin/sh
# s8hid uninstall v4.0 (CGM)
LOCK=/data/adb/s8svc.lock
if [ -f "$LOCK/pid" ]; then
  P=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -n "$P" ] && kill -0 "$P" 2>/dev/null; then
    kill "$P" 2>/dev/null
    sleep 1
    kill -9 "$P" 2>/dev/null
  fi
fi
pkill -f "/data/adb/modules/s8hid/service.sh" 2>/dev/null
rm -rf "$LOCK" /data/adb/s8hid.log /data/adb/s8hid.log.tmp
