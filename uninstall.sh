#!/system/bin/sh
CFG=/sdcard/Download/ADB/adb_tcp.conf
PORT=55555
if [ -f "$CFG" ]; then
  P=$(grep -E "^port=" "$CFG" | tail -n 1 | cut -d= -f2- | tr -d '\r ')
  case "$P" in ''|*[!0-9]*) ;; *) PORT=$P ;; esac
fi
# 清防火墙
while iptables -w -D INPUT -p tcp --dport $PORT -j ADBTCP 2>/dev/null; do :; done
iptables -w -F ADBTCP 2>/dev/null
iptables -w -X ADBTCP 2>/dev/null
while ip6tables -w -D INPUT -p tcp --dport $PORT -j DROP 2>/dev/null; do :; done
# 关 TCP adb
setprop service.adb.tcp.port -1
setprop persist.adb.tcp.port -1
rm -f /data/local/tmp/adb_tcp_boot.log /data/local/tmp/adb_tcp_mode
# 方易通 fyt.prop 清理
mount -o remount,rw /oem 2>/dev/null
if [ -w /oem/app/fyt.prop ]; then
  sed -i "/^service.adb.tcp.port=$PORT/d" /oem/app/fyt.prop
  mount -o remount,ro /oem 2>/dev/null
fi
setprop ctl.restart adbd
