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

copy_data() {
  local container
  container=$(xcrun simctl get_app_container "$DEVICE" "$APP_ID" data)
  rm -rf "$OUT/dados"
  mkdir -p "$OUT/dados"
  cp -R "$container/Library/Application Support" "$container/Documents" "$OUT/dados/" 2>/dev/null
}

xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" "$APP_PATH"
xcrun simctl privacy "$DEVICE" grant location-always "$APP_ID"
xcrun simctl privacy "$DEVICE" grant motion "$APP_ID"

xcrun simctl io "$DEVICE" recordVideo --codec h264 --force "$OUT/teste.mp4" &
VIDEO_PID=$!

xcrun simctl location "$DEVICE" start --speed=20 --interval=1 - <<'ROUTE' || { echo "A rota simulada nao iniciou"; exit 1; }
-23.55052,-46.63331
-23.52000,-46.60000
-23.48000,-46.55000
-23.44000,-46.50000
-23.38000,-46.42000
ROUTE

mark aberto
xcrun simctl launch "$DEVICE" "$APP_ID" -autostart 1
sleep "$FOREGROUND_SECONDS"
screenshot 1-aberto

mark minimizado
xcrun simctl launch "$DEVICE" com.apple.Preferences
sleep "$BACKGROUND_SECONDS"
screenshot 2-minimizado

mark reaberto
xcrun simctl launch "$DEVICE" "$APP_ID"
sleep 15
screenshot 3-depois-de-minimizado

mark encerrado
xcrun simctl terminate "$DEVICE" "$APP_ID"
sleep "$CLOSED_SECONDS"
if xcrun simctl spawn "$DEVICE" launchctl list | grep -q "$APP_ID"; then
  mark voltou-sozinho
else
  mark nao-voltou
fi

mark reaberto-depois-de-encerrado
xcrun simctl launch "$DEVICE" "$APP_ID"
sleep 15
screenshot 4-depois-de-encerrado
mark fim

copy_data
kill -INT "$VIDEO_PID"
wait "$VIDEO_PID"
xcrun simctl shutdown "$DEVICE"
