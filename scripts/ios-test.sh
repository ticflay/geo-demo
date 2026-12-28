#!/bin/bash
set -uo pipefail

APP_ID=com.geodemo
APP_PATH="$1"
OUT="$2"
FOREGROUND_SECONDS="${FOREGROUND_SECONDS:-60}"
BACKGROUND_SECONDS="${BACKGROUND_SECONDS:-300}"
CLOSED_SECONDS="${CLOSED_SECONDS:-180}"
IOS_MAJOR="${IOS_MAJOR:-26}"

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
    sleep 2
  done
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
trap 'kill $ROUTE_PID 2>/dev/null' EXIT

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
sleep "$BACKGROUND_SECONDS"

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
sleep "$CLOSED_SECONDS"
if xcrun simctl spawn "$DEVICE" launchctl list | grep "$APP_ID" | grep -qE "^[0-9]+"; then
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
xcrun simctl shutdown "$DEVICE"
