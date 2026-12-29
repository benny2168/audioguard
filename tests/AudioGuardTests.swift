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

        // MARK: - Startup Defaults Resolution Tests (First-Run & Migration)
        let jumpOut = makeDevice(
            id: 10,
            name: "Jump Desktop Audio",
            uid: "com.p5sys.jump.audio.driver_v001",
            isOutput: true,
            isInput: true
        )
        let jumpMic = makeDevice(
            id: 11,
            name: "Jump Desktop Microphone",
            uid: "com.p5sys.jump.audio.mic_v001",
            isOutput: true,
            isInput: true
        )
        let hdmiOut = makeDevice(id: 12, name: "ROG PG248Q", uid: "HDMI-Display-UID")
        let builtInSpeakers = makeDevice(id: 13, name: "Mac mini Speakers", uid: "BuiltInSpeakerDevice")
        let blackHole = makeDevice(id: 14, name: "BlackHole 2ch", uid: "BlackHole2ch_UID")

        // 1. Fresh install (empty defaults) over Jump Desktop: guards both Jump drivers and picks Built-in Speakers, never Jump
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [hdmiOut, builtInSpeakers, jumpMic, jumpOut],
                    currentDefaultOutput: jumpOut,
                    savedGuardedUIDs: nil,
                    savedPreferredOutputUID: nil,
                    savedLastNonVirtualOutputUID: nil,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: false,
                    hasRepairedBrokenFirstRunV1310: false
                )
            )
            let expectedGuarded: Set<String> = [jumpOut.uid, jumpMic.uid]
            check(resolved.persistedGuardedUIDs == expectedGuarded, "Fresh install must guard both Jump Desktop drivers")
            check(resolved.preferredOutputUID == builtInSpeakers.uid, "Fresh install over Jump must pick BuiltInSpeakerDevice as preferred output")
            check(resolved.lastNonVirtualOutputUID == builtInSpeakers.uid, "Fresh install must set real speaker as lastNonVirtualOutputUID")
            check(resolved.hasCleanedUpGuardedDefaultsV131 && resolved.hasRepairedBrokenFirstRunV1310, "Startup flags must be marked complete")
            check(resolved.repairedGuardedNotificationBody == nil, "Fresh install must not post a repair notification")
        }

        // 2. Fresh install when current output is already a real external device: keeps current real output
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [hdmiOut, builtInSpeakers, headphones, jumpOut],
                    currentDefaultOutput: headphones,
                    savedGuardedUIDs: nil,
                    savedPreferredOutputUID: nil,
                    savedLastNonVirtualOutputUID: nil,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: false,
                    hasRepairedBrokenFirstRunV1310: false
                )
            )
            check(resolved.persistedGuardedUIDs == [jumpOut.uid], "Jump driver should be guarded")
            check(resolved.preferredOutputUID == headphones.uid, "Current real output should become preferredOutputUID")
        }

        // 3. Fresh install when current output is unguarded virtual (Loopback/BlackHole) and no BuiltInSpeakerDevice exists: picks first real output
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [blackHole, loopback, hdmiOut, headphones, jumpOut],
                    currentDefaultOutput: loopback,
                    savedGuardedUIDs: nil,
                    savedPreferredOutputUID: nil,
                    savedLastNonVirtualOutputUID: nil,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: false,
                    hasRepairedBrokenFirstRunV1310: false
                )
            )
            check(resolved.preferredOutputUID == hdmiOut.uid, "Must pick first real output and never a virtual device on first run")
            check(resolved.lastNonVirtualOutputUID == hdmiOut.uid, "lastNonVirtualOutputUID must not be virtual")
        }

        // 4. Fresh install when only virtual devices exist: preferredOutputUID remains nil (never virtual/Jump)
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [jumpOut, jumpMic, loopback, blackHole],
                    currentDefaultOutput: jumpOut,
                    savedGuardedUIDs: nil,
                    savedPreferredOutputUID: nil,
                    savedLastNonVirtualOutputUID: nil,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: false,
                    hasRepairedBrokenFirstRunV1310: false
                )
            )
            check(resolved.persistedGuardedUIDs == [jumpOut.uid, jumpMic.uid], "Jump drivers should still be guarded")
            check(resolved.preferredOutputUID == nil, "preferredOutputUID must be nil rather than picking a virtual/Jump device")
        }

        // 5. One-time repair of broken v1.3.1–v1.3.9 install (empty guarded array + Jump saved as preferredOutputUID)
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [hdmiOut, builtInSpeakers, jumpMic, jumpOut],
                    currentDefaultOutput: jumpOut,
                    savedGuardedUIDs: [],
                    savedPreferredOutputUID: jumpOut.uid,
                    savedLastNonVirtualOutputUID: jumpOut.uid,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: true,
                    hasRepairedBrokenFirstRunV1310: false
                )
            )
            check(resolved.persistedGuardedUIDs == [jumpOut.uid, jumpMic.uid], "Broken v1.3.1-v1.3.9 empty guarded list must be repaired")
            check(resolved.preferredOutputUID == builtInSpeakers.uid, "Broken Jump preferredOutputUID must be replaced with BuiltInSpeakerDevice")
            check(resolved.lastNonVirtualOutputUID == builtInSpeakers.uid, "Broken Jump lastNonVirtualOutputUID must be replaced with BuiltInSpeakerDevice")
            check(
                resolved.repairedGuardedNotificationBody == "AudioGuard is now guarding Jump Desktop Audio and Microphone. Uncheck them under Guarded Virtual Drivers if you don't want this.",
                "One-time repair re-guarding Jump must return explanation notification (#20)"
            )
        }

        // 6. After v1.3.10 repair, intentional user choices (empty guarded list or virtual Loopback preferred output) are preserved
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [builtInSpeakers, loopback, jumpOut],
                    currentDefaultOutput: builtInSpeakers,
                    savedGuardedUIDs: [],
                    savedPreferredOutputUID: loopback.uid,
                    savedLastNonVirtualOutputUID: builtInSpeakers.uid,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: true,
                    hasRepairedBrokenFirstRunV1310: true
                )
            )
            check(resolved.persistedGuardedUIDs == [], "User's intentional empty guarded list after v1.3.10 must be preserved")
            check(resolved.preferredOutputUID == loopback.uid, "User's explicit virtual preferred output (Loopback) must be preserved")
            check(resolved.repairedGuardedNotificationBody == nil, "Already-repaired launch must not notify again")
        }

        // 7. Legacy pre-v1.3.1 upgrade strips auto-added non-Jump drivers while keeping Jump guarded
        do {
            let resolved = StartupDefaultsResolver.resolve(
                StartupDefaultsInput(
                    devices: [builtInSpeakers, blackHole, loopback, jumpOut],
                    currentDefaultOutput: builtInSpeakers,
                    savedGuardedUIDs: [jumpOut.uid, blackHole.uid, "com.audinate.dante.dvs"],
                    savedPreferredOutputUID: builtInSpeakers.uid,
                    savedLastNonVirtualOutputUID: builtInSpeakers.uid,
                    hiddenOutputUIDs: [],
                    hasCleanedUpGuardedDefaultsV131: false,
                    hasRepairedBrokenFirstRunV1310: false
                )
            )
            check(resolved.persistedGuardedUIDs == [jumpOut.uid], "Legacy v1.3.1 migration must strip BlackHole/Dante and keep Jump")
            check(resolved.repairedGuardedNotificationBody == nil, "Upgrade that already had Jump guarded must not post repair notification")
        }

        // 8. End-to-end UserDefaults round-trip: fresh suite -> resolved defaults -> second launch preserves state
        do {
            let suiteName = "com.benabraham.AudioGuard.unit-test.\(UUID().uuidString)"
            if let suite = UserDefaults(suiteName: suiteName) {
                defer { suite.removePersistentDomain(forName: suiteName) }

                check(suite.stringArray(forKey: "guardedDeviceUIDs") == nil, "Unset key must read as nil")
                let firstLaunch = StartupDefaultsResolver.resolve(
                    StartupDefaultsInput(
                        devices: [hdmiOut, builtInSpeakers, jumpMic, jumpOut],
                        currentDefaultOutput: jumpOut,
                        savedGuardedUIDs: suite.stringArray(forKey: "guardedDeviceUIDs"),
                        savedPreferredOutputUID: suite.string(forKey: "preferredOutputUID"),
                        savedLastNonVirtualOutputUID: suite.string(forKey: "lastNonVirtualOutputUID"),
                        hiddenOutputUIDs: [],
                        hasCleanedUpGuardedDefaultsV131: suite.bool(forKey: "hasCleanedUpGuardedDefaultsV131"),
                        hasRepairedBrokenFirstRunV1310: suite.bool(forKey: "hasRepairedBrokenFirstRunV1310")
                    )
                )
                if let guarded = firstLaunch.persistedGuardedUIDs {
                    suite.set(Array(guarded), forKey: "guardedDeviceUIDs")
                }
                suite.set(firstLaunch.preferredOutputUID, forKey: "preferredOutputUID")
                suite.set(firstLaunch.lastNonVirtualOutputUID, forKey: "lastNonVirtualOutputUID")
                suite.set(firstLaunch.hasCleanedUpGuardedDefaultsV131, forKey: "hasCleanedUpGuardedDefaultsV131")
                suite.set(firstLaunch.hasRepairedBrokenFirstRunV1310, forKey: "hasRepairedBrokenFirstRunV1310")

                check(Set(suite.stringArray(forKey: "guardedDeviceUIDs") ?? []) == [jumpOut.uid, jumpMic.uid], "UserDefaults must persist both Jump UIDs")
                check(suite.string(forKey: "preferredOutputUID") == builtInSpeakers.uid, "UserDefaults must persist BuiltInSpeakerDevice")

                // Simulate user unchecking all guarded drivers after first run
                suite.set([String](), forKey: "guardedDeviceUIDs")
                check(suite.stringArray(forKey: "guardedDeviceUIDs") == [], "Empty array in UserDefaults must read as [] not nil")
                let secondLaunch = StartupDefaultsResolver.resolve(
                    StartupDefaultsInput(
                        devices: [hdmiOut, builtInSpeakers, jumpMic, jumpOut],
                        currentDefaultOutput: builtInSpeakers,
                        savedGuardedUIDs: suite.stringArray(forKey: "guardedDeviceUIDs"),
                        savedPreferredOutputUID: suite.string(forKey: "preferredOutputUID"),
                        savedLastNonVirtualOutputUID: suite.string(forKey: "lastNonVirtualOutputUID"),
                        hiddenOutputUIDs: [],
                        hasCleanedUpGuardedDefaultsV131: suite.bool(forKey: "hasCleanedUpGuardedDefaultsV131"),
                        hasRepairedBrokenFirstRunV1310: suite.bool(forKey: "hasRepairedBrokenFirstRunV1310")
                    )
                )
                check(secondLaunch.persistedGuardedUIDs == [], "Second launch must preserve user's empty guarded list")
            }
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

        // MARK: - Volume Display Helper Tests (#15)
        do {
            let fixed = VolumeState(volume: 0.0, isMuted: false, hasVolumeControl: false)
            check(VolumeDisplayHelper.statusSymbolName(for: fixed) == "speaker.fill", "Fixed-volume output should use speaker.fill instead of muted icon")
            check(VolumeDisplayHelper.menuSymbolName(for: fixed) == "speaker.fill", "Fixed-volume menu button should use speaker.fill")
            check(VolumeDisplayHelper.labelText(for: fixed) == "Fixed volume", "Fixed-volume label should say Fixed volume")

            let fixedMuted = VolumeState(volume: 0.0, isMuted: true, hasVolumeControl: false)
            check(VolumeDisplayHelper.statusSymbolName(for: fixedMuted) == "speaker.slash.fill", "Explicitly muted fixed-volume output should still show speaker.slash.fill")

            let zeroVol = VolumeState(volume: 0.0, isMuted: false, hasVolumeControl: true)
            check(VolumeDisplayHelper.statusSymbolName(for: zeroVol) == "speaker.slash.fill", "0% software volume should show speaker.slash.fill")
            check(VolumeDisplayHelper.labelText(for: zeroVol) == "0%", "0% software volume should show 0%")

            let halfVol = VolumeState(volume: 0.5, isMuted: false, hasVolumeControl: true)
            check(VolumeDisplayHelper.statusSymbolName(for: halfVol) == "speaker.wave.2.fill", "50% software volume should show speaker.wave.2.fill")
            check(VolumeDisplayHelper.labelText(for: halfVol) == "50%", "50% software volume should show 50%")

            let mutedVol = VolumeState(volume: 0.5, isMuted: true, hasVolumeControl: true)
            check(VolumeDisplayHelper.statusSymbolName(for: mutedVol) == "speaker.slash.fill", "Muted software volume should show speaker.slash.fill")
            check(VolumeDisplayHelper.labelText(for: mutedVol) == "Muted", "Muted software volume should show Muted")
        }

        // MARK: - Update Notification Policy Tests (#16)
        do {
            check(
                UpdateNotificationPolicy.shouldNotify(remoteVersion: "1.3.11", currentVersion: "1.3.10", lastNotifiedVersion: nil, silent: true),
                "First silent check for a newer version should notify"
            )
            check(
                !UpdateNotificationPolicy.shouldNotify(remoteVersion: "1.3.11", currentVersion: "1.3.10", lastNotifiedVersion: "1.3.11", silent: true),
                "Repeat silent check for same version should not notify again"
            )
            check(
                UpdateNotificationPolicy.shouldNotify(remoteVersion: "1.3.12", currentVersion: "1.3.10", lastNotifiedVersion: "1.3.11", silent: true),
                "Silent check for a newer version than lastNotifiedVersion should notify"
            )
            check(
                !UpdateNotificationPolicy.shouldNotify(remoteVersion: "1.3.11", currentVersion: "1.3.10", lastNotifiedVersion: nil, silent: false),
                "Manual check should not send a banner notification (uses alert)"
            )
            check(
                !UpdateNotificationPolicy.shouldNotify(remoteVersion: "1.3.10", currentVersion: "1.3.10", lastNotifiedVersion: nil, silent: true),
                "Same version should not notify"
            )
        }

        // MARK: - Guarded Selection Tracker Tests (#18 & #26)
        do {
            var tracker = GuardedSelectionTracker()

            // Selecting an idle guarded input in AudioGuard's menu keeps it suppressed before any session runs (#18)
            tracker.recordMenuInputSelection(uid: jumpMic.uid, isGuarded: true)
            tracker.handleDefaultInputChanged(uid: jumpMic.uid, isGuarded: true)
            check(tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Menu-selected guarded input must not be reverted as auto-fallback before it runs")

            // Switching output to an unguarded speaker must NOT clear the user's guarded input selection
            tracker.recordMenuOutputSelection(uid: builtInSpeakers.uid, isGuarded: false)
            tracker.handleDefaultOutputChanged(uid: builtInSpeakers.uid, isGuarded: false)
            check(tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Changing output must not clobber user-selected guarded input")

            // Pick in menu -> session runs -> session stops -> reverts and clears menu selection (#26)
            tracker.clearEndedSessionSuppressionForRunning([jumpMic.uid])
            check(tracker.recordInputSessionEnded(uid: jumpMic.uid, autoRevertOnDisconnect: true), "Menu-selected guarded input must revert once its session ends (#26)")
            check(!tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Ended session on menu-selected input must clear idle fallback suppression (#26)")

            // Pick in menu -> session runs -> session stops with autoRevertOnDisconnect == false -> stays suppressed until next run
            tracker.recordMenuInputSelection(uid: jumpMic.uid, isGuarded: true)
            tracker.handleDefaultInputChanged(uid: jumpMic.uid, isGuarded: true)
            tracker.clearEndedSessionSuppressionForRunning([jumpMic.uid])
            check(!tracker.recordInputSessionEnded(uid: jumpMic.uid, autoRevertOnDisconnect: false), "Menu-selected input with autoRevertOnDisconnect off must not revert on session end")
            check(tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Ended session with autoRevertOnDisconnect off must suppress idle fallback")
            tracker.clearEndedSessionSuppressionForRunning([jumpMic.uid])
            check(!tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Restarted input stream must clear ended-session suppression")

            // Switching input away externally clears a pending menu selection so subsequent auto-fallback is blocked again
            tracker.recordMenuInputSelection(uid: jumpMic.uid, isGuarded: true)
            tracker.handleDefaultInputChanged(uid: jumpMic.uid, isGuarded: true)
            tracker.handleDefaultInputChanged(uid: "BuiltInMicrophoneDevice", isGuarded: false)
            check(!tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Switching away to another mic must clear menu input selection")
            tracker.handleDefaultInputChanged(uid: jumpMic.uid, isGuarded: true)
            check(!tracker.shouldSuppressInputFallback(uid: jumpMic.uid), "Subsequent unrequested fallback to guarded mic must be blocked")

            // Output side: pick in menu -> stays suppressed before streaming -> session runs -> session stops -> reverts (#18 & #26)
            tracker.recordMenuOutputSelection(uid: jumpOut.uid, isGuarded: true)
            tracker.handleDefaultOutputChanged(uid: jumpOut.uid, isGuarded: true)
            check(tracker.shouldSuppressOutputFallback(uid: jumpOut.uid), "Menu-selected guarded output must not be reverted before streaming starts")
            tracker.clearEndedSessionSuppressionForRunning([jumpOut.uid])
            check(tracker.recordOutputSessionEnded(uid: jumpOut.uid, autoRevertOnDisconnect: true), "Menu-selected guarded output must revert once its session ends (#26)")
            check(!tracker.shouldSuppressOutputFallback(uid: jumpOut.uid), "Ended session on menu-selected output must clear idle fallback suppression (#26)")

            // Manual Switch to Preferred Audio clears menu selection
            tracker.recordMenuOutputSelection(uid: jumpOut.uid, isGuarded: true)
            tracker.handleDefaultOutputChanged(uid: jumpOut.uid, isGuarded: true)
            tracker.clearForManualRestore()
            check(!tracker.shouldSuppressOutputFallback(uid: jumpOut.uid), "Manual Switch to Preferred Audio must clear menu selection")

            // Stopped stream while default device was transiently nil still clears menu selection
            tracker.recordMenuOutputSelection(uid: jumpOut.uid, isGuarded: true)
            tracker.clearMenuSelectionsForStopped([jumpOut.uid])
            check(!tracker.shouldSuppressOutputFallback(uid: jumpOut.uid), "Stopped stream must clear matching menu selection")

            // Non-menu session end with autoRevertOnDisconnect == false suppresses idle fallback until stream restarts
            check(!tracker.recordOutputSessionEnded(uid: jumpOut.uid, autoRevertOnDisconnect: false), "Disabling autoRevertOnDisconnect must suppress session-end revert")
            check(tracker.shouldSuppressOutputFallback(uid: jumpOut.uid), "Ended session with autoRevertOnDisconnect off must stay suppressed while idle")
            tracker.clearEndedSessionSuppressionForRunning([jumpOut.uid])
            check(!tracker.shouldSuppressOutputFallback(uid: jumpOut.uid), "Restarted stream must clear ended-session suppression")
            check(tracker.recordOutputSessionEnded(uid: jumpOut.uid, autoRevertOnDisconnect: true), "Non-menu session end with autoRevertOnDisconnect on must revert")
        }

        // MARK: - Per-Channel Volume & Mute Property Resolution Tests (#19)
        do {
            check(
                VolumePropertyResolver.listenerElements(hasMain: true, hasChannel1: true, hasChannel2: true) == [kAudioObjectPropertyElementMain],
                "Devices with a main element property should attach only the main element listener"
            )
            check(
                VolumePropertyResolver.listenerElements(hasMain: false, hasChannel1: true, hasChannel2: true) == [1, 2],
                "Per-channel stereo devices without main element should attach listeners on channels 1 and 2"
            )
            check(
                VolumePropertyResolver.listenerElements(hasMain: false, hasChannel1: true, hasChannel2: false) == [1],
                "Mono per-channel devices without main element should attach listener on channel 1"
            )
            check(
                VolumePropertyResolver.listenerElements(hasMain: false, hasChannel1: false, hasChannel2: false).isEmpty,
                "Fixed-volume devices with no properties should attach zero listeners"
            )

            check(VolumePropertyResolver.resolveMute(mainMute: 1, channel1Mute: 0, channel2Mute: 0), "Non-zero main mute should resolve true")
            check(!VolumePropertyResolver.resolveMute(mainMute: 0, channel1Mute: 1, channel2Mute: 1), "Zero main mute should resolve false")
            check(VolumePropertyResolver.resolveMute(mainMute: nil, channel1Mute: 1, channel2Mute: 1), "Both stereo channels muted should resolve true")
            check(!VolumePropertyResolver.resolveMute(mainMute: nil, channel1Mute: 1, channel2Mute: 0), "Only left channel muted on stereo device should resolve false")
            check(VolumePropertyResolver.resolveMute(mainMute: nil, channel1Mute: 1, channel2Mute: nil), "Single readable channel muted should resolve true")
            check(!VolumePropertyResolver.resolveMute(mainMute: nil, channel1Mute: nil, channel2Mute: nil), "No mute properties should resolve false")
        }

        // MARK: - Menu Device Filtering Tests (#24)
        do {
            let jumpAudio = AudioDevice(id: 101, name: "Jump Desktop Audio", uid: "jump-audio", isInput: true, isOutput: true, isVirtual: true)
            let jumpMic = AudioDevice(id: 102, name: "Jump Desktop Microphone", uid: "jump-mic", isInput: true, isOutput: true, isVirtual: true)
            let speakers = AudioDevice(id: 103, name: "Mac mini Speakers", uid: "speakers", isInput: false, isOutput: true, isVirtual: false)
            let usbMic = AudioDevice(id: 104, name: "USB Microphone", uid: "usb-mic", isInput: true, isOutput: false, isVirtual: false)
            let devices = [jumpAudio, jumpMic, speakers, usbMic]

            let menuOutputs = DeviceListFilter.menuOutputs(from: devices)
            check(menuOutputs.map { $0.uid } == ["jump-audio", "speakers"], "menuOutputs should exclude Jump Desktop Microphone")

            let menuInputs = DeviceListFilter.menuInputs(from: devices)
            check(menuInputs.map { $0.uid } == ["jump-mic", "usb-mic"], "menuInputs should exclude Jump Desktop Audio")
        }

        // MARK: - Fallback Input Selection Tests (#25)
        do {
            let jumpMic = AudioDevice(id: 201, name: "Jump Desktop Microphone", uid: "jump-mic", isInput: true, isOutput: true, isVirtual: true)
            let usbMic = AudioDevice(id: 202, name: "USB Microphone", uid: "usb-mic", isInput: true, isOutput: false, isVirtual: false)
            let loopback = AudioDevice(id: 203, name: "Loopback Audio", uid: "loopback", isInput: true, isOutput: true, isVirtual: true)
            let inputs = [jumpMic, loopback, usbMic]

            let noPrefCandidates = FallbackSelector.orderedFallbackInputs(
                inputs: inputs,
                preferredInputUID: nil,
                guardedUIDs: ["jump-mic"],
                hiddenInputUIDs: []
            )
            check(noPrefCandidates.first?.uid == "usb-mic", "Without preferred input, fallback should pick unguarded visible non-virtual input first")
            check(!noPrefCandidates.contains(where: { $0.uid == "jump-mic" }), "Guarded Jump mic should not be in fallback candidates")

            let disconnectedPrefCandidates = FallbackSelector.orderedFallbackInputs(
                inputs: inputs,
                preferredInputUID: "missing-mic",
                guardedUIDs: ["jump-mic"],
                hiddenInputUIDs: []
            )
            check(disconnectedPrefCandidates.first?.uid == "usb-mic", "With disconnected preferred input, fallback should pick unguarded visible non-virtual input")
        }

        if failures > 0 {
            fputs("❌ \(failures) test(s) failed\n", stderr)
            exit(1)
        }
        print("✅ All AudioGuard unit tests passed")
    }
}
