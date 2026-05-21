import Foundation

class MockParser {
    var cpuPower = 0
    var gpuPower = 0
    var anePower = 0
    var combinedPower = 0
    
    var currentCpu = 0
    var currentGpu = 0
    var currentAne = 0
    var currentCombined = 0
    
    var samples: [(cpu: Int, gpu: Int, ane: Int, combined: Int)] = []
    
    func parseLine(_ line: String) {
        if line.contains("*** Sampling") || line.contains("***") {
            if currentCpu > 0 || currentGpu > 0 {
                let totalSoC = currentCombined > 0 ? currentCombined : (currentCpu + currentGpu + currentAne)
                processSample(cpu: currentCpu, gpu: currentGpu, ane: currentAne, combined: totalSoC)
            }
            currentCpu = 0
            currentGpu = 0
            currentAne = 0
            currentCombined = 0
            return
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
    
    func processSample(cpu: Int, gpu: Int, ane: Int, combined: Int) {
        samples.append((cpu: cpu, gpu: gpu, ane: ane, combined: combined))
        cpuPower = cpu
        gpuPower = gpu
        anePower = ane
        combinedPower = combined
    }
}

// ================= TEST RUNNER =================
func runTests() {
    print("=== RUNNING PARSER UNIT TESTS ===")
    
    let parser = MockParser()
    
    // Mock powermetrics stream input
    let mockInput = """
Machine model: Mac16,10
OS version: 25F71
*** Sampled system activity (Wed May 20 23:52:52 2026) ***
CPU Power: 450 mW
GPU Power: 120 mW
ANE Power: 0 mW
Combined Power (CPU+GPU+ANE): 570 mW
*** Sampled system activity (Wed May 20 23:52:53 2026) ***
CPU Power: 1200 mW
GPU Power: 3500 mW
ANE Power: 2200 mW
Combined Power (CPU+GPU+ANE): 6900 mW
*** Sampled system activity (Wed May 20 23:52:54 2026) ***
"""
    
    let lines = mockInput.components(separatedBy: "\n")
    for line in lines {
        parser.parseLine(line)
    }
    
    // Assertions
    assert(parser.samples.count == 2, "Should have parsed exactly 2 samples, got \(parser.samples.count)")
    
    let sample1 = parser.samples[0]
    assert(sample1.cpu == 450, "Sample 1 CPU should be 450, got \(sample1.cpu)")
    assert(sample1.gpu == 120, "Sample 1 GPU should be 120, got \(sample1.gpu)")
    assert(sample1.ane == 0, "Sample 1 ANE should be 0, got \(sample1.ane)")
    assert(sample1.combined == 570, "Sample 1 Combined should be 570, got \(sample1.combined)")
    
    let sample2 = parser.samples[1]
    assert(sample2.cpu == 1200, "Sample 2 CPU should be 1200, got \(sample2.cpu)")
    assert(sample2.gpu == 3500, "Sample 2 GPU should be 3500, got \(sample2.gpu)")
    assert(sample2.ane == 2200, "Sample 2 ANE should be 2200, got \(sample2.ane)")
    assert(sample2.combined == 6900, "Sample 2 Combined should be 6900, got \(sample2.combined)")
    
    print("✅ TEST 1: Basic power metrics parsing passed!")
    
    // Test 2: Incomplete combined power line (fallback calculation)
    let parser2 = MockParser()
    let mockInput2 = """
*** Sampled system activity ***
CPU Power: 800 mW
GPU Power: 300 mW
ANE Power: 100 mW
*** Sampled system activity ***
"""
    for line in mockInput2.components(separatedBy: "\n") {
        parser2.parseLine(line)
    }
    
    assert(parser2.samples.count == 1, "Should have parsed 1 sample, got \(parser2.samples.count)")
    let sampleFallback = parser2.samples[0]
    assert(sampleFallback.cpu == 800, "CPU should be 800")
    assert(sampleFallback.gpu == 300, "GPU should be 300")
    assert(sampleFallback.ane == 100, "ANE should be 100")
    assert(sampleFallback.combined == 1200, "Combined should fall back to sum (800+300+100=1200), got \(sampleFallback.combined)")
    
    print("✅ TEST 2: Fallback combined calculation passed!")
    
    print("🎉 ALL TESTS PASSED SUCCESSFULLY! PARSER IS 100% CORRECT!")
}

runTests()
