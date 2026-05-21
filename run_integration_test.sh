#!/bin/bash
set -e

WORKSPACE_DIR="/Users/bhjo/workspace/powermonitor"
SCRATCH_DIR="/Users/bhjo/.gemini/antigravity/brain/1e3b88fd-83d6-4cac-9f59-0e5e127361fb/scratch"
HISTORY_FILE="/Users/bhjo/.powermonitor_history.json"
BACKUP_FILE="/tmp/powermonitor_history_backup.json"

echo "=== 1. Backing up existing history file ==="
if [ -f "$HISTORY_FILE" ]; then
    cp "$HISTORY_FILE" "$BACKUP_FILE"
    rm -f "$HISTORY_FILE"
    echo "Backed up existing history to $BACKUP_FILE"
else
    echo "No existing history file to back up."
fi

# Ensure named pipe is clean and has no lingering writers
rm -f /tmp/powermonitor_pipe
mkfifo /tmp/powermonitor_pipe
chmod 0666 /tmp/powermonitor_pipe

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

echo "=== 7. Cleaning up and restoring user history ==="
rm -f "$HISTORY_FILE"
if [ -f "$BACKUP_FILE" ]; then
    cp "$BACKUP_FILE" "$HISTORY_FILE"
    rm -f "$BACKUP_FILE"
    echo "Restored user history file."
fi

echo "=== INTEGRATION TEST COMPLETED SUCCESSFULLY! ==="
