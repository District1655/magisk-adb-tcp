#!/system/bin/sh
LOG=/data/local/tmp/adb_tcp_boot.log
MODE=/data/local/tmp/adb_tcp_mode
log() { echo "$(date) $*" >> $LOG; }
echo "$(date) service.sh start" > $LOG

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 120 ]; do
  sleep 1; i=$((i+1))
done
sleep 3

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
    echo "plans=A B C D"
  } > "$CFG" 2>/dev/null
  [ -f "$CFG" ] && log "default config created: $CFG" || CFG=""
fi

get_conf() {
  [ -n "$CFG" ] && grep -E "^$1=" "$CFG" 2>/dev/null | tail -n 1 | cut -d= -f2- | tr -d '\r '
}

PORT=$(get_conf port)
case "$PORT" in
  ''|*[!0-9]*) PORT=55555 ;;
esac
[ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ] && PORT=55555
ENABLE=$(get_conf enable)
[ -z "$ENABLE" ] && ENABLE=1
PLANS=$(get_conf plans)
[ -z "$PLANS" ] && PLANS="A B C D"
HEX=$(printf '%04X' "$PORT" 2>/dev/null)
[ -z "$HEX" ] && HEX=$(printf '%04x' "$PORT" | tr 'a-f' 'A-F')
log "cfg=$CFG port=$PORT enable=$ENABLE plans=$PLANS"

if [ "$ENABLE" != "1" ]; then
  log "disabled by config, exit"
  exit 0
fi

listening() {
  grep -ih ":$HEX " /proc/net/tcp /proc/net/tcp6 2>/dev/null | grep -q " 0A "
}
restart_adbd() { stop adbd; sleep 1; start adbd; }
verify() {
  j=0
  while [ $j -lt 10 ]; do
    listening && return 0
    sleep 1; j=$((j+1))
  done
  return 1
}
planA() {
  log "planA: service.adb.tcp.port"
  setprop service.adb.tcp.port $PORT
  restart_adbd
  verify
}
planB() {
  log "planB: persist.adb.tcp.port"
  setprop persist.adb.tcp.port $PORT
  setprop service.adb.tcp.port $PORT
  restart_adbd
  verify
}
planC() {
  log "planC: enable adb + kill adbd"
  settings put global adb_enabled 1 2>/dev/null
  setprop service.adb.tcp.port $PORT
  setprop persist.adb.tcp.port $PORT
  kill $(pidof adbd) 2>/dev/null
  sleep 2
  listening || restart_adbd
  verify
}
planD() {
  log "planD: write /oem/app/fyt.prop (next boot)"
  mount -o remount,rw /oem 2>/dev/null
  if [ -w /oem/app/fyt.prop ]; then
    grep -q "service.adb.tcp.port=$PORT" /oem/app/fyt.prop || echo "service.adb.tcp.port=$PORT" >> /oem/app/fyt.prop
    mount -o remount,ro /oem 2>/dev/null
    log "planD: fyt.prop written, effective after reboot"
    restart_adbd
    verify && return 0
    echo D > $MODE
    return 1
  fi
  log "planD: /oem not writable, skipped"
  return 1
}
run_plan() {
  case "$1" in
    A) planA ;;
    B) planB ;;
    C) planC ;;
    D) planD ;;
    *) return 1 ;;
  esac
}

OK=""
LAST=$(cat $MODE 2>/dev/null | tr -d '\r ')
for P in $LAST $PLANS; do
  [ -z "$P" ] && continue
  if run_plan $P; then
    OK=$P
    echo $P > $MODE
    log "SUCCESS via plan$P, adbd=$(getprop init.svc.adbd)"
    break
  fi
  log "plan$P failed (no LISTEN on $PORT)"
done
[ -z "$OK" ] && log "ALL PLANS FAILED, check log above"

sleep 15
if ! listening && [ -n "$OK" ]; then
  log "port lost after 15s, re-apply plan$OK"
  run_plan $OK && log "re-apply OK" || log "re-apply FAILED"
fi
log "service.sh done ok=$OK listen=$(listening && echo yes || echo no)"
