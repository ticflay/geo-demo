#!/bin/bash
set -uo pipefail

APP_ID=com.geodemo
APK="$1"
OUT="$2"
FOREGROUND_SECONDS="${FOREGROUND_SECONDS:-45}"
BACKGROUND_SECONDS="${BACKGROUND_SECONDS:-180}"
CLOSED_SECONDS="${CLOSED_SECONDS:-300}"
WARMUP_SECONDS="${WARMUP_SECONDS:-150}"
SAMPLE_SECONDS="${SAMPLE_SECONDS:-600}"
UNTIL="${UNTIL:-}"
IS_SCREEN_OFF="${IS_SCREEN_OFF:-false}"
IS_DEEP_SLEEP="${IS_DEEP_SLEEP:-false}"
PERMISSION="${PERMISSION:-durante-o-uso}"
KILL_SECONDS="${KILL_SECONDS:-0}"
IS_LONG_INTERVAL="${IS_LONG_INTERVAL:-false}"
REOPENED_SECONDS="${REOPENED_SECONDS:-8}"

mkdir -p "$OUT"

mark() {
  echo "$(adb shell date +%s | tr -d '\r') $1" | tee -a "$OUT/etapas.txt"
}

screenshot() {
  adb exec-out screencap -p > "$OUT/$1.png"
}

record() {
  adb shell screenrecord --size 540x1200 --bit-rate 2000000 --time-limit 170 "/sdcard/$1.mp4" &
  RECORD_PID=$!
  RECORD_NAME=$1
  sleep 2
}

stop_recording() {
  adb shell pkill -INT screenrecord
  wait "$RECORD_PID"
  sleep 2
  adb pull "/sdcard/$RECORD_NAME.mp4" "$OUT/$RECORD_NAME.mp4" > /dev/null
}

count_open_screens() {
  adb shell dumpsys activity activities | grep -c "Hist.*$APP_ID"
}

show_state() {
  echo "  processo: $(adb shell pidof $APP_ID || echo nenhum)"
  echo "  servicos em primeiro plano: $(adb shell dumpsys activity services $APP_ID | grep -c 'isForeground=true')"
  adb shell dumpsys activity services $APP_ID | grep -oE "ServiceRecord\{[^}]*\}" | sort -u | tee -a "$OUT/servicos.txt"
}

save_databases() {
  adb exec-out "run-as $APP_ID sh -c 'tar c \$(ls -d databases files/mmkv 2>/dev/null)'" > "$OUT/databases.parcial" 2>/dev/null
  tar tf "$OUT/databases.parcial" > /dev/null 2>&1 && mv "$OUT/databases.parcial" "$OUT/databases.tar"
  rm -f "$OUT/databases.parcial"
}

sample_state() {
  local pid services doze
  pid=$(adb shell pidof $APP_ID | tr -d '\r')
  services=$(adb shell dumpsys activity services $APP_ID | grep -c 'isForeground=true')
  doze=$(adb shell dumpsys deviceidle get deep | tr -d '\r')
  echo "$(adb shell date +%s | tr -d '\r') processo=${pid:-nenhum} servicos=$services economia=$doze" | tee -a "$OUT/estado.txt"
}

wait_sampling() {
  local remaining=$1 pause
  sample_state
  while [ "$remaining" -gt 0 ]; do
    pause=$((remaining < SAMPLE_SECONDS ? remaining : SAMPLE_SECONDS))
    sleep "$pause"
    remaining=$((remaining - pause))
    sample_state
    save_databases
  done
}

cap_to_deadline() {
  local available
  [ -z "$UNTIL" ] && { echo "$1"; return; }
  available=$((UNTIL - $(date +%s) - 180))
  [ "$available" -lt 60 ] && available=60
  echo $(($1 < available ? $1 : available))
}

turn_screen_off() {
  adb shell svc power stayon false
  adb shell dumpsys battery unplug
  adb shell dumpsys battery set level 80
  adb shell input keyevent KEYCODE_SLEEP
  sleep 3
  [ "$IS_DEEP_SLEEP" = "true" ] && adb shell dumpsys deviceidle force-idle deep
}

