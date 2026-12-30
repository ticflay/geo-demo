#!/bin/bash
set -uo pipefail

APP_ID=com.geodemo
APP_PATH="$1"
OUT="$2"
FOREGROUND_SECONDS="${FOREGROUND_SECONDS:-60}"
BACKGROUND_SECONDS="${BACKGROUND_SECONDS:-300}"
CLOSED_SECONDS="${CLOSED_SECONDS:-180}"
IOS_MAJOR="${IOS_MAJOR:-26}"
ROUTE_STEP_SECONDS="${ROUTE_STEP_SECONDS:-2}"
SAMPLE_SECONDS="${SAMPLE_SECONDS:-600}"
UNTIL="${UNTIL:-}"

mkdir -p "$OUT"

DEVICE=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
devices = json.load(sys.stdin)['devices']
phones = [d for runtime in sorted(devices) if 'iOS-$IOS_MAJOR-' in runtime for d in devices[runtime] if d['name'].startswith('iPhone')]
print(phones[-1]['udid'])
")

echo "simulador: $(xcrun simctl list devices | grep "$DEVICE")"
xcrun simctl list runtimes | grep iOS

mark() {
  echo "$(date -u +%s) $1" | tee -a "$OUT/etapas.txt"
}

screenshot() {
  xcrun simctl io "$DEVICE" screenshot "$OUT/$1.png"
}

simulate_route() {
  local step=0
  while true; do
    xcrun simctl location "$DEVICE" set \
      "$(awk -v i=$step 'BEGIN{printf "%.5f,%.5f", 2.82350+i*0.0005, -60.67580+i*0.0005}')"
    step=$((step + 1))
    sleep "$ROUTE_STEP_SECONDS"
  done
}

find_app_pid() {
  xcrun simctl spawn "$DEVICE" launchctl list | grep "$APP_ID" | grep -oE "^[0-9]+" | head -1
}

sample_state() {
  local pid
  pid=$(find_app_pid)
  echo "$(date -u +%s) processo=${pid:-nenhum}" | tee -a "$OUT/estado.txt"
}

wait_sampling() {
  local remaining=$1 pause
  sample_state
  while [ "$remaining" -gt 0 ]; do
    pause=$((remaining < SAMPLE_SECONDS ? remaining : SAMPLE_SECONDS))
    sleep "$pause"
    remaining=$((remaining - pause))
    sample_state
    copy_data
  done
}

cap_to_deadline() {
  local available
  [ -z "$UNTIL" ] && { echo "$1"; return; }
  available=$((UNTIL - $(date -u +%s) - $2))
  [ "$available" -lt 60 ] && available=60
  echo $(($1 < available ? $1 : available))
}

record() {
  xcrun simctl io "$DEVICE" recordVideo --codec h264 --force "$OUT/$1.mp4" &
  RECORD_PID=$!
  sleep 3
}

stop_recording() {
  kill -INT "$RECORD_PID"
  wait "$RECORD_PID"
}

copy_data() {
  local container
  container=$(xcrun simctl get_app_container "$DEVICE" "$APP_ID" data)
  rm -rf "$OUT/dados"
  mkdir -p "$OUT/dados"
  cp -R "$container/Library/Application Support" "$container/Documents" "$container/Library/Preferences" "$OUT/dados/" 2>/dev/null
}

xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" "$APP_PATH"
xcrun simctl privacy "$DEVICE" grant location-always "$APP_ID"
xcrun simctl privacy "$DEVICE" grant motion "$APP_ID"

simulate_route &
ROUTE_PID=$!
python3 "$(dirname "$0")/servidor.py" "$OUT/servidor.jsonl" &
SERVER_PID=$!
xcrun simctl spawn "$DEVICE" log stream --style compact --level info \
  --predicate 'process == "GeoDemo" OR eventMessage CONTAINS "com.geodemo"' > "$OUT/eventos.txt" 2>&1 &
LOG_PID=$!
trap 'kill $ROUTE_PID $SERVER_PID $LOG_PID 2>/dev/null' EXIT

record video-1-aberto-e-minimizado
mark aberto
xcrun simctl launch "$DEVICE" "$APP_ID" -autostart 1
sleep "$FOREGROUND_SECONDS"
screenshot 1-aberto

mark minimizado
xcrun simctl launch "$DEVICE" com.apple.Preferences
sleep 10
screenshot 2-minimizado
stop_recording
wait_sampling "$(cap_to_deadline "$BACKGROUND_SECONDS" 900)"

record video-2-reaberto-e-encerrado
mark reaberto
xcrun simctl launch "$DEVICE" "$APP_ID"
sleep 15
screenshot 3-depois-de-minimizado

mark encerrado
xcrun simctl terminate "$DEVICE" "$APP_ID"
sleep 5
screenshot 4-encerrado
stop_recording
wait_sampling "$(cap_to_deadline "$CLOSED_SECONDS" 180)"
if [ -n "$(find_app_pid)" ]; then
  mark voltou-sozinho
else
  mark nao-voltou
fi

record video-3-depois-de-encerrado
mark reaberto-depois-de-encerrado
xcrun simctl launch "$DEVICE" "$APP_ID"
sleep 15
screenshot 5-depois-de-encerrado
mark fim
stop_recording

copy_data
cp "$HOME"/Library/Logs/DiagnosticReports/GeoDemo* "$OUT/" 2>/dev/null
xcrun simctl shutdown "$DEVICE"
