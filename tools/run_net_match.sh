#!/usr/bin/env bash
# Multi-instance network test: a headless host and N clients play an online
# match (3v3, bots fill the empty slots, a bot drives every player), each
# client joining through the lag simulator. Then compares what everyone saw.
#
#   tools/run_net_match.sh [clients=2] [latency_ms=50] [loss=0.02] [seconds=30]
#
# GODOT defaults to `godot` on PATH; PORT to 24680; TEAM_SIZE to 3; OUT_DIR to a
# temp dir.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
CLIENTS="${1:-2}"
LATENCY="${2:-50}"
LOSS="${3:-0.02}"
SECS="${4:-30}"
PORT="${PORT:-24680}"
OUT="${OUT_DIR:-$(mktemp -d)}"
LIMIT=$((SECS + 30))

timeout "$LIMIT" "$GODOT" --headless -- --host="$PORT" --name=Host --team-size="${TEAM_SIZE:-3}" \
	--autostart=$((CLIENTS + 1)) --autoplay --log="$OUT/host.json" --quit-after="$SECS" > "$OUT/host.log" 2>&1 &
PIDS=($!)
sleep 1
for i in $(seq 1 "$CLIENTS"); do
	timeout "$LIMIT" "$GODOT" --headless -- --join="127.0.0.1:$PORT" --name="Client$i" \
		--latency="$LATENCY" --loss="$LOSS" --autoplay --log="$OUT/client$i.json" --quit-after="$SECS" \
		> "$OUT/client$i.log" 2>&1 &
	PIDS+=($!)
done
for pid in "${PIDS[@]}"; do wait "$pid"; done
echo "logs in $OUT"
python3 tools/analyze_net_match.py "$OUT"/host.json "$OUT"/client*.json
