import Foundation
import CoreAudio

// MARK: - Audio Device Model
struct AudioDevice: Identifiable, Hashable {
    let id: AudioObjectID
    let name: String
    let uid: String
    let isInput: Bool
    let isOutput: Bool
    let isVirtual: Bool

    /// True when this device is a remote desktop streaming driver guarded by default on new installs.
    var isDefaultGuardedDriver: Bool {
        AudioDevice.isDefaultGuardedDriver(name: name, uid: uid)
    }

    /// Detects whether an audio device is a remote desktop streaming driver that should be guarded by default.
    static func isDefaultGuardedDriver(name: String, uid: String) -> Bool {
        let n = name.lowercased()
        let u = uid.lowercased()
        return u.contains("jump") || n.contains("jump")
    }

    /// Detects whether an audio device is a virtual/conferencing driver by name or UID.
    static func detectIsVirtual(name: String, uid: String) -> Bool {
        let n = name.lowercased()
        let u = uid.lowercased()
        return u.contains("jump") || u.contains("teams") || u.contains("zoom") ||
               u.contains("loopback") || u.contains("blackhole") || u.contains("soundflower") ||
               u.contains("parrot") || u.contains("null") ||
               n.contains("jump desktop") || n.contains("microsoft teams") ||
               n.contains("zoom") || n.contains("virtual") || n.contains("loopback") ||
               n.contains("blackhole") || n.contains("soundflower") || n.contains("parrot")
    }
}

// MARK: - Version Comparison
enum VersionComparator {
    /// Returns true when `remote` is strictly newer than `current` using dot-separated numeric parts.
    static func isVersion(_ remote: String, newerThan current: String) -> Bool {
        let rParts = remote.split(separator: ".").compactMap { Int($0) }
        let cParts = current.split(separator: ".").compactMap { Int($0) }

        let maxLen = max(rParts.count, cParts.count)
        for i in 0..<maxLen {
            let r = i < rParts.count ? rParts[i] : 0
            let c = i < cParts.count ? cParts[i] : 0
            if r > c { return true }
            if r < c { return false }
        }
        return false
    }
}

// MARK: - Fallback Output Selection
enum FallbackSelector {
    /// Orders candidate fallback output devices by priority:
    /// 1. Preferred output UID (even if virtual/hidden)
    /// 2. Last non-virtual output UID (if unguarded and visible)
    /// 3. Any unguarded, visible, non-virtual output
    /// 4. Any unguarded, visible output (e.g. Loopback)
    /// 5. Any unguarded output (last resort)
    static func orderedFallbackOutputs(
        outputs: [AudioDevice],
        preferredOutputUID: String?,
        lastNonVirtualOutputUID: String?,
        guardedUIDs: Set<String>,
        hiddenOutputUIDs: Set<String>
    ) -> [AudioDevice] {
        var candidates: [AudioDevice] = []
        var seenUIDs = Set<String>()

        func addCandidate(_ device: AudioDevice?) {
            guard let dev = device, !seenUIDs.contains(dev.uid) else { return }
            seenUIDs.insert(dev.uid)
            candidates.append(device!)
        }

        let isGuarded: (AudioDevice) -> Bool = { guardedUIDs.contains($0.uid) }
        let isHidden: (AudioDevice) -> Bool = { hiddenOutputUIDs.contains($0.uid) }

        if let prefUID = preferredOutputUID {
            addCandidate(outputs.first(where: { $0.uid == prefUID }))
        }
        if let lastUID = lastNonVirtualOutputUID {
            addCandidate(outputs.first(where: { $0.uid == lastUID && !isGuarded($0) && !isHidden($0) }))
        }
        outputs.filter { !isGuarded($0) && !isHidden($0) && !$0.isVirtual }.forEach(addCandidate)
        outputs.filter { !isGuarded($0) && !isHidden($0) }.forEach(addCandidate)
        outputs.filter { !isGuarded($0) }.forEach(addCandidate)

        return candidates
    }
}

// MARK: - Startup Defaults Resolution
struct StartupDefaultsInput {
    let devices: [AudioDevice]
    let currentDefaultOutput: AudioDevice?
    let savedGuardedUIDs: [String]?
    let savedPreferredOutputUID: String?
    let savedLastNonVirtualOutputUID: String?
    let hiddenOutputUIDs: Set<String>
    let hasCleanedUpGuardedDefaultsV131: Bool
    let hasRepairedBrokenFirstRunV1310: Bool
}

struct StartupDefaultsOutput: Equatable {
    /// Guarded UIDs to persist (`nil` keeps the `UserDefaults` key unset when no Jump drivers exist yet).
    let persistedGuardedUIDs: Set<String>?
    let preferredOutputUID: String?
    let lastNonVirtualOutputUID: String?
    let hasCleanedUpGuardedDefaultsV131: Bool
    let hasRepairedBrokenFirstRunV1310: Bool