turn_screen_on() {
  [ "$IS_DEEP_SLEEP" = "true" ] && adb shell dumpsys deviceidle unforce
  adb shell dumpsys battery reset
  adb shell svc power stayon true
  adb shell input keyevent KEYCODE_WAKEUP
  adb shell wm dismiss-keyguard
  sleep 3
}

kill_app() {
  local pid
  pid=$(adb shell pidof $APP_ID | tr -d '\r')
  adb shell su 0 kill -9 "$pid"
  sleep 2
  if adb shell ps -p "$pid" | grep -q "$APP_ID"; then
    echo "  processo $pid continua vivo, etapa invalida" | tee "$OUT/derrubada.txt"
  else
    echo "  processo $pid derrubado" | tee "$OUT/derrubada.txt"
  fi
}

screenshot_notifications() {
  adb shell cmd statusbar expand-notifications
  sleep 4
  screenshot "$1"
  adb shell cmd statusbar collapse
  sleep 2
}

find_center() {
  adb exec-out uiautomator dump /dev/tty 2>/dev/null | grep -oE "<node[^>]*$1[^>]*>" | head -1 \
    | grep -oE 'bounds="[^"]+"' | grep -oE '[0-9]+' | paste -sd' ' - \
    | awk 'NF==4 {print int(($1+$3)/2), int(($2+$4)/2)}'
}

dismiss_system_dialog() {
  local close
  close=$(find_center aerr_close)
  [ -z "$close" ] && return
  echo "janela de erro do emulador fechada"
  adb shell input tap $close
  sleep 5
}

is_app_closed() {
  sleep 3
  [ "$(count_open_screens)" = "0" ]
}

drag_card_up() {
  local x=$((WIDTH / 2)) commands="" percent
  commands="input motionevent DOWN $x $((HEIGHT * 60 / 100));"
  for percent in 55 48 40 32 24 16 8 3; do
    commands="$commands input motionevent MOVE $x $((HEIGHT * percent / 100));"
  done
  adb shell "$commands input motionevent UP $x $((HEIGHT * 3 / 100))"
}

swipe_card_up() {
  adb shell input swipe $((WIDTH / 2)) $((HEIGHT * 6 / 10)) $((WIDTH / 2)) 0 "$1"
}

tap_clear_all() {
  local button
  for _ in 1 2 3; do
    button=$(find_center 'text="Clear all"')
    [ -n "$button" ] && { adb shell input tap $button; return; }
    adb shell input swipe $((WIDTH * 2 / 10)) $((HEIGHT / 2)) $((WIDTH * 9 / 10)) $((HEIGHT / 2)) 300
    sleep 2
  done
}

