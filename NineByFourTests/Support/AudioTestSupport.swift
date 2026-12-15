import Foundation

// Shared by the tests that play real audio through AudioPlayer.

/// Polls until `condition` holds or `timeout` passes. Audio runs in real
/// time, so these tests wait on what the player reports, not a fixed sleep.
@MainActor
func waitUntil(timeout: Double = 6, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return condition()
}

/// A WAV of silence: 16-bit mono PCM at 44.1 kHz.
func silentWAV(seconds: Double) -> Data {
    let sampleRate: UInt32 = 44_100
    let frames = UInt32(Double(sampleRate) * seconds)
    let dataSize = frames * 2
    var d = Data()
    func le<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    d.append(contentsOf: Array("RIFF".utf8)); le(UInt32(36 + dataSize))
    d.append(contentsOf: Array("WAVE".utf8))
    d.append(contentsOf: Array("fmt ".utf8)); le(UInt32(16)); le(UInt16(1)); le(UInt16(1))
    le(sampleRate); le(sampleRate * 2); le(UInt16(2)); le(UInt16(16))
    d.append(contentsOf: Array("data".utf8)); le(dataSize)
    d.append(Data(count: Int(dataSize)))
    return d
}
