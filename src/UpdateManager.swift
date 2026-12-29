import Cocoa
import UserNotifications

class UpdateManager {
    static let shared = UpdateManager()
    
    private var checkTimer: Timer?
    
    var onUpdateStatusChanged: (() -> Void)?
    
    private(set) var availableRelease: UpdateReleaseInfo? = nil
    var availableUpdateVersion: String? { availableRelease?.version }
    private(set) var isChecking: Bool = false
    private(set) var isUpdating: Bool = false
    private(set) var lastCheckTime: Date? = nil
    
    var currentVersion: String {
        return Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.16"
    }
    
    func startPeriodicChecks() {
        // Initial check 4 seconds after startup
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.checkForUpdates(silent: true)
        }
        
        // Periodic check every 15 minutes
        checkTimer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in
            self?.checkForUpdates(silent: true)
        }
    }
    
    func checkForUpdates(silent: Bool = false, completion: ((Bool, String?) -> Void)? = nil) {
        guard !isChecking && !isUpdating else { return }
        isChecking = true
        onUpdateStatusChanged?()
        
        fetchRemoteRelease { [weak self] release in
            guard let self = self else { return }
            
            DispatchQueue.main.async {
                self.isChecking = false
                self.lastCheckTime = Date()
                
                guard let remoteRelease = release else {
                    self.onUpdateStatusChanged?()
                    if !silent {
                        self.showErrorAlert(message: "Could not fetch release information from GitHub.")
                    }
                    completion?(false, nil)
                    return
                }
                
                let hasUpdate = self.isVersion(remoteRelease.version, newerThan: self.currentVersion)
                self.availableRelease = hasUpdate ? remoteRelease : nil
                self.onUpdateStatusChanged?()
                
                if hasUpdate {
                    if silent {
                        let lastNotified = UserDefaults.standard.string(forKey: UpdateNotificationPolicy.lastNotifiedVersionKey)
                        if UpdateNotificationPolicy.shouldNotify(
                            remoteVersion: remoteRelease.version,
                            currentVersion: self.currentVersion,
                            lastNotifiedVersion: lastNotified,
                            silent: true
                        ) {
                            UserDefaults.standard.set(remoteRelease.version, forKey: UpdateNotificationPolicy.lastNotifiedVersionKey)
                            self.sendNotification(
                                title: "AudioGuard Update Available",
                                body: "Version \(remoteRelease.version) is ready. Click the AudioGuard menu bar icon to install."
                            )
                        }
                    } else {
                        self.showUpdateAvailableAlert(newVersion: remoteRelease.version)
                    }
                } else {
                    if !silent {
                        self.showUpToDateAlert()
                    }
                }
                
                completion?(hasUpdate, remoteRelease.version)
            }
        }
    }
    
    private func fetchRemoteRelease(completion: @escaping (UpdateReleaseInfo?) -> Void) {
        let apiURL = URL(string: "https://api.github.com/repos/benny2168/audioguard/releases/latest")!
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
        request.setValue("AudioGuard-Updater", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 8.0
        
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            guard error == nil,
                  let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200,
                  let data = data,
                  let release = UpdateReleaseParser.parseLatestRelease(from: data) else {
                completion(nil)
                return
            }
            completion(release)
        }
        task.resume()
    }
    
    private func isVersion(_ remote: String, newerThan current: String) -> Bool {
        return VersionComparator.isVersion(remote, newerThan: current)
    }
    
    func performUpdate() {
        guard !isUpdating else { return }
        guard let release = availableRelease else {
            onUpdateStatusChanged?()
            showErrorAlert(title: "Update Failed", message: "No verified release information is available. Please check for updates again.")
            return
        }

        isUpdating = true
        onUpdateStatusChanged?()
        
        sendNotification(title: "Updating AudioGuard", body: "Installing v\(release.version)... AudioGuard will relaunch automatically.")
        
        // Download pinned release tarball + .sha256, verify integrity and Info.plist version before running install.sh
        let script = """
        set -euo pipefail
        TMPDIR=$(mktemp -d /tmp/audioguard_update.XXXXXX)
        trap 'rm -rf "$TMPDIR"' EXIT

        curl -fsSL "$TARBALL_URL" -o "$TMPDIR/release.tar.gz"
        curl -fsSL "$CHECKSUM_URL" -o "$TMPDIR/release.tar.gz.sha256"

        EXPECTED_SHA=$(awk '{print tolower($1)}' "$TMPDIR/release.tar.gz.sha256" | tr -d '[:space:]')
        if [[ ! "$EXPECTED_SHA" =~ ^[0-9a-f]{64}$ ]]; then
            echo "Invalid SHA-256 checksum file." >&2
            exit 1
        fi
        ACTUAL_SHA=$(shasum -a 256 "$TMPDIR/release.tar.gz" | awk '{print tolower($1)}')
        if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
            echo "SHA-256 checksum mismatch for release archive." >&2
            exit 1
        fi

        mkdir -p "$TMPDIR/src"
        tar -xzf "$TMPDIR/release.tar.gz" -C "$TMPDIR/src" --strip-components=1

        ACTUAL_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$TMPDIR/src/src/Info.plist" 2>/dev/null || true)
        if [[ "$ACTUAL_VERSION" != "$EXPECTED_VERSION" ]]; then
            echo "Version mismatch: expected $EXPECTED_VERSION, found ${ACTUAL_VERSION:-unknown}." >&2
            exit 1
        fi

        bash "$TMPDIR/src/install.sh"
        """

        let stderrPipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", script]

        var env = ProcessInfo.processInfo.environment
        env["TARBALL_URL"] = release.tarballURL.absoluteString
        env["CHECKSUM_URL"] = release.checksumURL.absoluteString
        env["EXPECTED_VERSION"] = release.version
        process.environment = env
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe

        process.terminationHandler = { [weak self] proc in
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isUpdating = false
                self.onUpdateStatusChanged?()

                if proc.terminationStatus != 0 {
                    let detail = errText.isEmpty
                        ? "Installer exited with status \(proc.terminationStatus)."
                        : String(errText.suffix(300))
                    self.showErrorAlert(
                        title: "Update Failed",
                        message: "Could not install AudioGuard v\(release.version).\n\n\(detail)"
                    )
                }
            }
        }
        
        do {
            try process.run()
        } catch {
            print("Failed to launch updater: \(error)")
            isUpdating = false
            onUpdateStatusChanged?()
            showErrorAlert(title: "Update Failed", message: "Could not run installer: \(error.localizedDescription)")
        }
    }
    
    private func showUpdateAvailableAlert(newVersion: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "AudioGuard Update Available"
        alert.informativeText = "A new version of AudioGuard (v\(newVersion)) is available!\n\nWould you like to install and relaunch now?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Install & Relaunch")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            self.performUpdate()
        }
    }
    
    private func showUpToDateAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "AudioGuard is Up to Date"
        alert.informativeText = "You are running the latest version (v\(currentVersion))."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    
    private func showErrorAlert(title: String = "Update Check Failed", message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    
    private func sendNotification(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request)
    }
}

// MARK: - Menu Bar App Delegate