    var activeGuardedUIDs: Set<String> {
        persistedGuardedUIDs ?? []
    }
}

enum StartupDefaultsResolver {
    /// Selects a safe real (non-virtual, unguarded, non-Jump) initial `preferredOutputUID`:
    /// 1. Current default output, when it is a real unguarded output
    /// 2. Built-in speakers (`BuiltInSpeakerDevice` or built-in speaker output)
    /// 3. First real unguarded output
    /// Never returns a virtual or Jump driver.
    static func selectInitialPreferredOutput(
        devices: [AudioDevice],
        currentDefaultOutput: AudioDevice?,
        guardedUIDs: Set<String>,
        hiddenOutputUIDs: Set<String> = []
    ) -> AudioDevice? {
        let realOutputs = devices.filter { dev in
            dev.isOutput &&
            !dev.isVirtual &&
            !guardedUIDs.contains(dev.uid) &&
            !dev.isDefaultGuardedDriver
        }
        guard !realOutputs.isEmpty else { return nil }

        let visibleRealOutputs = realOutputs.filter { !hiddenOutputUIDs.contains($0.uid) }
        let pool = visibleRealOutputs.isEmpty ? realOutputs : visibleRealOutputs

        if let current = currentDefaultOutput,
           let matchedCurrent = pool.first(where: { $0.uid == current.uid }) {
            return matchedCurrent
        }

        if let exactBuiltIn = pool.first(where: { $0.uid == "BuiltInSpeakerDevice" }) {
            return exactBuiltIn
        }

        if let namedSpeaker = pool.first(where: {
            let u = $0.uid.lowercased()
            let n = $0.name.lowercased()
            return u.contains("builtinspeaker") || n.contains("speakers") || n.contains("built-in speaker")
        }) {
            return namedSpeaker
        }

        return pool.first
    }

    static func resolve(_ input: StartupDefaultsInput) -> StartupDefaultsOutput {
        let deviceByUID = Dictionary(input.devices.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        let defaultGuarded = Set(
            input.devices
                .filter { $0.isDefaultGuardedDriver }
                .map { $0.uid }
        )

        let persistedGuarded: Set<String>?
        if let saved = input.savedGuardedUIDs {
            var current = Set(saved)
            if !input.hasCleanedUpGuardedDefaultsV131 {
                // Legacy pre-v1.3.1 cleanup: keep only remote desktop streaming drivers
                current = current.filter { uid in
                    let name = deviceByUID[uid]?.name ?? ""
                    return AudioDevice.isDefaultGuardedDriver(name: name, uid: uid)
                }
            }
            if !input.hasRepairedBrokenFirstRunV1310 && current.isEmpty {
                // One-time repair for v1.3.1–v1.3.9 installs where migration saved `[]` before first-run seeding
                persistedGuarded = defaultGuarded.isEmpty ? nil : defaultGuarded
            } else {
                persistedGuarded = current
            }
        } else {
            // First run: guard installed Jump drivers by default; leave key unset if none exist yet
            persistedGuarded = defaultGuarded.isEmpty ? nil : defaultGuarded
        }

        let activeGuarded = persistedGuarded ?? []

        func isVirtualOrGuarded(_ uid: String) -> Bool {
            if activeGuarded.contains(uid) { return true }
            let dev = deviceByUID[uid]
            if AudioDevice.isDefaultGuardedDriver(name: dev?.name ?? "", uid: uid) { return true }
            if dev?.isVirtual == true { return true }
            return false
        }

        var preferredUID = input.savedPreferredOutputUID
        if !input.hasRepairedBrokenFirstRunV1310, let pref = preferredUID {
            let dev = deviceByUID[pref]
            if activeGuarded.contains(pref) || AudioDevice.isDefaultGuardedDriver(name: dev?.name ?? "", uid: pref) {
                preferredUID = nil
            }
        }

        var lastNonVirtualUID = input.savedLastNonVirtualOutputUID
        if !input.hasRepairedBrokenFirstRunV1310, let last = lastNonVirtualUID, isVirtualOrGuarded(last) {
            lastNonVirtualUID = nil
        }

        if preferredUID == nil {
            if let initial = selectInitialPreferredOutput(
                devices: input.devices,
                currentDefaultOutput: input.currentDefaultOutput,
                guardedUIDs: activeGuarded,
                hiddenOutputUIDs: input.hiddenOutputUIDs
            ) {
                preferredUID = initial.uid
                if lastNonVirtualUID == nil {
                    lastNonVirtualUID = initial.uid
                }
            }
        } else if lastNonVirtualUID == nil {
            if let pref = preferredUID, !isVirtualOrGuarded(pref) {
                lastNonVirtualUID = pref
            } else if let initial = selectInitialPreferredOutput(
                devices: input.devices,
                currentDefaultOutput: input.currentDefaultOutput,
                guardedUIDs: activeGuarded,
                hiddenOutputUIDs: input.hiddenOutputUIDs
            ) {
                lastNonVirtualUID = initial.uid
            }
        }

        return StartupDefaultsOutput(
            persistedGuardedUIDs: persistedGuarded,
            preferredOutputUID: preferredUID,
            lastNonVirtualOutputUID: lastNonVirtualUID,
            hasCleanedUpGuardedDefaultsV131: true,
            hasRepairedBrokenFirstRunV1310: true
        )
    }
}

// MARK: - Release Metadata & Integrity Parsing
struct UpdateReleaseInfo: Equatable {
    let tagName: String
    let version: String
    let tarballURL: URL
    let checksumURL: URL
}

enum UpdateReleaseParser {
    /// Parses a GitHub `/releases/latest` JSON payload into a pinned release with tarball and SHA-256 asset URLs.
    static func parseLatestRelease(from data: Data) -> UpdateReleaseInfo? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if (json["draft"] as? Bool) == true || (json["prerelease"] as? Bool) == true {
            return nil
        }
        guard let rawTag = json["tag_name"] as? String else {
            return nil
        }
        let tagName = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tagName.isEmpty else { return nil }

