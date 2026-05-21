import os
import time
import sys

pipe_path = os.environ.get("POWERMONITOR_PIPE", "/tmp/powermonitor_pipe")

# If the pipe does not exist, create it
if not os.path.exists(pipe_path):
    os.mkfifo(pipe_path)

print(f"Opening named pipe {pipe_path} for writing...", flush=True)

# Opening the pipe for writing blocks until the reader (PowerMonitor app) opens it
with open(pipe_path, "w") as pipe:
    print("Reader connected! Starting telemetry stream...", flush=True)
    
    samples = [
        """*** Sampled system activity ***
CPU Power: 450 mW
GPU Power: 120 mW
ANE Power: 100 mW
Combined Power (CPU+GPU+ANE): 670 mW
""",
        """*** Sampled system activity ***
CPU Power: 300 mW
GPU Power: 150 mW
ANE Power: 500 mW
Combined Power (CPU+GPU+ANE): 950 mW
""",
        """*** Sampled system activity ***
CPU Power: 400 mW
GPU Power: 120 mW
ANE Power: 500 mW
Combined Power (CPU+GPU+ANE): 1020 mW
"""
    ]
    
    # Loop continuously writing samples every 1 second
    index = 0
    try:
        while True:
            sample = samples[index % len(samples)]
            pipe.write(sample)
            pipe.flush()
            print(f"Wrote sample {index+1}:\n{sample}", flush=True)
            index += 1
            time.sleep(1.0)
    except KeyboardInterrupt:
        print("Exiting stream.", flush=True)
    except BrokenPipeError:
        print("Reader disconnected. Exiting.", flush=True)
