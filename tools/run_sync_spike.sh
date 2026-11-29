#!/usr/bin/env bash
# Runs the netcode sync spike: a headless host and client on this machine,
# talking through a latency proxy, then compares their logs.
#
#   tools/run_sync_spike.sh [latency_ms] [loss] [seconds]
#
# GODOT defaults to `godot` on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LATENCY="${1:-50}"
LOSS="${2:-0}"
SECONDS_TO_RUN="${3:-12}"
OUT="${OUT_DIR:-$(mktemp -d)}"
ARGS=(--latency="$LATENCY" --loss="$LOSS" --seconds="$SECONDS_TO_RUN")

"$GODOT" --headless res://src/net/sync_spike.tscn -- --host "${ARGS[@]}" --out="$OUT/host.json" > "$OUT/host.log" 2>&1 &
HOST_PID=$!
sleep 1
"$GODOT" --headless res://src/net/sync_spike.tscn -- --join "${ARGS[@]}" --out="$OUT/client.json" > "$OUT/client.log" 2>&1
wait "$HOST_PID"
python3 tools/analyze_sync_spike.py "$OUT/host.json" "$OUT/client.json"