close_from_recents() {
  drag_card_up; is_app_closed && { echo "arrastando o cartao para cima"; return; }
  drag_card_up; is_app_closed && { echo "arrastando o cartao para cima"; return; }
  swipe_card_up 200; is_app_closed && { echo "deslizando o cartao para cima"; return; }
  swipe_card_up 600; is_app_closed && { echo "deslizando o cartao para cima"; return; }
  tap_clear_all; is_app_closed && { echo "botao Clear all da lista de recentes"; return; }
  echo "nao fechou"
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

adb shell settings put global hide_error_dialogs 1
adb shell svc power stayon true
echo "aguardando o emulador estabilizar"
sleep "$WARMUP_SECONDS"
dismiss_system_dialog

adb install -r "$APK"
for permission in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS ACTIVITY_RECOGNITION; do
  adb shell pm grant $APP_ID "android.permission.$permission"
done
[ "$PERMISSION" = "tempo-todo" ] && adb shell pm grant $APP_ID android.permission.ACCESS_BACKGROUND_LOCATION
adb shell dumpsys package $APP_ID | grep -E "ACCESS_(FINE|COARSE|BACKGROUND)_LOCATION: granted" | sort -u | tee "$OUT/permissoes.txt"

simulate_route &
ROUTE_PID=$!
python3 "$(dirname "$0")/servidor.py" "$OUT/servidor.jsonl" &
SERVER_PID=$!
trap 'kill $ROUTE_PID $SERVER_PID 2>/dev/null' EXIT

adb logcat -c
adb logcat -v time ActivityManager:I ReactNativeJS:I Watchdog:W lowmemorykiller:I AndroidRuntime:E '*:F' > "$OUT/eventos.txt" &
EVENTS_PID=$!
trap 'kill $ROUTE_PID $SERVER_PID $EVENTS_PID 2>/dev/null' EXIT
record video-1-aberto-e-minimizado
adb shell am start -W -n $APP_ID/.MainActivity
BUTTON=""
for attempt in $(seq 1 20); do
  BUTTON=$(find_center toggle-tracking)
  [ -n "$BUTTON" ] && break
  dismiss_system_dialog
  sleep 3
done
echo "botao: $BUTTON"
[ -z "$BUTTON" ] && { screenshot erro; adb logcat -d > "$OUT/logcat.txt"; exit 1; }
if [ "$PERMISSION" = "tempo-todo" ]; then
  adb shell input tap $(find_center toggle-always-permission)
  sleep 2
fi
if [ "$IS_LONG_INTERVAL" = "true" ]; then
  adb shell input tap $(find_center toggle-short-interval)
  sleep 2
fi
adb shell input tap $BUTTON

mark aberto
sleep "$FOREGROUND_SECONDS"
screenshot 1-aberto
show_state

mark minimizado
adb shell input keyevent KEYCODE_HOME
sleep 3
adb shell cmd statusbar expand-notifications
sleep 3
screenshot 2-minimizado-com-notificacao
adb shell cmd statusbar collapse
sleep 2
stop_recording
sleep "$BACKGROUND_SECONDS"
show_state

record video-2-fechando
adb shell input keyevent KEYCODE_APP_SWITCH
sleep 3
screenshot 3-lista-de-recentes
SIZE=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
WIDTH=${SIZE%x*}
HEIGHT=${SIZE#*x}
echo "  fechamento: $(close_from_recents)" | tee "$OUT/fechamento.txt"
screenshot 4-recentes-depois-de-fechar
echo "  telas do app abertas: $(count_open_screens)"
if [ "$(count_open_screens)" != "0" ]; then
  echo "O app nao foi fechado, rodada invalida"
  adb exec-out uiautomator dump /dev/tty > "$OUT/tela.xml" 2>/dev/null
  adb logcat -d > "$OUT/logcat.txt"
  exit 1
fi
mark fechado
adb shell input keyevent KEYCODE_HOME
sleep 3
stop_recording
[ "$IS_SCREEN_OFF" = "true" ] && turn_screen_off
wait_sampling "$(cap_to_deadline "$CLOSED_SECONDS")"
[ "$IS_SCREEN_OFF" = "true" ] && turn_screen_on
show_state

if [ "$KILL_SECONDS" -gt 0 ]; then
  screenshot_notifications 5a-antes-de-derrubar
  mark derrubado
  kill_app
  wait_sampling "$KILL_SECONDS"
  show_state
fi

record video-3-fechado-e-reaberto
screenshot_notifications 5-fechado-com-notificacao

mark reaberto
adb shell am start -W -n $APP_ID/.MainActivity
sleep "$REOPENED_SECONDS"
show_state
screenshot 6-reaberto-resumo
adb shell input swipe $((WIDTH / 2)) $((HEIGHT * 3 / 4)) $((WIDTH / 2)) $((HEIGHT / 4)) 600
sleep 3
screenshot 7-reaberto-posicoes
mark fim
stop_recording

adb logcat -d > "$OUT/logcat.txt"
save_databases
tar xf "$OUT/databases.tar" -C "$OUT" && tar tf "$OUT/databases.tar"
grep -oE "\[geo-demo\] .*" "$OUT/logcat.txt" | tail -2
if grep -q "WATCHDOG KILLING SYSTEM PROCESS" "$OUT/logcat.txt" "$OUT/eventos.txt"; then
  echo "O sistema do emulador reiniciou durante o teste, rodada invalida"
  exit 1
fi
