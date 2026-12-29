import Cocoa
import UserNotifications

class AudioGuardEngine {
    static let shared = AudioGuardEngine()
    private let defaults = UserDefaults.standard
    private var checkTimer: Timer?
    
    var lastNonVirtualOutputUID: String? {
        get { defaults.string(forKey: "lastNonVirtualOutputUID") }
        set { defaults.set(newValue, forKey: "lastNonVirtualOutputUID") }
    }
    
    var preferredOutputUID: String? {
        get { defaults.string(forKey: "preferredOutputUID") }
        set { defaults.set(newValue, forKey: "preferredOutputUID") }
    }
    
    var preferredInputUID: String? {
        get { defaults.string(forKey: "preferredInputUID") }
        set { defaults.set(newValue, forKey: "preferredInputUID") }
    }
    
    var autoRevertOnDisconnect: Bool {
        get { defaults.object(forKey: "autoRevertOnDisconnect") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoRevertOnDisconnect") }
    }
    
    var blockVirtualAsFallback: Bool {
        get { defaults.object(forKey: "blockVirtualAsFallback") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "blockVirtualAsFallback") }
    }
    
    var showVolumeHUD: Bool {
        get { defaults.object(forKey: "showVolumeHUD") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showVolumeHUD") }
    }
    
    var showNotifications: Bool {
        get { defaults.object(forKey: "showNotifications") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showNotifications") }
    }
    
    // Configurable set of guarded virtual device UIDs
    var guardedDeviceUIDs: Set<String> {
        get {
            if let array = defaults.stringArray(forKey: "guardedDeviceUIDs") {
                return Set(array)
            }
            return []
        }
        set {
            defaults.set(Array(newValue), forKey: "guardedDeviceUIDs")
        }
    }
    
    // Configurable set of hidden output device UIDs
    var hiddenOutputUIDs: Set<String> {
        get {
            if let array = defaults.stringArray(forKey: "hiddenOutputUIDs") {
                return Set(array)
            }
            return []
        }
        set {
            defaults.set(Array(newValue), forKey: "hiddenOutputUIDs")
        }
    }
    
    // Configurable set of hidden input device UIDs
    var hiddenInputUIDs: Set<String> {
        get {
            if let array = defaults.stringArray(forKey: "hiddenInputUIDs") {
                return Set(array)
            }
            return []
        }
        set {
            defaults.set(Array(newValue), forKey: "hiddenInputUIDs")
        }
    }
    
    func isHiddenOutput(uid: String) -> Bool {
        return hiddenOutputUIDs.contains(uid)
    }
    
    func toggleHiddenOutput(uid: String) {
        var current = hiddenOutputUIDs
        if current.contains(uid) {
            current.remove(uid)
        } else {
            current.insert(uid)
        }
        hiddenOutputUIDs = current
    }
    
    func isHiddenInput(uid: String) -> Bool {
        return hiddenInputUIDs.contains(uid)
    }
    
    func toggleHiddenInput(uid: String) {
        var current = hiddenInputUIDs
        if current.contains(uid) {
            current.remove(uid)
        } else {
            current.insert(uid)
        }
        hiddenInputUIDs = current
    }
    
    private(set) var activeGuardedDeviceName: String? = nil
    private var previouslyRunningGuardedUIDs: Set<String> = []
    private var selectionTracker = GuardedSelectionTracker()
    private var hasNotifiedNoFallbackOutput: Bool = false
    
    func start() {
        syncStartupDefaults()
        
        AudioManager.shared.onDevicesChanged.append { [weak self] in
            guard let self = self else { return }
            if self.defaults.object(forKey: "guardedDeviceUIDs") == nil || self.preferredOutputUID == nil {
                self.syncStartupDefaults()
            }
        }
        
        AudioManager.shared.onDefaultOutputChanged.append { [weak self] current in
            self?.handleDefaultOutputChange(current: current)
        }
        
        AudioManager.shared.onDefaultInputChanged.append { [weak self] current in
            self?.handleDefaultInputChange(current: current)
        }
        
        AudioManager.shared.onVolumeChanged.append { state in
            guard state.hasVolumeControl else { return }
            VolumeHUD.shared.show(volume: state.volume, isMuted: state.isMuted)
        }
        
        pollGuardedDevices()
        
        // Polling timer to watch running state of guarded virtual devices
        checkTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.pollGuardedDevices()
        }
    }
    
    private func syncStartupDefaults() {
        let allDevices = AudioManager.shared.getAllDevices()
        let resolved = StartupDefaultsResolver.resolve(
            StartupDefaultsInput(
                devices: allDevices,
                currentDefaultOutput: AudioManager.shared.getDefaultOutputDevice(),
                savedGuardedUIDs: defaults.stringArray(forKey: "guardedDeviceUIDs"),
                savedPreferredOutputUID: preferredOutputUID,
                savedLastNonVirtualOutputUID: lastNonVirtualOutputUID,
                hiddenOutputUIDs: hiddenOutputUIDs,
                hasCleanedUpGuardedDefaultsV131: defaults.bool(forKey: "hasCleanedUpGuardedDefaultsV131"),
                hasRepairedBrokenFirstRunV1310: defaults.bool(forKey: "hasRepairedBrokenFirstRunV1310")
            )
        )
        if let guarded = resolved.persistedGuardedUIDs {
            guardedDeviceUIDs = guarded
        } else {
            defaults.removeObject(forKey: "guardedDeviceUIDs")
        }
        preferredOutputUID = resolved.preferredOutputUID
        lastNonVirtualOutputUID = resolved.lastNonVirtualOutputUID
        defaults.set(resolved.hasCleanedUpGuardedDefaultsV131, forKey: "hasCleanedUpGuardedDefaultsV131")
        defaults.set(resolved.hasRepairedBrokenFirstRunV1310, forKey: "hasRepairedBrokenFirstRunV1310")
        if let repairNotice = resolved.repairedGuardedNotificationBody, showNotifications {
            sendNotification(title: "Guarded Drivers Updated", body: repairNotice)
        }
    }
    
    func isGuarded(uid: String) -> Bool {
        return guardedDeviceUIDs.contains(uid)
    }
    
    func toggleGuarded(uid: String) {
        selectionTracker.clearForGuardedToggle(uid: uid)
        var current = guardedDeviceUIDs
        if current.contains(uid) {
            current.remove(uid)
        } else {
            current.insert(uid)
        }
        guardedDeviceUIDs = current
    }

    func selectOutputDeviceFromMenu(uid: String) {
        selectionTracker.recordMenuOutputSelection(uid: uid, isGuarded: isGuarded(uid: uid))
        if !AudioManager.shared.setDefaultOutputDevice(uid: uid) {
            selectionTracker.clearMenuOutputSelectionIfMatching(uid: uid)
        }
    }

    func selectInputDeviceFromMenu(uid: String) {
        selectionTracker.recordMenuInputSelection(uid: uid, isGuarded: isGuarded(uid: uid))
        if !AudioManager.shared.setDefaultInputDevice(uid: uid) {
            selectionTracker.clearMenuInputSelectionIfMatching(uid: uid)
        }
    }

    func restorePreferredNow() {
        selectionTracker.clearForManualRestore()
        revertToPreferred(reason: "Manual switch triggered")
        if let inputUID = preferredInputUID {
            _ = AudioManager.shared.setDefaultInputDevice(uid: inputUID)
        }
    }
    
    private func pollGuardedDevices() {
        let allDevices = AudioManager.shared.getAllDevices()
        let guardedDevices = allDevices.filter { isGuarded(uid: $0.uid) }
        
        var currentlyRunning = Set<String>()
        var activeName: String? = nil
        
        for dev in guardedDevices {
            if AudioManager.shared.isDeviceRunning(id: dev.id) {
                currentlyRunning.insert(dev.uid)
                if activeName == nil {
                    activeName = dev.name
                }
            }
        }
        
        let previousRunning = previouslyRunningGuardedUIDs
        previouslyRunningGuardedUIDs = currentlyRunning
        activeGuardedDeviceName = activeName
        // If a suppressed device started running again, clear its ended-session suppression so future disconnects are handled cleanly
        selectionTracker.clearEndedSessionSuppressionForRunning(currentlyRunning)
        
        let currentDefault = AudioManager.shared.getDefaultOutputDevice()
        let currentDefaultIsGuarded = currentDefault != nil && isGuarded(uid: currentDefault!.uid)
        
        // Case 1: A guarded virtual app just stopped running its stream
        let stoppedUIDs = previousRunning.subtracting(currentlyRunning)
        var handledOutputStop = false
        if !stoppedUIDs.isEmpty && currentDefaultIsGuarded {
            if let currentUID = currentDefault?.uid, stoppedUIDs.contains(currentUID) {
                if selectionTracker.recordOutputSessionEnded(uid: currentUID, autoRevertOnDisconnect: autoRevertOnDisconnect) {
                    revertToPreferred(reason: "\(currentDefault?.name ?? "Remote app") session ended")
                }
                handledOutputStop = true
            }
        }
        
        // Case 2: Default output is a guarded virtual driver that is NOT actively running
        if !handledOutputStop && currentDefaultIsGuarded && blockVirtualAsFallback {
            if let cur = currentDefault,
               !currentlyRunning.contains(cur.uid),
               !selectionTracker.shouldSuppressOutputFallback(uid: cur.uid) {
                revertToPreferred(reason: "Guarded driver \(cur.name) was idle")
            }
        }
        
        // Same guard for default input device
        if let currentInput = AudioManager.shared.getDefaultInputDevice(), isGuarded(uid: currentInput.uid) {
            if !stoppedUIDs.isEmpty && stoppedUIDs.contains(currentInput.uid) {
                if selectionTracker.recordInputSessionEnded(uid: currentInput.uid, autoRevertOnDisconnect: autoRevertOnDisconnect) {
                    revertInputToPreferred(reason: "\(currentInput.name) session ended")
                }
            } else if blockVirtualAsFallback &&
                      !currentlyRunning.contains(currentInput.uid) &&
                      !selectionTracker.shouldSuppressInputFallback(uid: currentInput.uid) {
                revertInputToPreferred(reason: "Guarded driver \(currentInput.name) was idle")
            }
        }
        if !stoppedUIDs.isEmpty {
            selectionTracker.clearMenuSelectionsForStopped(stoppedUIDs)
        }
    }
    
    private func handleDefaultOutputChange(current: AudioDevice?) {
        guard let current = current else { return }
        let guarded = isGuarded(uid: current.uid)
        selectionTracker.handleDefaultOutputChanged(uid: current.uid, isGuarded: guarded)
        
        if !guarded {
            if !current.isVirtual && !current.isDefaultGuardedDriver {
                lastNonVirtualOutputUID = current.uid
            }
        } else {
            let isRunning = AudioManager.shared.isDeviceRunning(id: current.id)
            if isRunning {
                previouslyRunningGuardedUIDs.insert(current.uid)
                selectionTracker.clearEndedSessionSuppressionForRunning([current.uid])
            } else if blockVirtualAsFallback && !selectionTracker.shouldSuppressOutputFallback(uid: current.uid) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    guard let self = self else { return }
                    guard let latest = AudioManager.shared.getDefaultOutputDevice(),
                          latest.uid == current.uid,
                          !AudioManager.shared.isDeviceRunning(id: latest.id),
                          !self.selectionTracker.shouldSuppressOutputFallback(uid: latest.uid),
                          self.blockVirtualAsFallback else { return }
                    self.revertToPreferred(reason: "Prevented \(latest.name) auto-fallback")
                }
            }
        }
    }
    
    private func handleDefaultInputChange(current: AudioDevice?) {
        guard let current = current else { return }
        let guarded = isGuarded(uid: current.uid)
        selectionTracker.handleDefaultInputChanged(uid: current.uid, isGuarded: guarded)
        guard guarded else { return }
        let isRunning = AudioManager.shared.isDeviceRunning(id: current.id)
        if isRunning {
            previouslyRunningGuardedUIDs.insert(current.uid)
            selectionTracker.clearEndedSessionSuppressionForRunning([current.uid])
        } else if blockVirtualAsFallback && !selectionTracker.shouldSuppressInputFallback(uid: current.uid) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self = self else { return }
                guard let latest = AudioManager.shared.getDefaultInputDevice(),
                      latest.uid == current.uid,
                      !AudioManager.shared.isDeviceRunning(id: latest.id),
                      !self.selectionTracker.shouldSuppressInputFallback(uid: latest.uid),
                      self.blockVirtualAsFallback else { return }
                self.revertInputToPreferred(reason: "Prevented \(latest.name) auto-fallback")
            }
        }
    }
    
    func revertInputToPreferred(reason: String) {
        let inputs = AudioManager.shared.getAllDevices().filter { $0.isInput }
        let candidates = FallbackSelector.orderedFallbackInputs(
            inputs: inputs,
            preferredInputUID: preferredInputUID,
            guardedUIDs: guardedDeviceUIDs,
            hiddenInputUIDs: hiddenInputUIDs
        )
        
        for candidate in candidates {
            if AudioManager.shared.setDefaultInputDevice(uid: candidate.uid) {
                if showNotifications {
                    let usedFallback = (preferredInputUID != nil && candidate.uid != preferredInputUID)
                    let suffix = usedFallback ? " — preferred input not connected" : ""
                    sendNotification(title: "Input Restored", body: "Switched back to \(candidate.name) (\(reason)\(suffix))")
                }
                return
            }
        }
    }
    
    func fallbackOutputDevice(from allDevices: [AudioDevice]? = nil) -> AudioDevice? {
        let devices = allDevices ?? AudioManager.shared.getAllDevices()
        let outputs = devices.filter { $0.isOutput }
        return FallbackSelector.orderedFallbackOutputs(
            outputs: outputs,
            preferredOutputUID: preferredOutputUID,
            lastNonVirtualOutputUID: lastNonVirtualOutputUID,
            guardedUIDs: guardedDeviceUIDs,
            hiddenOutputUIDs: hiddenOutputUIDs
        ).first
    }
    
    func revertToPreferred(reason: String) {
        let allDevices = AudioManager.shared.getAllDevices()
        let outputs = allDevices.filter { $0.isOutput }
        let candidates = FallbackSelector.orderedFallbackOutputs(
            outputs: outputs,
            preferredOutputUID: preferredOutputUID,
            lastNonVirtualOutputUID: lastNonVirtualOutputUID,
            guardedUIDs: guardedDeviceUIDs,
            hiddenOutputUIDs: hiddenOutputUIDs
        )
        
        for candidate in candidates {
            if AudioManager.shared.setDefaultOutputDevice(uid: candidate.uid) {
                hasNotifiedNoFallbackOutput = false
                if showNotifications {
                    let usedFallback = (preferredOutputUID != nil && candidate.uid != preferredOutputUID)
                    let suffix = usedFallback ? " — preferred output not connected" : ""
                    sendNotification(title: "Audio Restored", body: "Switched back to \(candidate.name) (\(reason)\(suffix))")
                }
                return
            }
        }
        
        if !hasNotifiedNoFallbackOutput && showNotifications {
            hasNotifiedNoFallbackOutput = true
            sendNotification(title: "No Output Available", body: "Preferred output is disconnected and no fallback output could be set (\(reason)).")
        }
    }
    
    private func sendNotification(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .none
        
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request)
    }
}

// MARK: - Auto-Update Manager
