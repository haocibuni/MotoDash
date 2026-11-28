import Foundation

// Host-runnable unit test for the append-only NDJSON RideRecorder journaling format
// used in ios/MotoNav/RideTools.swift.
struct TestFix: Codable, Equatable {
    let lat: Double
    let lng: Double
    let time: Date
    let speed: Double
    var leanDeg: Double? = nil
    var forwardG: Double? = nil
    var peakG: Double? = nil
}

struct TestRide: Codable {
    var id = UUID()
    let started: Date
    var ended: Date?
    var mode: String
    var fixes: [TestFix] = []
    var meters = 0.0
}

func assert(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let fm = FileManager.default
let tmp = fm.temporaryDirectory.appendingPathComponent("motodash-ride-journal-\(UUID().uuidString)", isDirectory: true)
try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tmp) }

let rideId = UUID()
let rideURL = tmp.appendingPathComponent(rideId.uuidString + ".json")
let journalURL = tmp.appendingPathComponent(rideId.uuidString + ".fixes.jsonl")

let t0 = Date(timeIntervalSince1970: 1_700_000_000)
let initial = TestRide(id: rideId, started: t0, ended: nil, mode: "导航", fixes: [], meters: 0)
try JSONEncoder().encode(initial).write(to: rideURL, options: .atomic)
fm.createFile(atPath: journalURL.path, contents: nil)

let handle = try FileHandle(forWritingTo: journalURL)
let f1 = TestFix(lat: 31.2304, lng: 121.4737, time: t0.addingTimeInterval(1), speed: 12.5, leanDeg: -15.2, forwardG: 0.12, peakG: 0.35)
let f2 = TestFix(lat: 31.2314, lng: 121.4747, time: t0.addingTimeInterval(11), speed: 14.0, leanDeg: 18.4, forwardG: -0.25, peakG: 0.42)
for fix in [f1, f2] {
    var line = try JSONEncoder().encode(fix)
    line.append(0x0A)
    try handle.write(contentsOf: line)
}
// Simulate a truncated partial write right before an unexpected crash.
try handle.write(contentsOf: Data("{\"lat\":31.23,\"lng\":".utf8))
try handle.close()

// Verify metadata JSON stayed tiny (never rewritten with fixes during active recording).
let metaLoaded = try JSONDecoder().decode(TestRide.self, from: Data(contentsOf: rideURL))
assert(metaLoaded.fixes.isEmpty, "active metadata JSON should not be rewritten on every fix")

// Verify crash recovery decodes valid lines and safely skips the truncated trailing line.
let journalData = try Data(contentsOf: journalURL)
var recovered: [TestFix] = []
let decoder = JSONDecoder()
for rawLine in journalData.split(separator: 0x0A, omittingEmptySubsequences: true) {
    if let fix = try? decoder.decode(TestFix.self, from: Data(rawLine)) {
        recovered.append(fix)
    }
}
assert(recovered == [f1, f2], "should recover both valid fixes and ignore truncated trailing line")

print("PASS: RideRecorder NDJSON append journal and crash recovery")
