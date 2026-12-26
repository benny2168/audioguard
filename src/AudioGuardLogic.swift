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
