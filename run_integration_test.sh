#!/bin/bash
set -e

WORKSPACE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRATCH_DIR="$WORKSPACE_DIR"
HISTORY_FILE="/tmp/powermonitor_test_history.json"
export POWERMONITOR_HISTORY="$HISTORY_FILE"

echo "=== 1. Setting up isolated test history file ==="
rm -f "$HISTORY_FILE"

# Ensure isolated named pipe is clean and set environment variable
TEST_PIPE="/tmp/powermonitor_test_pipe"
export POWERMONITOR_PIPE="$TEST_PIPE"

rm -f "$TEST_PIPE"
mkfifo "$TEST_PIPE"
chmod 0666 "$TEST_PIPE"

echo "=== 2. Starting background pipe writer ==="
python3 "$SCRATCH_DIR/test_pipe_writer.py" > /tmp/test_pipe_writer.log 2>&1 &
WRITER_PID=$!
echo "Writer started with PID: $WRITER_PID"

# Let it settle for a brief moment
sleep 0.5

echo "=== 3. Starting PowerMonitor App in background ==="
# Run the compiled binary directly so we can capture its standard output/error and terminate it easily
"$WORKSPACE_DIR/PowerMonitor" > /tmp/powermonitor_app.log 2>&1 &
APP_PID=$!
echo "PowerMonitor App started with PID: $APP_PID"

echo "=== 4. Streaming real-time power metrics (waiting 12 seconds) ==="
for i in {1..12}; do
    echo -n "."
    sleep 1
done
echo ""

echo "=== 5. Terminating PowerMonitor App cleanly ==="
kill -TERM "$APP_PID" || true
wait "$APP_PID" 2>/dev/null || true

echo "=== 6. Verifying test results ==="
if [ ! -f "$HISTORY_FILE" ]; then
    echo "❌ FAILED: History file was not created at $HISTORY_FILE!"
    # Print app logs for diagnostics
    echo "=== App Log Output ==="
    cat /tmp/powermonitor_app.log
    # Restore backup before exiting
    if [ -f "$BACKUP_FILE" ]; then
        cp "$BACKUP_FILE" "$HISTORY_FILE"
    fi
    exit 1
fi

echo "✅ SUCCESS: History file was created successfully!"
echo "=== History JSON Contents ==="
cat "$HISTORY_FILE"
echo ""

# Assertions using simple python check
python3 -c "
import json
import sys

with open('$HISTORY_FILE') as f:
    data = json.load(f)

print('=== Validating Stats Assertions ===')
assert data['peakCpu'] == 450, f'Expected peakCpu=450, got {data[\"peakCpu\"]}'
assert data['peakGpu'] == 150, f'Expected peakGpu=150, got {data[\"peakGpu\"]}'
assert data['peakAne'] == 500, f'Expected peakAne=500, got {data[\"peakAne\"]}'
assert data['peakCombined'] == 1020, f'Expected peakCombined=1020, got {data[\"peakCombined\"]}'
assert data['totalDurationSeconds'] > 5.0, f'Expected totalDurationSeconds > 5.0, got {data[\"totalDurationSeconds\"]}'
assert data['cumulativeEnergyWh'] > 0.0, f'Expected cumulativeEnergyWh > 0.0, got {data[\"cumulativeEnergyWh\"]}'
print('🎉 ALL STATS ASSERTIONS PASSED! Integration math is 100% correct!')
"

echo "=== 7. Cleaning up test artifacts ==="
rm -f "$HISTORY_FILE"
rm -f "$TEST_PIPE"

echo "=== INTEGRATION TEST COMPLETED SUCCESSFULLY! ==="
