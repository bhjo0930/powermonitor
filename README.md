# 🌌 macOS PowerSphere

A professional, zero-simulation Menu Bar utility for real-time Apple Silicon (M-series) SoC hardware power telemetry. Designed with maximum stability, low overhead, and a sleek modern layout.

---

## ✨ Features

- **🔋 Real Hardware Telemetry**: Tracks live Apple Silicon SoC CPU Core, GPU Core, and Neural Engine (ANE) power draw in milliwatts (mW) directly from hardware sensors.
- **⚡ Zero-Simulation Mode**: Absolutely no mock data or artificial timers. Enforces secure low-level sensor access from startup.
- **🔌 Wall Power Integration**: Uses an engineered dynamic power supply unit (PSU) efficiency scaling curve to estimate total wall-plug energy consumption.
- **💎 Dynamic Statistics**:
  - **SoC Energy** (Cumulative Wh)
  - **Wall Energy** (Cumulative Wh)
  - **Session Session Duration**
  - **Utility Costs** (Supports active live conversions for `₩ KRW`, `$ USD`, `€ EUR`, and `¥ JPY`)
  - **Grid Carbon Footprint Offset** (CO₂ emission values based on standard grid averages)
- **⚡ 3ms Warm Startup**: Auto-detects running background sensor pipe on launch, bypassing credentials prompting in under **3 milliseconds**!
- **🧼 Zero Zombie Daemons**: Automatically cleans up all helper processes via POSIX `SIGPIPE` signals immediately when the menu app is quit.

---

## 🛠 Architecture & Privilege Elevation Flow

Unlike standard unprivileged macOS widgets, access to Apple Silicon hardware sensors requires `root` privileges via the system's `powermetrics` framework. PowerSphere resolves this cleanly without security compromises:

```mermaid
flowchart TD
    Start([1. App Launch]) --> RootCheck{2. Running as Root?}
    
    RootCheck -- Yes --> DirectSpawn[3. Direct powermetrics launch] --> ActiveStreaming
    RootCheck -- No --> PipeCheck[4. Check for active named pipe]
    
    PipeCheck --> PipeOpen[5. Asynchronously open pipe O_RDONLY]
    PipeOpen -- Writer active within 1.0s --> AutoConnect[6. Instant Auto-Reconnect] --> ActiveStreaming[7. Stream hardware telemetry]
    PipeOpen -- Timeout or no active writer --> AuthPrompt[8. Secure macOS admin prompt]
    
    AuthPrompt --> AlertChoose{9. User Choice}
    AlertChoose -- Cancel / Decline --> Terminate([10. Quit Application])
    AlertChoose -- Authorize --> PasswordPrompt[11. Enter password in secure macOS prompt]
    
    PasswordPrompt -- Success --> SpawnRoot[12. Spawn background root powermetrics] --> UnblockPipe[13. Unblocks O_RDONLY thread] --> ActiveStreaming
    PasswordPrompt -- Cancel / Fail --> Terminate
```

---

## 🚀 Getting Started

### Installation
1. Go to **Releases** and download the latest `PowerMonitor.dmg` installer package.
2. Double-click the DMG and drag **PowerMonitor.app** to your **Applications** folder.
3. Open **PowerMonitor.app** from Applications.
4. When prompted, click **Authorize** and type your macOS password in the secure system prompt to activate low-level hardware sensors.

### Usage
- The live total wall-power draw and cumulative energy (Wh) are shown in your Menu Bar at all times.
- Click the Menu Bar icon to show the dropdown panel containing the dynamic breakdown, telemetry peaks, utility preferences, and data reset buttons.

---

## 🏗 Developer Guide & Building from Source

### Prerequisites
- A macOS machine running on an **Apple Silicon (M1/M2/M3/M4/etc.) M-series chip**.
- Xcode Command Line Tools installed (`xcode-select --install`).

### Build Instructions
The project contains an automated compile and packaging script:
```bash
# Clone the repository
git clone https://github.com/bhjo0930/powermonitor.git
cd powermonitor

# Compile, build the bundle, and package into a DMG
./build_app.sh
```
This builds and stores `PowerMonitor.app` and `PowerMonitor.dmg` directly in the project root directory.

---

## 📄 License
This project is open-source under the MIT License.
