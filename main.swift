import Cocoa
import Foundation

// Struct to persist accumulated statistics
struct HistoryState: Codable {
    var cumulativeEnergyWh: Double = 0.0
    var cumulativeWallEnergyWh: Double? = 0.0
    var totalDurationSeconds: Double = 0.0
    var peakCpu: Int = 0
    var peakGpu: Int = 0
    var peakAne: Int = 0
    var peakCombined: Int = 0
    var peakWall: Int? = 0
}

class AppDelegate: NSObject, NSApplicationDelegate {
    // Menu Bar UI Elements
    var statusItem: NSStatusItem!
    var dropdownMenu: NSMenu!
    
    // Dynamic Dropdown Menu Items
    var titleItem: NSMenuItem!
    var cumulativeItem: NSMenuItem!
    var wallCumulativeItem: NSMenuItem!
    var durationItem: NSMenuItem!
    var costItem: NSMenuItem!
    var co2Item: NSMenuItem!
    
    var cpuItem: NSMenuItem!
    var gpuItem: NSMenuItem!
    var aneItem: NSMenuItem!
    var combinedItem: NSMenuItem!
    var wallItem: NSMenuItem!
    
    var modeItem: NSMenuItem!
    var currencyMenu: NSMenu!
    
    // State Telemetry
    var historyState = HistoryState()
    var activeCurrency = "KRW"
    var electricityRate = 120.0
    
    var cpuPower = 0
    var gpuPower = 0
    var anePower = 0
    var combinedPower = 0
    
    var currentCpu = 0
    var currentGpu = 0
    var currentAne = 0
    var currentCombined = 0
    
    var lastSampleTime: Date? = nil
    var hasConnected = false
    
    // Background Processes & Timers
    var powermetricsProcess: Process? = nil
    var powermetricsPipe: Pipe? = nil
    var activePipeHandle: FileHandle? = nil
    var parseBuffer = ""
    
    // Persist File Path
    var historyFilePath: URL {
        if let customPath = ProcessInfo.processInfo.environment["POWERMONITOR_HISTORY"], !customPath.isEmpty {
            return URL(fileURLWithPath: customPath)
        }
        if let sudoUser = ProcessInfo.processInfo.environment["SUDO_USER"], !sudoUser.isEmpty {
            return URL(fileURLWithPath: "/Users/\(sudoUser)").appendingPathComponent(".powermonitor_history.json")
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".powermonitor_history.json")
    }
    
    // Named Pipe Path
    var pipePath: String {
        return ProcessInfo.processInfo.environment["POWERMONITOR_PIPE"] ?? "/tmp/powermonitor_pipe"
    }
    
    // Startup Initializations
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 1. Hide Dock Icon
        NSApp.setActivationPolicy(.accessory)
        
        // 2. Load Persisted State & Preferences
        loadState()
        loadPreferences()
        
