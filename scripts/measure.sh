#!/usr/bin/env bash
# Cold-starts the repro app in a mode, lets it reload itself N times in one process, and records
# memory after each reload.
#
#   scripts/measure.sh ios     <none|reanimated|css> [reloads] [label]
#   scripts/measure.sh android <none|reanimated|css> [reloads] [label]
#
# Needs a Release build of this app installed. Writes results/<platform>-<label>.csv
# (label defaults to the mode). iOS also keeps each `heap` output in results/heap/<label>/
# and counts the classes listed in scripts/count-heap.sh.
# Env: IOS_UDID (default: the booted simulator), ANDROID_SERIAL (adb device),
#      DELAY_MS (time between reloads, default 25000), SETTLE_SECONDS (wait after a reload
#      before measuring, default 6), CYCLE_TIMEOUT (seconds to wait for a reload, default 90).
set -euo pipefail

PLATFORM=${1:?usage: measure.sh ios|android <none|reanimated|css> [reloads] [label]}
MODE=${2:?usage: measure.sh ios|android <none|reanimated|css> [reloads] [label]}
RELOADS=${3:-8}
LABEL=${4:-$MODE}
APP_ID=com.example.reanimatedreload
DELAY_MS=${DELAY_MS:-25000}
SETTLE_SECONDS=${SETTLE_SECONDS:-6}
CYCLE_TIMEOUT=${CYCLE_TIMEOUT:-90}

ROOT=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$ROOT/results"
OUT="$ROOT/results/$PLATFORM-$LABEL.csv"

wait_until() {
  local deadline=$((SECONDS + CYCLE_TIMEOUT))
  until "$@"; do
    if ((SECONDS >= deadline)); then
      echo "Timed out after ${CYCLE_TIMEOUT}s waiting for: $*" >&2
      exit 3
    fi
    sleep 1
  done
}

# ---------------------------------------------------------------- iOS

ios_data() {
  xcrun simctl get_app_container "$IOS_UDID" "$APP_ID" data
}

ios_reached() {
  grep -q "\"cycle\":$1,.*\"pendingReload\":false" "$(ios_data)/Documents/repro-state.json" 2>/dev/null
}

ios_measure() {
  local cycle=$1 pid=$2 dump footprint
  dump="$ROOT/results/heap/$LABEL/cycle-$cycle.txt"
  mkdir -p "$(dirname "$dump")"
  heap "$pid" >"$dump" 2>/dev/null || true
  footprint=$(awk '/^Physical footprint: / { v = $3; sub(/M$/, "", v); print v; exit }' "$dump")
  echo "$cycle,$pid,$footprint,$("$ROOT/scripts/count-heap.sh" "$dump")"
}

run_ios() {
  IOS_UDID=${IOS_UDID:-$(xcrun simctl list devices booted | sed -n 's/.*(\([0-9A-F-]\{36\}\)) (Booted).*/\1/p' | head -1)}
  [[ -n "$IOS_UDID" ]] || { echo "No booted simulator; set IOS_UDID" >&2; exit 1; }
  local pid
  echo "cycle,pid,phys_footprint_mb,$("$ROOT/scripts/count-heap.sh" --header)" >"$OUT"
  rm -rf "$ROOT/results/heap/$LABEL"

  xcrun simctl terminate "$IOS_UDID" "$APP_ID" 2>/dev/null || true
  mkdir -p "$(ios_data)/Documents"
  printf '{"mode":"%s","restarts":%s,"delayMs":%s}' "$MODE" "$RELOADS" "$DELAY_MS" \
    >"$(ios_data)/Documents/repro-config.json"
  rm -f "$(ios_data)/Documents/repro-state.json"
  pid=$(xcrun simctl launch "$IOS_UDID" "$APP_ID" | awk '{ print $NF }')
  for ((cycle = 0; cycle <= RELOADS; cycle++)); do
    wait_until ios_reached "$cycle"
    sleep "$SETTLE_SECONDS"
    ios_measure "$cycle" "$pid" | tee -a "$OUT"
  done
  xcrun simctl terminate "$IOS_UDID" "$APP_ID" 2>/dev/null || true
}

# ---------------------------------------------------------------- Android
adb_() { adb ${ANDROID_SERIAL:+-s "$ANDROID_SERIAL"} "$@"; }

android_log_has() {
  adb_ logcat -d -s ReactNativeJS:V | grep -Eq "$1"
}

android_measure() {
  local cycle=$1 pid mem alloc pss
  pid=$(adb_ shell pidof "$APP_ID" | tr -d '\r')
  mem=$(adb_ shell dumpsys meminfo "$pid" | tr -d '\r')
  # Native Heap row of the main table: Heap Alloc is the second-to-last column (KB).
  alloc=$(awk '/^ *Native Heap +[0-9]/ { print $(NF-1); exit }' <<<"$mem")
  pss=$(awk '/TOTAL PSS:/ { print $3; exit } /^ *TOTAL +[0-9]/ { print $2; exit }' <<<"$mem")
  printf '%s,%s,%s,%s\n' "$cycle" "$pid" "$alloc" "$pss"
}

run_android() {
  echo "cycle,pid,native_heap_alloc_kb,total_pss_kb" >"$OUT"
  local link="reanimatedreload://config?mode=$MODE&restarts=$RELOADS&delayMs=$DELAY_MS" first_pid pid
  # Write the config from a running instance, then cold-start with it.
  adb_ shell am force-stop "$APP_ID"
  adb_ logcat -c
  adb_ shell am start -n "$APP_ID/.MainActivity" >/dev/null
  wait_until android_log_has "\[repro\] cycle 0[[:space:]]*$"
  adb_ shell am start -a android.intent.action.VIEW -d "'$link'" "$APP_ID" >/dev/null
  wait_until android_log_has "\[repro\] next cold start: .*\"mode\":\"$MODE\""
  adb_ shell am force-stop "$APP_ID"
  adb_ logcat -c
  adb_ shell am start -n "$APP_ID/.MainActivity" >/dev/null
  wait_until android_log_has "\[repro\] mode $MODE[[:space:]]*$"
  first_pid=$(adb_ shell pidof "$APP_ID" | tr -d '\r')
  for ((cycle = 0; cycle <= RELOADS; cycle++)); do
    wait_until android_log_has "\[repro\] cycle $cycle[[:space:]]*$"
    sleep "$SETTLE_SECONDS"
    pid=$(adb_ shell pidof "$APP_ID" | tr -d '\r')
    [[ "$pid" == "$first_pid" ]] || { echo "The process restarted (pid $first_pid -> $pid)" >&2; exit 4; }
    android_measure "$cycle" | tee -a "$OUT"
  done
  adb_ shell am force-stop "$APP_ID"
}

case "$PLATFORM" in
  ios) run_ios ;;
  android) run_android ;;
  *) echo "usage: measure.sh ios|android <none|reanimated|css> [reloads] [label]" >&2; exit 1 ;;
esac

echo "Saved $OUT"
