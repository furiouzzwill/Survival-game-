#!/usr/bin/env bash
# Multiplayer smoke test: a headless dedicated server + two bot clients that walk,
# fight and use items near a town. Fails on any script error or if a bot never finishes.
#   bash tests/smoke_test.sh [seconds]
set -u
SECS="${1:-30}"
PORT=24790
LOG=$(mktemp -d)
GODOT="${GODOT:-godot}"

timeout $((SECS + 40)) "$GODOT" --headless --path . -- --server --port=$PORT --spawn=town > "$LOG/server.log" 2>&1 &
sleep 5
timeout $((SECS + 30)) "$GODOT" --headless --path . -- --join=127.0.0.1 --port=$PORT --name=BotA --autotest=$SECS > "$LOG/a.log" 2>&1 &
A=$!
timeout $((SECS + 30)) "$GODOT" --headless --path . -- --join=127.0.0.1 --port=$PORT --name=BotB --autotest=$((SECS - 2)) > "$LOG/b.log" 2>&1
wait $A
sleep 2
pkill -f -- "--port=$PORT" 2>/dev/null

status=0
for f in server a b; do
  if grep -E "SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Nonexistent function" "$LOG/$f.log"; then
    echo "!! errors in $f.log"; status=1
  fi
done
for f in a b; do
  grep -q "\[Autotest\] done" "$LOG/$f.log" || { echo "!! bot $f did not finish"; status=1; }
done
echo "--- server"; grep -E "^\[" "$LOG/server.log"
echo "--- bots";   grep -h -E "^\[Autotest\] done" "$LOG/a.log" "$LOG/b.log"
[ $status -eq 0 ] && echo "SMOKE TEST PASSED" || echo "SMOKE TEST FAILED (logs in $LOG)"
exit $status
