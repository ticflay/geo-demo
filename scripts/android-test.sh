#!/bin/bash
set -uo pipefail

APP_ID=com.geodemo
APK="$1"
OUT="$2"
FOREGROUND_SECONDS="${FOREGROUND_SECONDS:-45}"
BACKGROUND_SECONDS="${BACKGROUND_SECONDS:-180}"
CLOSED_SECONDS="${CLOSED_SECONDS:-300}"
WARMUP_SECONDS="${WARMUP_SECONDS:-150}"

mkdir -p "$OUT"

mark() {
  echo "$(adb shell date +%s | tr -d '\r') $1" | tee -a "$OUT/etapas.txt"
}

screenshot() {
  adb exec-out screencap -p > "$OUT/$1.png"
}

show_state() {
  echo "  processo: $(adb shell pidof $APP_ID || echo nenhum)"
  echo "  servicos em primeiro plano: $(adb shell dumpsys activity services $APP_ID | grep -c 'isForeground=true')"
}

find_center() {
  adb exec-out uiautomator dump /dev/tty 2>/dev/null | grep -oE "<node[^>]*$1[^>]*>" | head -1 \
    | grep -oE 'bounds="[^"]+"' | grep -oE '[0-9]+' | paste -sd' ' - \
    | awk 'NF==4 {print int(($1+$3)/2), int(($2+$4)/2)}'
}

simulate_route() {
  local step=0
  while true; do
    adb emu geo fix \
      "$(awk -v i=$step 'BEGIN{printf "%.5f", -46.63331+i*0.0005}')" \
      "$(awk -v i=$step 'BEGIN{printf "%.5f", -23.55052+i*0.0005}')" > /dev/null 2>&1
    step=$((step + 1))
    sleep 3
  done
}

echo "aguardando o emulador estabilizar"
sleep "$WARMUP_SECONDS"

adb install -r "$APK"
for permission in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS ACTIVITY_RECOGNITION; do
  adb shell pm grant $APP_ID "android.permission.$permission"
done
adb shell dumpsys package $APP_ID | grep -E "ACCESS_(FINE|COARSE|BACKGROUND)_LOCATION: granted" | sort -u

simulate_route &
ROUTE_PID=$!
trap 'kill $ROUTE_PID 2>/dev/null' EXIT

adb logcat -c
adb shell am start -W -n $APP_ID/.MainActivity
BUTTON=""
for attempt in $(seq 1 20); do
  BUTTON=$(find_center toggle-tracking)
  [ -n "$BUTTON" ] && break
  sleep 3
done
echo "botao: $BUTTON"
[ -z "$BUTTON" ] && { screenshot erro; adb logcat -d > "$OUT/logcat.txt"; exit 1; }
adb shell input tap $BUTTON

mark aberto
sleep "$FOREGROUND_SECONDS"
screenshot 1-aberto
show_state

mark minimizado
adb shell input keyevent KEYCODE_HOME
sleep "$BACKGROUND_SECONDS"
show_state

adb shell input keyevent KEYCODE_APP_SWITCH
sleep 3
screenshot 2-recentes
SIZE=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
WIDTH=${SIZE%x*}
HEIGHT=${SIZE#*x}
adb shell input swipe $((WIDTH / 2)) $((HEIGHT / 2)) $((WIDTH / 2)) 20 200
sleep 2
screenshot 3-fechado
mark fechado
echo "  telas do app abertas: $(adb shell dumpsys activity activities | grep -c "Hist.*$APP_ID")"
adb shell input keyevent KEYCODE_HOME
sleep "$CLOSED_SECONDS"
show_state

mark reaberto
adb shell am start -W -n $APP_ID/.MainActivity
sleep 10
screenshot 4-reaberto
mark fim

adb logcat -d > "$OUT/logcat.txt"
if grep -q "WATCHDOG KILLING SYSTEM PROCESS" "$OUT/logcat.txt"; then
  echo "O sistema do emulador reiniciou durante o teste, rodada invalida"
  exit 1
fi
grep -oE "\[geo-demo\] .*" "$OUT/logcat.txt" | tail -2
adb exec-out run-as $APP_ID tar c databases > "$OUT/databases.tar"
tar xf "$OUT/databases.tar" -C "$OUT" && ls -la "$OUT/databases"
