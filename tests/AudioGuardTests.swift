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

        // MARK: - Release Metadata & Checksum Parsing Tests
        do {
            let validJSON = """
            {
              "tag_name": "v1.3.5",
              "draft": false,
              "prerelease": false,
              "assets": [
                {
                  "name": "AudioGuard-v1.3.5-src.tar.gz",
                  "browser_download_url": "https://github.com/benny2168/audioguard/releases/download/v1.3.5/AudioGuard-v1.3.5-src.tar.gz"
                },
                {
                  "name": "AudioGuard-v1.3.5-src.tar.gz.sha256",
                  "browser_download_url": "https://github.com/benny2168/audioguard/releases/download/v1.3.5/AudioGuard-v1.3.5-src.tar.gz.sha256"
                }
              ]
            }
            """.data(using: .utf8)!
            let parsed = UpdateReleaseParser.parseLatestRelease(from: validJSON)
            check(parsed?.tagName == "v1.3.5", "Should parse tagName v1.3.5")
            check(parsed?.version == "1.3.5", "Should strip leading v from version")
            check(parsed?.tarballURL.absoluteString.hasSuffix(".tar.gz") == true, "Should extract tarball URL")
            check(parsed?.checksumURL.absoluteString.hasSuffix(".tar.gz.sha256") == true, "Should extract checksum URL")
        }

        do {
            let missingChecksumJSON = """
            {
              "tag_name": "v1.3.5",
              "draft": false,
              "prerelease": false,
              "assets": [
                {
                  "name": "AudioGuard-v1.3.5-src.tar.gz",
                  "browser_download_url": "https://github.com/benny2168/audioguard/releases/download/v1.3.5/AudioGuard-v1.3.5-src.tar.gz"
                }
              ]
            }
            """.data(using: .utf8)!
            check(UpdateReleaseParser.parseLatestRelease(from: missingChecksumJSON) == nil, "Release without .sha256 asset must be rejected")
        }

        do {
            let draftJSON = """
            {
              "tag_name": "v1.3.5",
              "draft": true,
              "prerelease": false,
              "assets": [
                {
                  "name": "AudioGuard-v1.3.5-src.tar.gz",
                  "browser_download_url": "https://github.com/benny2168/audioguard/releases/download/v1.3.5/AudioGuard-v1.3.5-src.tar.gz"
                },
                {
                  "name": "AudioGuard-v1.3.5-src.tar.gz.sha256",
                  "browser_download_url": "https://github.com/benny2168/audioguard/releases/download/v1.3.5/AudioGuard-v1.3.5-src.tar.gz.sha256"
                }
              ]
            }
            """.data(using: .utf8)!
            check(UpdateReleaseParser.parseLatestRelease(from: draftJSON) == nil, "Draft release must be rejected")
        }

        do {
            let sampleHash = String(repeating: "a1b2c3d4", count: 8)
            check(UpdateReleaseParser.parseSHA256(from: "\(sampleHash.uppercased())  AudioGuard-v1.3.5-src.tar.gz\n") == sampleHash, "Should parse and lowercase valid SHA-256")
            check(UpdateReleaseParser.parseSHA256(from: "not-a-hash  file.tar.gz") == nil, "Should reject non-hex SHA-256")
        }

        if failures > 0 {
            fputs("❌ \(failures) test(s) failed\n", stderr)
            exit(1)
        }
        print("✅ All AudioGuard unit tests passed")
    }
}
