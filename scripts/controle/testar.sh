#!/bin/bash
set -uo pipefail

DEMO_APP="$1"
OUT="$2"
CONTROL_ID=com.geodemo.controle
DEMO_ID=com.geodemo
HERE=$(dirname "$0")
mkdir -p "$OUT" build/Controle.app

cp "$HERE/Info.plist" build/Controle.app/Info.plist
xcrun -sdk iphonesimulator swiftc -parse-as-library -target arm64-apple-ios16.0-simulator "$HERE/Controle.swift" -o build/Controle.app/Controle || exit 1
codesign -s - --force build/Controle.app

STEP=0
move_for() {
  local limit=$((SECONDS + $2))
  while [ $SECONDS -lt $limit ]; do
    xcrun simctl location "$1" set "$(awk -v i=$STEP 'BEGIN{printf "%.5f,%.5f", 2.82350+i*0.0005, -60.67580+i*0.0005}')" || echo "falha ao mover"
    STEP=$((STEP + 1))
    sleep 2
  done
}

test_device() {
  local runtime=$1 model=$2 device
  device=$(xcrun simctl create "teste-$runtime" "$model" "com.apple.CoreSimulator.SimRuntime.iOS-$runtime") || return
  xcrun simctl bootstatus "$device" -b > /dev/null
  xcrun simctl install "$device" build/Controle.app
  xcrun simctl install "$device" "$DEMO_APP"
  xcrun simctl privacy "$device" grant location-always $CONTROL_ID
  xcrun simctl privacy "$device" grant location-always $DEMO_ID
  xcrun simctl privacy "$device" grant motion $DEMO_ID

  for scenario in simples filtro "filtro significativas"; do
    xcrun simctl launch "$device" $CONTROL_ID $scenario > /dev/null
    move_for "$device" 40
    local file
    file="$(xcrun simctl get_app_container "$device" $CONTROL_ID data)/Documents/posicoes.txt"
    echo "iOS $runtime | $model | sem a lib, $scenario | $(grep -vc erro "$file") posicoes, $(grep -c erro "$file") erros" | tee -a "$OUT/resumo.txt"
    cp "$file" "$OUT/$runtime-${scenario// /-}.txt"
    xcrun simctl terminate "$device" $CONTROL_ID
  done

  xcrun simctl launch "$device" $DEMO_ID -autostart 1 > /dev/null
  move_for "$device" 60
  local database
  database=$(find "$(xcrun simctl get_app_container "$device" $DEMO_ID data)" -name ts_location_manager.sqlite | head -1)
  echo "iOS $runtime | $model | com a lib | $(sqlite3 "$database" 'select count(*) from locations') posicoes" | tee -a "$OUT/resumo.txt"
  xcrun simctl delete "$device"
}

test_device 18-5 "iPhone 16"
test_device 18-6 "iPhone 16"
test_device 26-2 "iPhone 16"