        let version = tagName.hasPrefix("v") || tagName.hasPrefix("V")
            ? String(tagName.dropFirst())
            : tagName
        guard !version.isEmpty,
              version.split(separator: ".").allSatisfy({ Int($0) != nil }) else {
            return nil
        }

        guard let assets = json["assets"] as? [[String: Any]] else {
            return nil
        }

        var tarballURL: URL?
        var tarballName: String?
        var checksumURL: URL?

        for asset in assets {
            guard let name = asset["name"] as? String,
                  let urlStr = asset["browser_download_url"] as? String,
                  let url = URL(string: urlStr),
                  url.scheme?.lowercased() == "https" else {
                continue
            }
            if name.hasSuffix(".tar.gz") && tarballURL == nil {
                tarballURL = url
                tarballName = name
            } else if name.hasSuffix(".tar.gz.sha256") && checksumURL == nil {
                checksumURL = url
            }
        }

        // Prefer exact `<tarballName>.sha256` match if multiple assets exist
        if let tName = tarballName {
            for asset in assets {
                if let name = asset["name"] as? String,
                   name == "\(tName).sha256",
                   let urlStr = asset["browser_download_url"] as? String,
                   let url = URL(string: urlStr),
                   url.scheme?.lowercased() == "https" {
                    checksumURL = url
                    break
                }
            }
        }

        guard let finalTarballURL = tarballURL, let finalChecksumURL = checksumURL else {
            return nil
        }

        return UpdateReleaseInfo(
            tagName: tagName,
            version: version,
            tarballURL: finalTarballURL,
            checksumURL: finalChecksumURL
        )
    }

    /// Extracts a 64-character lowercase hex SHA-256 digest from `shasum -a 256` output.
    static func parseSHA256(from text: String) -> String? {
        let token = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .first
            .map { String($0).lowercased() }

        guard let hex = token, hex.count == 64 else { return nil }
        let isHex = hex.unicodeScalars.allSatisfy {
            ($0 >= "0" && $0 <= "9") || ($0 >= "a" && $0 <= "f")
        }
        return isHex ? hex : nil
    }
}

// MARK: - Volume State & Display
struct VolumeState: Equatable {
    let volume: Float
    let isMuted: Bool
    let hasVolumeControl: Bool
}

enum VolumeDisplayHelper {
    static func statusSymbolName(for state: VolumeState) -> String {
        if state.isMuted {
            return "speaker.slash.fill"
        }
        if !state.hasVolumeControl {
            return "speaker.fill"
        }
        if state.volume == 0 {
            return "speaker.slash.fill"
        }
        if state.volume < 0.33 {
            return "speaker.wave.1.fill"
        }
        if state.volume < 0.66 {
            return "speaker.wave.2.fill"
        }
        return "speaker.wave.3.fill"
    }

    static func menuSymbolName(for state: VolumeState) -> String {
        if state.isMuted {
            return "speaker.slash.fill"
        }
        if !state.hasVolumeControl {
            return "speaker.fill"
        }
        return state.volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"
    }

    static func labelText(for state: VolumeState) -> String {
        if !state.hasVolumeControl {
            return "Fixed volume"
        }
        if state.isMuted {
            return "Muted"
        }
        return "\(Int(round(state.volume * 100)))%"
    }
}

// MARK: - Update Notification Policy
enum UpdateNotificationPolicy {
    static let lastNotifiedVersionKey = "lastNotifiedUpdateVersion"

    /// Returns true only when a silent check finds a newer remote version that hasn't been notified yet.
    static func shouldNotify(
        remoteVersion: String,
        currentVersion: String,
        lastNotifiedVersion: String?,
        silent: Bool
    ) -> Bool {
        guard silent else { return false }
        guard VersionComparator.isVersion(remoteVersion, newerThan: currentVersion) else { return false }
        return lastNotifiedVersion != remoteVersion
    }
}
