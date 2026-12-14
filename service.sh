#!/system/bin/sh
# adb_tcp_5555 v2.2 — 方易通车机 + 小米手机通用
# 固定端口 adb TCP（默认55555），重启/WiFi变化自动恢复
# 来源白名单默认: 100.64.0.0/24 + 常见内网段 10/8、172.16/12、192.168/16
# adbd 本身只能绑全部网卡，白名单用防火墙实现；不影响上网与 USB 调试
MODDIR=${0%/*}
LOG=/data/local/tmp/adb_tcp_boot.log
LOG2=$MODDIR/boot.log
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> $LOG 2>/dev/null; echo "$(date '+%m-%d %H:%M:%S') $*" >> $LOG2 2>/dev/null; }
echo "$(date) service.sh v2.2 start" > $LOG 2>/dev/null
echo "$(date) service.sh v2.2 start" > $LOG2 2>/dev/null

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 120 ]; do
  sleep 1; i=$((i+1))
done
sleep 3

MANU=$(getprop ro.product.manufacturer)
case "$MANU" in
  [Xx]iaomi|[Rr]edmi|[Pp][Oo][Cc][Oo]) IS_MI=1 ;;
  *) IS_MI=0 ;;
esac

DEFAULT_ALLOW="100.64.0.0/24 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16"

CFG=""
for f in /sdcard/Download/ADB/adb_tcp.conf /storage/emulated/0/Download/ADB/adb_tcp.conf; do
  [ -f "$f" ] && CFG="$f" && break
done
if [ -z "$CFG" ] && [ -d /sdcard/Download ]; then
  mkdir -p /sdcard/Download/ADB 2>/dev/null
  CFG=/sdcard/Download/ADB/adb_tcp.conf
  {
    echo "# adb tcp config, reboot to apply"
    echo "port=55555"
    echo "enable=1"
    echo "allow=$DEFAULT_ALLOW"
  } > "$CFG" 2>/dev/null
  [ -f "$CFG" ] || CFG=""
fi
get_conf() {
  [ -n "$CFG" ] && grep -E "^$1=" "$CFG" 2>/dev/null | tail -n 1 | cut -d= -f2- | sed 's/\r//g; s/^[ \t]*//; s/[ \t]*$//'
}
PORT=$(get_conf port)
case "$PORT" in ''|*[!0-9]*) PORT=55555 ;; esac
{ [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; } && PORT=55555
ENABLE=$(get_conf enable)
[ -z "$ENABLE" ] && ENABLE=1
ALLOW=$(get_conf allow)
if ! grep -q '^allow=' "$CFG" 2>/dev/null; then
  ALLOW="$DEFAULT_ALLOW"
fi
HEX=$(printf '%04X' "$PORT" 2>/dev/null)
[ -z "$HEX" ] && HEX=$(printf '%04x' "$PORT" | tr 'a-f' 'A-F')
log "device=$MANU is_mi=$IS_MI cfg=$CFG port=$PORT enable=$ENABLE allow=$ALLOW"
HAS_IPT=1
command -v iptables >/dev/null 2>&1 || HAS_IPT=0
if [ "$HAS_IPT" = "0" ] && [ -n "$ALLOW" ]; then
  log "WARNING: iptables not found, source restriction NOT applied"
fi
if [ "$ENABLE" != "1" ]; then
  log "disabled by config, exit"
  exit 0
fi

listening() { grep -ih ":$HEX " /proc/net/tcp /proc/net/tcp6 2>/dev/null | grep -q " 0A "; }

apply_props() {
  settings put global adb_enabled 1 2>/dev/null
  setprop service.adb.tcp.port $PORT
  setprop persist.adb.tcp.port $PORT
  if [ "$IS_MI" != "1" ]; then
    # 方易通/展讯私有开关组（应用管家配方）
    setprop persist.internet.adb_enable 1
    setprop persist.sys.adb.wiress.enable 1
    setprop persist.sv.debug.adb_enable 1
    setprop persist.service.adb.enable 1
    setprop persist.adb.tcpip $PORT
    setprop persist.service.adb.button.visible ON
    setprop persist.sys.adb.debug.wiress.enable 1
    setprop persist.sys.usb.adb on
  fi
  setprop ctl.restart adbd
}

fw_apply() {
  [ "$HAS_IPT" = "0" ] && return 0
  if [ -n "$ALLOW" ]; then
    iptables -w -N ADBTCP 2>/dev/null
    iptables -w -F ADBTCP
    for c in $ALLOW; do
      iptables -w -A ADBTCP -s "$c" -j ACCEPT
    done
    iptables -w -A ADBTCP -j DROP
    iptables -w -C INPUT -p tcp --dport $PORT -j ADBTCP 2>/dev/null || \
      iptables -w -I INPUT 1 -p tcp --dport $PORT -j ADBTCP
    ip6tables -w -C INPUT -p tcp --dport $PORT -j DROP 2>/dev/null || \
      ip6tables -w -I INPUT 1 -p tcp --dport $PORT -j DROP
  else
    while iptables -w -D INPUT -p tcp --dport $PORT -j ADBTCP 2>/dev/null; do :; done
    iptables -w -F ADBTCP 2>/dev/null
    iptables -w -X ADBTCP 2>/dev/null
    while ip6tables -w -D INPUT -p tcp --dport $PORT -j DROP 2>/dev/null; do :; done
  fi
}
fw_ok() {
  [ "$HAS_IPT" = "0" ] && return 0
  [ -z "$ALLOW" ] && return 0
  iptables -w -C INPUT -p tcp --dport $PORT -j ADBTCP 2>/dev/null || return 1
  for c in $ALLOW; do
    iptables -w -C ADBTCP -s "$c" -j ACCEPT 2>/dev/null || return 1
  done
  return 0
}

verify() {
  j=0
  while [ $j -lt 10 ]; do
    listening && return 0
    sleep 1; j=$((j+1))
  done
  return 1
}

planA() { log "planA: props + ctl.restart"; apply_props; verify; }
planB() {
  log "planB: scan adb.enable props"
  getprop | grep 'adb.enable]' | while IFS= read -r line; do
    k=$(echo "$line" | cut -d: -f1 | tr -d '[] ')
    [ -n "$k" ] && setprop "$k" 1
  done
  setprop persist.service.debuggable 1
  setprop persist.sys.adb.enable 1
  apply_props
  verify
}
planC() {
  log "planC: kill adbd"
  apply_props
  kill $(pidof adbd) 2>/dev/null
  sleep 2
  listening || setprop ctl.start adbd
  verify
}
planD() {
  log "planD: /oem/app/fyt.prop"
  mount -o remount,rw /oem 2>/dev/null
  if [ -w /oem/app/fyt.prop ]; then
    grep -q "^service.adb.tcp.port=" /oem/app/fyt.prop || echo "service.adb.tcp.port=$PORT" >> /oem/app/fyt.prop
    mount -o remount,ro /oem 2>/dev/null
    setprop ctl.restart adbd
    verify && return 0
    return 1
  fi
  return 1
}

OK=""
PLANS="A"
[ "$IS_MI" != "1" ] && PLANS="A B C D"
for P in $PLANS; do
  if plan$P; then OK=$P; break; fi
  log "plan$P failed"
done
fw_apply
if [ -n "$OK" ]; then
  log "SUCCESS plan$OK listen=yes allow=${ALLOW:-any}"
else
  log "ALL PLANS FAILED"
fi

# 守护循环：WiFi开关/系统重启adbd/防火墙规则被清 都会自动恢复
LAST_STATE=ok
while :; do
  sleep 30
  if ! listening; then
    log "watchdog: port lost, re-apply"
    apply_props
    verify && log "watchdog: restored" || log "watchdog: restore FAILED"
  fi
  if ! fw_ok; then
    log "watchdog: firewall rules lost, re-apply"
    fw_apply
  fi
done
