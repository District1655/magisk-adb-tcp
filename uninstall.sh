#!/system/bin/sh
CFG=/sdcard/Download/ADB/adb_tcp.conf
PORT=55555
if [ -f "$CFG" ]; then
  P=$(grep -E "^port=" "$CFG" | tail -n 1 | cut -d= -f2- | tr -d '\r ')
  case "$P" in ''|*[!0-9]*) ;; *) PORT=$P ;; esac
fi
rm -f /data/local/tmp/adb_tcp_boot.log /data/local/tmp/adb_tcp_mode
setprop persist.adb.tcp.port ""
mount -o remount,rw /oem 2>/dev/null
if [ -w /oem/app/fyt.prop ]; then
  sed -i "/service.adb.tcp.port=$PORT/d" /oem/app/fyt.prop
  mount -o remount,ro /oem 2>/dev/null
fi
