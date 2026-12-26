import Foundation
import CoreAudio

@main
struct AudioGuardTestRunner {
    private static var failures = 0

    private static func check(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
        if !condition {
            fputs("FAIL (\(file):\(line)): \(message)\n", stderr)
            failures += 1
        }
    }

    private static func makeDevice(
        id: AudioObjectID = 1,
        name: String,
        uid: String,
        isOutput: Bool = true,
        isInput: Bool = false,
        isVirtual: Bool? = nil
    ) -> AudioDevice {
        AudioDevice(
            id: id,
            name: name,
            uid: uid,
            isInput: isInput,
            isOutput: isOutput,
            isVirtual: isVirtual ?? AudioDevice.detectIsVirtual(name: name, uid: uid)
        )
    }

    static func main() {
        // MARK: - Virtual Driver Detection Tests
        check(AudioDevice.detectIsVirtual(name: "Jump Desktop Audio", uid: "com.jumpdesktop.audio"), "Jump Desktop should be detected as virtual")
        check(AudioDevice.detectIsVirtual(name: "Loopback Audio", uid: "com.rogueamoeba.loopback"), "Loopback should be detected as virtual")
        check(AudioDevice.detectIsVirtual(name: "BlackHole 2ch", uid: "BlackHole2ch_UID"), "BlackHole should be detected as virtual")
        check(AudioDevice.detectIsVirtual(name: "Microsoft Teams Audio", uid: "MSTeamsAudioDevice"), "Teams should be detected as virtual")
        check(!AudioDevice.detectIsVirtual(name: "Mac Studio Speakers", uid: "BuiltInSpeakerDevice"), "Built-in speakers should not be virtual")
        check(!AudioDevice.detectIsVirtual(name: "AirPods Pro", uid: "AA-BB-CC-DD:output"), "AirPods should not be virtual")

        // MARK: - Version Comparison Tests
        check(VersionComparator.isVersion("1.3.4", newerThan: "1.3.3"), "1.3.4 > 1.3.3")
        check(VersionComparator.isVersion("1.4.0", newerThan: "1.3.9"), "1.4.0 > 1.3.9")
        check(VersionComparator.isVersion("2.0.0", newerThan: "1.9.9"), "2.0.0 > 1.9.9")
        check(VersionComparator.isVersion("1.3.3.1", newerThan: "1.3.3"), "1.3.3.1 > 1.3.3")
        check(!VersionComparator.isVersion("1.3.3", newerThan: "1.3.3"), "1.3.3 == 1.3.3 should be false")
        check(!VersionComparator.isVersion("1.3.2", newerThan: "1.3.3"), "1.3.2 < 1.3.3 should be false")

        // MARK: - Fallback Output Selection Tests
        let jump = makeDevice(id: 1, name: "Jump Desktop Audio", uid: "jump-uid")
        let speakers = makeDevice(id: 2, name: "Mac Studio Speakers", uid: "speakers-uid")
        let headphones = makeDevice(id: 3, name: "Studio Headphones", uid: "headphones-uid")
        let loopback = makeDevice(id: 4, name: "Loopback Audio", uid: "loopback-uid")

        // 1. Preferred output wins even if virtual
        do {
            let ordered = FallbackSelector.orderedFallbackOutputs(
                outputs: [jump, speakers, loopback],
                preferredOutputUID: "loopback-uid",
                lastNonVirtualOutputUID: "speakers-uid",
                guardedUIDs: ["jump-uid"],
                hiddenOutputUIDs: []
            )
            check(ordered.first?.uid == "loopback-uid", "Preferred output should be first even if virtual")
            check(!ordered.contains(where: { $0.uid == "jump-uid" }), "Guarded device should be excluded")
        }

        // 2. When preferred is disconnected, last non-virtual output is chosen
        do {
            let ordered = FallbackSelector.orderedFallbackOutputs(
                outputs: [jump, loopback, headphones, speakers],
                preferredOutputUID: "missing-uid",
                lastNonVirtualOutputUID: "speakers-uid",
                guardedUIDs: ["jump-uid"],
                hiddenOutputUIDs: []
            )
            check(ordered.first?.uid == "speakers-uid", "Last non-virtual output should be chosen when preferred is missing")
        }

        // 3. Hidden real output is skipped in favor of visible real output
        do {
            let ordered = FallbackSelector.orderedFallbackOutputs(
                outputs: [jump, speakers, headphones],
                preferredOutputUID: nil,
                lastNonVirtualOutputUID: nil,
                guardedUIDs: ["jump-uid"],
                hiddenOutputUIDs: ["speakers-uid"]
            )
            check(ordered.map(\.uid) == ["headphones-uid", "speakers-uid"], "Visible real output should precede hidden real output")
        }

        // 4. Empty output list yields empty candidates
        do {
            let ordered = FallbackSelector.orderedFallbackOutputs(
                outputs: [],
                preferredOutputUID: "speakers-uid",
                lastNonVirtualOutputUID: "headphones-uid",
                guardedUIDs: [],
                hiddenOutputUIDs: []
            )
            check(ordered.isEmpty, "Empty outputs should return empty candidates")
        }

        if failures > 0 {
            fputs("❌ \(failures) test(s) failed\n", stderr)
            exit(1)
        }
        print("✅ All AudioGuard unit tests passed")
    }
}