        // 3. Create Status Item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            if let image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "Power")?
                .withSymbolConfiguration(config) {
                button.image = image
                button.imagePosition = .imageLeft
            }
            button.title = "---"
            button.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        }
        
        // 4. Build Dropdown Menu
        buildMenu()
        
        // 5. Connect Status Item Menu
        statusItem.menu = dropdownMenu
        
        // 6. Launch Power Tracker
        startPowerTracking()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        saveState()
        powermetricsProcess?.terminate()
    }
    
    // Load persisted cumulative JSON data
    func loadState() {
        let path = historyFilePath
        if FileManager.default.fileExists(atPath: path.path) {
            do {
                let data = try Data(contentsOf: path)
                let decoder = JSONDecoder()
                historyState = try decoder.decode(HistoryState.self, from: data)
                NSLog("[PowerSphere] Loaded persisted history: %.4f Wh, active %.1fs", historyState.cumulativeEnergyWh, historyState.totalDurationSeconds)
            } catch {
                NSLog("[PowerSphere] Error loading history file: \(error.localizedDescription)")
            }
        } else {
            NSLog("[PowerSphere] No history file found. Starting fresh.")
        }
    }
    
    // Save cumulative JSON data
    func saveState() {
        let path = historyFilePath
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(historyState)
            try data.write(to: path)
        } catch {
            NSLog("[PowerSphere] Error saving history file: \(error.localizedDescription)")
        }
    }
    
    // Load Preferences from UserDefaults
    func loadPreferences() {
        let defaults = UserDefaults.standard
        if let currency = defaults.string(forKey: "PowerMonitorCurrency") {
            activeCurrency = currency
        }
        if defaults.object(forKey: "PowerMonitorRate") != nil {
            electricityRate = defaults.double(forKey: "PowerMonitorRate")
        } else {
            // Apply default rates depending on loaded currency
            electricityRate = (activeCurrency == "KRW") ? 120.0 : 0.15
        }
    }
    
    // Save Preferences to UserDefaults
    func savePreferences() {
        let defaults = UserDefaults.standard
        defaults.set(activeCurrency, forKey: "PowerMonitorCurrency")
        defaults.set(electricityRate, forKey: "PowerMonitorRate")
    }
    
    // Build NSMenu Structure
    func buildMenu() {
        dropdownMenu = NSMenu()
        dropdownMenu.autoenablesItems = false
        
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        
        // Bold App Title
        titleItem = NSMenuItem(title: "macOS PowerSphere", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        titleItem.attributedTitle = NSAttributedString(string: "macOS PowerSphere", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 14)
        ])
        if let img = NSImage(systemSymbolName: "bolt.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            titleItem.image = img
        }
        dropdownMenu.addItem(titleItem)
        dropdownMenu.addItem(NSMenuItem.separator())
        
        // Cumulative Metrics Card items
        cumulativeItem = NSMenuItem(title: "SoC Energy: 0.0000 Wh", action: nil, keyEquivalent: "")
        cumulativeItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "battery.100", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            cumulativeItem.image = img
        }
        dropdownMenu.addItem(cumulativeItem)
        
        wallCumulativeItem = NSMenuItem(title: "Wall Energy: 0.0000 Wh", action: nil, keyEquivalent: "")
        wallCumulativeItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "powerplug.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            wallCumulativeItem.image = img
        }
        dropdownMenu.addItem(wallCumulativeItem)
        
        durationItem = NSMenuItem(title: "Duration: 00:00:00", action: nil, keyEquivalent: "")
        durationItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "clock", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            durationItem.image = img
        }
        dropdownMenu.addItem(durationItem)
        
        costItem = NSMenuItem(title: "Cost: ---", action: nil, keyEquivalent: "")
        costItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "dollarsign.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            costItem.image = img
        }
        dropdownMenu.addItem(costItem)
        
        co2Item = NSMenuItem(title: "Carbon: ---", action: nil, keyEquivalent: "")
        co2Item.isEnabled = false
        if let img = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            co2Item.image = img
        }
        dropdownMenu.addItem(co2Item)
        
        dropdownMenu.addItem(NSMenuItem.separator())
        
        // Live Hardware Breakdown items
        cpuItem = NSMenuItem(title: "CPU Core: 0 mW", action: nil, keyEquivalent: "")
        cpuItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "cpu", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            cpuItem.image = img
        }
        dropdownMenu.addItem(cpuItem)
        
        gpuItem = NSMenuItem(title: "GPU Core: 0 mW", action: nil, keyEquivalent: "")
        gpuItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "display", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            gpuItem.image = img
        }
        dropdownMenu.addItem(gpuItem)
        
        aneItem = NSMenuItem(title: "Neural Engine: 0 mW", action: nil, keyEquivalent: "")
        aneItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "brain", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            aneItem.image = img
        }
        dropdownMenu.addItem(aneItem)
        
        combinedItem = NSMenuItem(title: "SoC Power: 0 mW", action: nil, keyEquivalent: "")
        combinedItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "cpu.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            combinedItem.image = img
        }
        dropdownMenu.addItem(combinedItem)
        
        wallItem = NSMenuItem(title: "Est. Wall Power: 0.0 W", action: nil, keyEquivalent: "")
        wallItem.isEnabled = false
        if let img = NSImage(systemSymbolName: "powerplug", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            wallItem.image = img
        }
        dropdownMenu.addItem(wallItem)
        
        dropdownMenu.addItem(NSMenuItem.separator())
        
        // Settings Submenus
        let settingsMenu = NSMenuItem(title: "Preferences", action: nil, keyEquivalent: "")
        if let img = NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            settingsMenu.image = img
        }
        let subSettings = NSMenu()
        
        // Currency Submenu
        let currencyItem = NSMenuItem(title: "Currency", action: nil, keyEquivalent: "")
        if let img = NSImage(systemSymbolName: "dollarsign.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            currencyItem.image = img
        }
        currencyMenu = NSMenu()
        
        let currencies = ["KRW": "₩ South Korean Won (KRW)", 
                          "USD": "$ United States Dollar (USD)", 
                          "EUR": "€ Euro (EUR)", 
                          "JPY": "¥ Japanese Yen (JPY)"]
        
        for (code, label) in currencies.sorted(by: { $0.key < $1.key }) {
            let curItem = NSMenuItem(title: label, action: #selector(changeCurrency(_:)), keyEquivalent: "")
            curItem.target = self
            curItem.representedObject = code
            if code == activeCurrency {
                curItem.state = .on
            }
            currencyMenu.addItem(curItem)
        }
        currencyItem.submenu = currencyMenu
        subSettings.addItem(currencyItem)
        
        settingsMenu.submenu = subSettings
        dropdownMenu.addItem(settingsMenu)
        
        // Action Controls
        let resetItem = NSMenuItem(title: "Reset Statistics", action: #selector(resetStats), keyEquivalent: "r")
        resetItem.target = self
        if let img = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            resetItem.image = img
        }
        dropdownMenu.addItem(resetItem)
        
        dropdownMenu.addItem(NSMenuItem.separator())
        
        // Native Hardware Status item
        modeItem = NSMenuItem(title: hasConnected || getuid() == 0 ? "Native Hardware Mode" : "Connecting...", action: nil, keyEquivalent: "")
        modeItem.isEnabled = false
        if let img = NSImage(systemSymbolName: hasConnected || getuid() == 0 ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            modeItem.image = img
        }
        dropdownMenu.addItem(modeItem)
        
        // Quit Item
        let quitItem = NSMenuItem(title: "Quit PowerSphere", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        if let img = NSImage(systemSymbolName: "power", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            quitItem.image = img
        }
        dropdownMenu.addItem(quitItem)
    }
    
    // Ensure the named pipe FIFO exists with safe permissions
    func ensurePipeExists() {
        let path = pipePath
        if !FileManager.default.fileExists(atPath: path) {
            let mkfifoResult = mkfifo(path, 0o666)
            if mkfifoResult != 0 {
                NSLog("[PowerSphere] Failed to create named pipe: \(errno)")
            }
            chmod(path, 0o666) // Force 0666 permissions regardless of umask
        }
    }
    
    // Choose powermetrics native execution or simulation fallback
    func startPowerTracking() {
        let isRoot = getuid() == 0
        
        if isRoot {
            startPowermetrics()
        } else {
            NSLog("[PowerSphere] Not running as root. Checking for active background pipe...")
            tryAutoConnectPipe { [weak self] success in
                guard let self = self else { return }
                if success {
                    NSLog("[PowerSphere] Connected to active pipe successfully.")
                } else {
                    NSLog("[PowerSphere] No active background pipe found. Requesting authorization immediately.")
                    DispatchQueue.main.async {
                        self.authorizeSensors()
                    }
                }
            }
        }
    }
    
    // Asynchronously check if the named pipe already has a writer active and connect if possible
    func tryAutoConnectPipe(completion: @escaping (Bool) -> Void) {
        let path = pipePath
        ensurePipeExists()
        
        self.hasConnected = false
        
        let timeoutWork = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if !self.hasConnected {
                completion(false)
            }
        }
        
        // Wait 1.0 second on the main thread for connection
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: timeoutWork)
        
        DispatchQueue.global(qos: .background).async { [weak self] in
            guard let self = self else { return }
            
            // Note: opening O_RDONLY blocks until a writer opens it.
            // If the background root powermetrics is already running, it unblocks immediately!
            let fd = open(path, O_RDONLY)
            guard fd >= 0 else {
                NSLog("[PowerSphere] Failed to open named pipe: \(errno)")
                return
            }
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self else {
                    close(fd)
                    return
                }
                
                self.hasConnected = true
                timeoutWork.cancel()
                
                let fileHandle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
                self.activePipeHandle = fileHandle
                fileHandle.readabilityHandler = { [weak self] handle in
                    let data = handle.availableData
                    guard !data.isEmpty else {
                        NSLog("[PowerSphere] Pipe EOF reached (writer disconnected). Saving state.")
                        DispatchQueue.main.async {
                            self?.saveState()
                        }
                        return
                    }
                    if let str = String(data: data, encoding: .utf8) {
                        DispatchQueue.main.async {
                            self?.processIncomingString(str)
                        }
                    }
                }
                
                // Transition to Native Hardware Mode!
                self.modeItem.title = "Native Hardware Mode"
                let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
                if let img = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?
                    .withSymbolConfiguration(config) {
                    self.modeItem.image = img
                }
                
                // Rebuild menu to hide authorize button
                self.buildMenu()
                self.statusItem.menu = self.dropdownMenu
                
                NSLog("[PowerSphere] Successfully auto-connected to active background powermetrics pipe.")
                completion(true)
            }
        }
    }
    
    // Spawn Apple powermetrics as background process
    func startPowermetrics() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/powermetrics")
        process.arguments = ["-i", "1000", "-n", "-1", "-b", "0", "--samplers", "cpu_power,gpu_power,ane_power"]
        
        let pipe = Pipe()
        process.standardOutput = pipe
        powermetricsProcess = process
        powermetricsPipe = pipe
        
        pipe.fileHandleForReading.readabilityHandler = { [weak self] fileHandle in
            let data = fileHandle.availableData
            guard !data.isEmpty else {
                NSLog("[PowerSphere] Process pipe EOF reached. Saving state.")
                DispatchQueue.main.async {
                    self?.saveState()
                }
                return
            }
            if let str = String(data: data, encoding: .utf8) {
                DispatchQueue.main.async {
                    self?.processIncomingString(str)
                }
            }
        }
        
        do {
            try process.run()
            lastSampleTime = Date()
            NSLog("[PowerSphere] Native powermetrics child spawned successfully.")
        } catch {
            NSLog("[PowerSphere] Failed to run powermetrics: \(error.localizedDescription)")
            DispatchQueue.main.async {
                let failAlert = NSAlert()
                failAlert.messageText = "Failed to start"
                failAlert.informativeText = "Failed to run powermetrics daemon: \(error.localizedDescription)"
                failAlert.addButton(withTitle: "Quit")
                failAlert.alertStyle = .critical
                failAlert.runModal()
                NSApp.terminate(nil)
            }
        }
    }
    
    // Stream data chunk buffering
    func processIncomingString(_ newStr: String) {
        parseBuffer += newStr
        let lines = parseBuffer.components(separatedBy: "\n")
        if lines.count > 1 {
            for i in 0..<(lines.count - 1) {
                parseLine(lines[i])
            }
            parseBuffer = lines.last ?? ""
        }
    }
    
    // Robust, line-by-line metrics scanner
    func parseLine(_ line: String) {
        if line.contains("*** Sampling") || line.contains("***") {
            // A new block started! Commit previous block's collected stats
            if currentCpu > 0 || currentGpu > 0 {
                let totalSoC = currentCombined > 0 ? currentCombined : (currentCpu + currentGpu + currentAne)
                processSample(cpu: currentCpu, gpu: currentGpu, ane: currentAne, combined: totalSoC)
            }
            // Clear temporary buffer values for next cycle
            currentCpu = 0
            currentGpu = 0
            currentAne = 0
            currentCombined = 0
            return;
        }
        
        if line.contains("CPU Power:") {
            if let val = extractMilliwatts(line) { currentCpu = val }
        } else if line.contains("GPU Power:") {
            if let val = extractMilliwatts(line) { currentGpu = val }
        } else if line.contains("ANE Power:") {
            if let val = extractMilliwatts(line) { currentAne = val }
        } else if line.contains("Combined Power") {
            if let val = extractMilliwatts(line) { currentCombined = val }
        }
    }
    
    func extractMilliwatts(_ line: String) -> Int? {
        let parts = line.components(separatedBy: ":")
        if parts.count > 1 {
            let clean = parts[1].replacingOccurrences(of: "mW", with: "")
                                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Int(clean)
        }
        return nil
    }
    

    
    // Estimate wall power in mW from SoC combined power in mW
    func estimateWallPower(socPowerMilliwatts: Int) -> Int {
        // Base system overhead (motherboard, RAM, SSD, fan, ports) ~ 8500 mW
        let baseOverhead = 8500.0
        let socPower = Double(socPowerMilliwatts)
        
        // PSU efficiency curve: ~80% at idle, scaling up to ~90% at full load
        let loadRatio = min(socPower / 25000.0, 1.0) // assume 25W is full SoC load
        let psuEfficiency = 0.80 + (loadRatio * 0.10)
        
        let wallPower = (socPower + baseOverhead) / psuEfficiency
        return Int(round(wallPower))
    }
    
    // Mathematical integrator and data collector
    func processSample(cpu: Int, gpu: Int, ane: Int, combined: Int) {
        cpuPower = cpu
        gpuPower = gpu
        anePower = ane
        combinedPower = combined
        
        let now = Date()
        var elapsed = 1.0
        if let prev = lastSampleTime {
            elapsed = now.timeIntervalSince(prev)
        }
        lastSampleTime = now
        
        // Integrator: Wh = (mW / 1000) * (elapsed_sec / 3600)
        let deltaWh = (Double(combined) / 1000.0) * (elapsed / 3600.0)
        
        let wallPowerMilliwatts = estimateWallPower(socPowerMilliwatts: combined)
        let deltaWallWh = (Double(wallPowerMilliwatts) / 1000.0) * (elapsed / 3600.0)
        
        historyState.cumulativeEnergyWh += deltaWh
        
        let currentWallWh = historyState.cumulativeWallEnergyWh ?? 0.0
        historyState.cumulativeWallEnergyWh = currentWallWh + deltaWallWh
        historyState.totalDurationSeconds += elapsed
        
        // Telemetry peaks
        if cpu > historyState.peakCpu { historyState.peakCpu = cpu }
        if gpu > historyState.peakGpu { historyState.peakGpu = gpu }
        if ane > historyState.peakAne { historyState.peakAne = ane }
        if combined > historyState.peakCombined { historyState.peakCombined = combined }
        
        let currentPeakWall = historyState.peakWall ?? 0
        if wallPowerMilliwatts > currentPeakWall {
            historyState.peakWall = wallPowerMilliwatts
        }
        
        // Save state on every sample for absolute data safety
        saveState()
        
        updateUI()
    }
    
    // Dynamic NSMenu Render controller
    func updateUI() {
        let wallPowerMilliwatts = estimateWallPower(socPowerMilliwatts: combinedPower)
        
        // 1. Update status button title in Menu Bar
        if let button = statusItem.button {
            let wallW = Double(wallPowerMilliwatts) / 1000.0
            let wallWh = historyState.cumulativeWallEnergyWh ?? 0.0
            let whStr = String(format: "%.3f Wh", wallWh)
            
            button.title = "\(String(format: "%.1f", wallW))W | \(whStr)"
        }
        
        // 2. Update stats cards titles
        let socWh = historyState.cumulativeEnergyWh
        let wallWh = historyState.cumulativeWallEnergyWh ?? 0.0
        
        cumulativeItem.title = "SoC Energy: \(String(format: "%.4f Wh", socWh))"
        wallCumulativeItem.title = "Wall Energy: \(String(format: "%.4f Wh", wallWh))"
        
        let secs = Int(historyState.totalDurationSeconds)
        let h = (secs / 3600).description.paddingToLeft(2, with: "0")
        let m = ((secs % 3600) / 60).description.paddingToLeft(2, with: "0")
        let s = (secs % 60).description.paddingToLeft(2, with: "0")
        durationItem.title = "Duration: \(h):\(m):\(s)"
        
        // Estimated Cost
        let costVal = (wallWh / 1000.0) * electricityRate
        var costStr = ""
        if activeCurrency == "KRW" {
            costStr = "₩\(Int(round(costVal)).toLocaleString())"
        } else if activeCurrency == "JPY" {
            costStr = "¥\(Int(round(costVal)).toLocaleString())"
        } else if activeCurrency == "USD" {
            costStr = "$\(String(format: "%.2f", costVal))"
        } else if activeCurrency == "EUR" {
            costStr = "\(String(format: "%.2f", costVal)) €"
        }
        costItem.title = "Cost: \(costStr)"
        
        // CO2 emissions offset (385 mg per Wh average grid emissions)
        let co2Mg = wallWh * 385.0
        var co2Str = ""
        if co2Mg >= 1_000_000 {
            co2Str = "\(String(format: "%.3f kg", co2Mg / 1_000_000.0))"
        } else if co2Mg >= 1000 {
            co2Str = "\(String(format: "%.1f g", co2Mg / 1000.0))"
        } else {
            co2Str = "\(Int(round(co2Mg))) mg"
        }
        co2Item.title = "Carbon: \(co2Str) CO₂"
        
        // Live power values
        cpuItem.title = "CPU Power: \(cpuPower) mW (Peak: \(historyState.peakCpu) mW)"
        gpuItem.title = "GPU Power: \(gpuPower) mW (Peak: \(historyState.peakGpu) mW)"
        aneItem.title = "ANE Power: \(anePower) mW (Peak: \(historyState.peakAne) mW)"
        combinedItem.title = "SoC Power: \(combinedPower) mW (Peak: \(historyState.peakCombined) mW)"
        
        let wallW = Double(wallPowerMilliwatts) / 1000.0
        let peakWallW = Double(historyState.peakWall ?? 0) / 1000.0
        wallItem.title = "Est. Wall Power: \(String(format: "%.1f W", wallW)) (Peak: \(String(format: "%.1f W", peakWallW)))"
    }
    
    // Prompt the user for admin privileges and launch powermetrics as root using a named pipe
    @objc func authorizeSensors() {
        let alert = NSAlert()
        alert.messageText = "Authorize Real Hardware Sensors"
        alert.informativeText = "Power Monitor requires administrator privileges to access Apple Silicon SoC hardware sensors via powermetrics.\n\nWould you like to authorize? You will be prompted with a standard secure macOS authorization window."
        alert.addButton(withTitle: "Authorize")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .informational
        
        // Bring app to the front so the alert is visible
        NSApp.activate(ignoringOtherApps: true)
        
        if alert.runModal() == .alertFirstButtonReturn {
            let path = pipePath
            ensurePipeExists()
            
            // 1. Run osascript via Process to avoid NSAppleScript background thread deadlocks
            // We use stdbuf -oL to force line-buffered output to the named pipe, and redirect stderr to a log file for diagnostics.
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", "do shell script \"/usr/bin/stdbuf -oL /usr/bin/powermetrics -i 1000 -n -1 -b 0 --samplers cpu_power,gpu_power,ane_power > \(path) 2>/tmp/powermonitor_err.log &\" with administrator privileges"]
            
            process.terminationHandler = { completedProcess in
                if completedProcess.terminationStatus != 0 {
                    NSLog("[PowerSphere] osascript terminated with non-zero status: \(completedProcess.terminationStatus)")
                    DispatchQueue.main.async {
                        let failAlert = NSAlert()
                        failAlert.messageText = "Authorization Required"
                        failAlert.informativeText = "Administrator authorization is required to access hardware sensors. The application will now quit."
                        failAlert.addButton(withTitle: "Quit")
                        failAlert.alertStyle = .critical
                        failAlert.runModal()
                        NSApp.terminate(nil)
                    }
                }
            }
            
            do {
                try process.run()
                NSLog("[PowerSphere] Spawned osascript successfully.")
            } catch {
                NSLog("[PowerSphere] Failed to run osascript process: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    let failAlert = NSAlert()
                    failAlert.messageText = "Authorization Failed"
                    failAlert.informativeText = "Could not start authorization tool: \(error.localizedDescription). The application will now quit."
                    failAlert.addButton(withTitle: "Quit")
                    failAlert.alertStyle = .critical
                    failAlert.runModal()
                    NSApp.terminate(nil)
                }
            }
        } else {
            NSLog("[PowerSphere] User cancelled authorization dialog. Quitting.")
            NSApp.terminate(nil)
        }
    }

    // Reset Telemetry Handler
    @objc func resetStats() {
        let alert = NSAlert()
        alert.messageText = "Confirm Stats Reset"
        alert.informativeText = "Are you sure you want to permanently reset cumulative energy consumption, active timer session, and peak records?"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            historyState = HistoryState()
            saveState()
            updateUI()
            NSLog("[PowerSphere] Statistics reset completed.")
        }
    }
    
    // Choose custom currency submenu actions
    @objc func changeCurrency(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        activeCurrency = code
        
        // Assign default grid electric rates for currencies
        if code == "KRW" { electricityRate = 120.0 }
        else if code == "JPY" { electricityRate = 27.0 }
        else if code == "USD" { electricityRate = 0.16 }
        else if code == "EUR" { electricityRate = 0.28 }
        
        // Update checks in Currency submenu
        for item in currencyMenu.items {
            if let itemCode = item.representedObject as? String {
                item.state = (itemCode == activeCurrency) ? .on : .off
            }
        }
        
        savePreferences()
        updateUI()
        NSLog("[PowerSphere] Currency changed to: \(activeCurrency) (Rate: \(electricityRate))")
    }
    
    // Terminate application safely
    @objc func quitApp() {
        NSApplication.shared.terminate(self)
    }
}

// Helper Extensions
extension String {
    func paddingToLeft(_ length: Int, with character: String) -> String {
        let diff = length - self.count
        if diff > 0 {
            return String(repeating: character, count: diff) + self
        }
        return self
    }
}

extension Int {
    func toLocaleString() -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }
}

// Start Native Application Loop
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
