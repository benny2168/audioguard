import Cocoa
import CoreAudio
import UserNotifications
import ServiceManagement

// MARK: - Audio Manager (CoreAudio Bridge)
class AudioManager {
    static let shared = AudioManager()
    
    var onDevicesChanged: [() -> Void] = []
    var onDefaultOutputChanged: [(AudioDevice?) -> Void] = []
    var onDefaultInputChanged: [(AudioDevice?) -> Void] = []
    var onVolumeChanged: [(VolumeState) -> Void] = []
    
    private var currentOutputID: AudioObjectID = 0
    private var attachedOutputListeners: [AudioObjectPropertyAddress] = []
    private var cachedDevices: [AudioDevice]?
    
    init() {
        setupListeners()
    }
    
    func getAllDevices() -> [AudioDevice] {
        if let cached = cachedDevices {
            return cached
        }
        var propertySize: UInt32 = 0
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &propertySize) == noErr else {
            return []
        }
        
        let count = Int(propertySize) / MemoryLayout<AudioObjectID>.size
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &propertySize, &ids) == noErr else {
            return []
        }
        
        var list: [AudioDevice] = []
        for id in ids {
            var nameAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceNameCFString,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var nameRef: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var devName = "Unknown Device"
            if AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &nameRef) == noErr, let ref = nameRef {
                devName = ref.takeRetainedValue() as String
            }
            
            var uidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceUID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var uidRef: Unmanaged<CFString>?
            var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var devUID = "\(id)"
            if AudioObjectGetPropertyData(id, &uidAddr, 0, nil, &uidSize, &uidRef) == noErr, let ref = uidRef {
                devUID = ref.takeRetainedValue() as String
            }
            
            // Transport Type / Virtual check
            var transportAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyTransportType,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var transport: UInt32 = 0
            var transportSize = UInt32(MemoryLayout<UInt32>.size)
            var isVirtual = AudioDevice.detectIsVirtual(name: devName, uid: devUID)
            if AudioObjectGetPropertyData(id, &transportAddr, 0, nil, &transportSize, &transport) == noErr {
                if transport == kAudioDeviceTransportTypeVirtual {
                    isVirtual = true
                }
            }
            
            // Check input streams
            var inputAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var inSize: UInt32 = 0
            let hasInput = AudioObjectGetPropertyDataSize(id, &inputAddr, 0, nil, &inSize) == noErr && inSize > 0
            
            // Check output streams
            var outputAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var outSize: UInt32 = 0
            let hasOutput = AudioObjectGetPropertyDataSize(id, &outputAddr, 0, nil, &outSize) == noErr && outSize > 0
            
            list.append(AudioDevice(id: id, name: devName, uid: devUID, isInput: hasInput, isOutput: hasOutput, isVirtual: isVirtual))
        }
        cachedDevices = list
        return list
    }
    
    func getDefaultOutputDevice() -> AudioDevice? {
        var devID = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr else {
            return nil
        }
        return getAllDevices().first { $0.id == devID }
    }
    
    func getDefaultInputDevice() -> AudioDevice? {
        var devID = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr else {
            return nil
        }
        return getAllDevices().first { $0.id == devID }
    }
    
    func setDefaultOutputDevice(uid: String) -> Bool {
        guard let device = getAllDevices().first(where: { $0.uid == uid && $0.isOutput }) else {
            return false
        }
        return setDefaultOutputDevice(id: device.id)
    }
    
    func setDefaultOutputDevice(id: AudioObjectID) -> Bool {
        var devID = id
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, size, &devID) == noErr
    }
    
    func setDefaultInputDevice(uid: String) -> Bool {
        guard let device = getAllDevices().first(where: { $0.uid == uid && $0.isInput }) else {
            return false
        }
        return setDefaultInputDevice(id: device.id)
    }
    
    func setDefaultInputDevice(id: AudioObjectID) -> Bool {
        var devID = id
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, size, &devID) == noErr
    }
    
    func isDeviceRunning(id: AudioObjectID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var isRunning: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &isRunning) == noErr {
            return isRunning != 0
        }
        return false
    }
    
    // MARK: - Volume Management
    func getVolume() -> VolumeState {
        guard let output = getDefaultOutputDevice() else {
            return VolumeState(volume: 1.0, isMuted: false, hasVolumeControl: false)
        }
        var vol: Float32 = 0.0
        var size = UInt32(MemoryLayout<Float32>.size)
        var hasVolumeControl = false

        let elements: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain, 1, 2]
        for element in elements {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(output.id, &addr) {
                var isSettable: DarwinBoolean = false
                let settableStatus = AudioObjectIsPropertySettable(output.id, &addr, &isSettable)
                if settableStatus == noErr && isSettable.boolValue &&
                   AudioObjectGetPropertyData(output.id, &addr, 0, nil, &size, &vol) == noErr {
                    hasVolumeControl = true
                    break
                }
            }
        }
        
        var mainMute: UInt32?
        var channel1Mute: UInt32?
        var channel2Mute: UInt32?
        var muteVal: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(output.id, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
            mainMute = muteVal
        } else {
            muteAddr.mElement = 1
            muteSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(output.id, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
                channel1Mute = muteVal
            }
            muteAddr.mElement = 2
            muteSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(output.id, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
                channel2Mute = muteVal
            }
        }
        let isMuted = VolumePropertyResolver.resolveMute(
            mainMute: mainMute,
            channel1Mute: channel1Mute,
            channel2Mute: channel2Mute
        )
        
        return VolumeState(
            volume: max(0.0, min(1.0, vol)),
            isMuted: isMuted,
            hasVolumeControl: hasVolumeControl
        )
    }
    
    func setVolume(_ volume: Float) {
        guard let output = getDefaultOutputDevice() else { return }
        var vol = max(0.0, min(1.0, volume))
        let size = UInt32(MemoryLayout<Float32>.size)
        
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectSetPropertyData(output.id, &addr, 0, nil, size, &vol) != noErr {
            addr.mElement = 1
            _ = AudioObjectSetPropertyData(output.id, &addr, 0, nil, size, &vol)
            addr.mElement = 2
            _ = AudioObjectSetPropertyData(output.id, &addr, 0, nil, size, &vol)
        }
        
        // Unmute if volume is increased above 0
        if vol > 0 && getVolume().isMuted {
            setMuted(false)
        }
    }
    
    func setMuted(_ muted: Bool) {
        guard let output = getDefaultOutputDevice() else { return }
        var muteValue: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectSetPropertyData(output.id, &addr, 0, nil, size, &muteValue) != noErr {
            addr.mElement = 1
            _ = AudioObjectSetPropertyData(output.id, &addr, 0, nil, size, &muteValue)
            addr.mElement = 2
            _ = AudioObjectSetPropertyData(output.id, &addr, 0, nil, size, &muteValue)
        }
    }
    
    private func setupListeners() {
        var defaultOutputAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultOutputAddr, DispatchQueue.main) { [weak self] _, _ in
            let outDev = self?.getDefaultOutputDevice()
            self?.attachOutputDeviceListeners(devID: outDev?.id ?? 0)
            self?.onDefaultOutputChanged.forEach { $0(outDev) }
        }
        
        var defaultInputAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultInputAddr, DispatchQueue.main) { [weak self] _, _ in
            let inDev = self?.getDefaultInputDevice()
            self?.onDefaultInputChanged.forEach { $0(inDev) }
        }
        
        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &devicesAddr, DispatchQueue.main) { [weak self] _, _ in
            self?.cachedDevices = nil
            self?.onDevicesChanged.forEach { $0() }
        }
        
        if let outDev = getDefaultOutputDevice() {
            attachOutputDeviceListeners(devID: outDev.id)
        }
    }
    
    private static let outputPropertyListenerProc: AudioObjectPropertyListenerProc = { _, _, _, clientData in
        guard let clientData = clientData else { return noErr }
        let manager = Unmanaged<AudioManager>.fromOpaque(clientData).takeUnretainedValue()
        DispatchQueue.main.async {
            let state = manager.getVolume()
            manager.onVolumeChanged.forEach { $0(state) }
        }
        return noErr
    }

    private func removeOutputDeviceListeners() {
        guard currentOutputID != 0 else { return }
        let clientData = Unmanaged.passUnretained(self).toOpaque()
        for var addr in attachedOutputListeners {
            AudioObjectRemovePropertyListener(currentOutputID, &addr, AudioManager.outputPropertyListenerProc, clientData)
        }
        attachedOutputListeners.removeAll()
        currentOutputID = 0
    }

    private func attachOutputDeviceListeners(devID: AudioObjectID) {
        removeOutputDeviceListeners()
        guard devID != 0 else { return }
        currentOutputID = devID
        let clientData = Unmanaged.passUnretained(self).toOpaque()

        for selector in [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute] {
            var mainAddr = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var ch1Addr = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 1
            )
            var ch2Addr = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 2
            )
            let elements = VolumePropertyResolver.listenerElements(
                hasMain: AudioObjectHasProperty(devID, &mainAddr),
                hasChannel1: AudioObjectHasProperty(devID, &ch1Addr),
                hasChannel2: AudioObjectHasProperty(devID, &ch2Addr)
            )
            for element in elements {
                var addr = AudioObjectPropertyAddress(
                    mSelector: selector,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: element
                )
                if AudioObjectAddPropertyListener(devID, &addr, AudioManager.outputPropertyListenerProc, clientData) == noErr {
                    attachedOutputListeners.append(addr)
                }
            }
        }
    }
}

// MARK: - iOS-Style Floating Volume HUD
class VolumeHUD {
    static let shared = VolumeHUD()
    private var window: NSPanel?
    private var fillView: NSView?
    private var iconView: NSImageView?
    private var labelView: NSTextField?
    private var dismissTimer: Timer?
    
    init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 230, height: 46),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        
        let visualEffect = NSVisualEffectView(frame: panel.contentView!.bounds)
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 23
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor
        visualEffect.layer?.borderWidth = 1.0
        
        // Icon
        let icon = NSImageView(frame: NSRect(x: 14, y: 13, width: 20, height: 20))
        icon.image = NSImage(systemSymbolName: "speaker.wave.3.fill", accessibilityDescription: nil)
        icon.contentTintColor = .white
        visualEffect.addSubview(icon)
        self.iconView = icon
        
        // Progress track
        let track = NSView(frame: NSRect(x: 42, y: 18, width: 125, height: 10))
        track.wantsLayer = true
        track.layer?.cornerRadius = 5
        track.layer?.masksToBounds = true
        track.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.25).cgColor
        
        let fill = NSView(frame: NSRect(x: 0, y: 0, width: 60, height: 10))
        fill.wantsLayer = true
        fill.layer?.cornerRadius = 5
        fill.layer?.backgroundColor = NSColor.white.cgColor
        track.addSubview(fill)
        self.fillView = fill
        visualEffect.addSubview(track)
        
        // Label
        let label = NSTextField(labelWithString: "50%")
        label.frame = NSRect(x: 173, y: 13, width: 48, height: 20)
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        visualEffect.addSubview(label)
        self.labelView = label
        
        panel.contentView = visualEffect
        self.window = panel
    }
    
    func show(volume: Float, isMuted: Bool) {
        guard AudioGuardEngine.shared.showVolumeHUD else { return }
        guard let panel = window, let screen = NSScreen.main else { return }
        
        let screenRect = screen.visibleFrame
        let panelX = screenRect.midX - 115
        let panelY = screenRect.maxY - 65
        panel.setFrameOrigin(NSPoint(x: panelX, y: panelY))
        
        let percent = Int(round(volume * 100))
        labelView?.stringValue = isMuted ? "Muted" : "\(percent)%"
        
        let trackWidth: CGFloat = 125
        let fillWidth = isMuted ? 0 : CGFloat(max(0.0, min(1.0, volume))) * trackWidth
        fillView?.frame = NSRect(x: 0, y: 0, width: fillWidth, height: 10)
        
        let symbolName: String
        if isMuted || volume == 0 {
            symbolName = "speaker.slash.fill"
        } else if volume < 0.33 {
            symbolName = "speaker.wave.1.fill"
        } else if volume < 0.66 {
            symbolName = "speaker.wave.2.fill"
        } else {
            symbolName = "speaker.wave.3.fill"
        }
        iconView?.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        
        panel.alphaValue = 1.0
        panel.orderFrontRegardless()
        
        dismissTimer?.invalidate()
        dismissTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                panel.animator().alphaValue = 0.0
            }, completionHandler: {
                panel.orderOut(nil)
            })
        }
    }
}

// MARK: - Controller & State Engine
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
            if !isRunning && blockVirtualAsFallback && !selectionTracker.shouldSuppressOutputFallback(uid: current.uid) {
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
        if !isRunning && blockVirtualAsFallback && !selectionTracker.shouldSuppressInputFallback(uid: current.uid) {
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
        guard let inputUID = preferredInputUID else { return }
        if AudioManager.shared.setDefaultInputDevice(uid: inputUID) {
            if showNotifications {
                let name = AudioManager.shared.getAllDevices().first(where: { $0.uid == inputUID })?.name ?? inputUID
                sendNotification(title: "Input Restored", body: "Switched back to \(name) (\(reason))")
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
        return Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.13"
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
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    let menu = NSMenu()
    private var volumeSlider: NSSlider?
    private var volumeLabel: NSTextField?
    private var muteButton: NSButton?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        
        setupStatusItem()
        AudioGuardEngine.shared.start()
        UpdateManager.shared.startPeriodicChecks()
        
        UpdateManager.shared.onUpdateStatusChanged = { [weak self] in
            self?.updateMenu()
        }
        
        AudioManager.shared.onDevicesChanged.append { [weak self] in
            self?.updateMenu()
        }
        AudioManager.shared.onDefaultOutputChanged.append { [weak self] _ in
            self?.updateMenu()
            self?.updateStatusIcon()
        }
        AudioManager.shared.onDefaultInputChanged.append { [weak self] _ in
            self?.updateMenu()
        }
        AudioManager.shared.onVolumeChanged.append { [weak self] state in
            self?.updateVolumeControls(state: state)
            self?.updateStatusIcon()
        }
        
        updateMenu()
        updateStatusIcon()
    }
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = menu
        updateStatusIcon()
    }
    
    func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let state = AudioManager.shared.getVolume()
        
        button.title = "" // Keep title completely clear of text (no " Remote" text in menu bar)
        
        let symbolName = VolumeDisplayHelper.statusSymbolName(for: state)
        button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "AudioGuard Sound Control")
    }
    
    @objc func updateMenu() {
        menu.removeAllItems()
        
        let currentOut = AudioManager.shared.getDefaultOutputDevice()
        let currentIn = AudioManager.shared.getDefaultInputDevice()
        let volumeState = AudioManager.shared.getVolume()
        let activeGuarded = AudioGuardEngine.shared.activeGuardedDeviceName
        
        // -------------------------------------------------------------
        // 0. DYNAMIC UPDATE BANNER (If New Version Available on GitHub)
        // -------------------------------------------------------------
        if let newVersion = UpdateManager.shared.availableUpdateVersion {
            let updateTitle = UpdateManager.shared.isUpdating
                ? "⏳ Installing AudioGuard v\(newVersion)..."
                : "🚀 Update Available: v\(newVersion) (Click to Install)"
            let updateItem = NSMenuItem(title: updateTitle, action: #selector(installUpdate), keyEquivalent: "")
            updateItem.target = self
            updateItem.isEnabled = !UpdateManager.shared.isUpdating
            menu.addItem(updateItem)
            menu.addItem(NSMenuItem.separator())
        }
        
        // -------------------------------------------------------------
        // 1. TOP ACTION: Switch to Preferred Audio Now (Command+R)
        // -------------------------------------------------------------
        let allDevices = AudioManager.shared.getAllDevices()
        let targetUID = AudioGuardEngine.shared.preferredOutputUID
        let targetDev = allDevices.first { $0.uid == targetUID && $0.isOutput }
        let preferredMissing = (targetUID != nil && targetDev == nil)
        let restoreTitle: String
        if let targetDev = targetDev {
            restoreTitle = "⚡ Switch to Preferred Audio (\(targetDev.name))"
        } else if let fallback = AudioGuardEngine.shared.fallbackOutputDevice(from: allDevices) {
            restoreTitle = preferredMissing
                ? "⚡ Switch to Fallback Audio (\(fallback.name) — Preferred disconnected)"
                : "⚡ Switch to Preferred Audio (\(fallback.name))"
        } else {
            restoreTitle = "⚡ Switch to Preferred Audio (Not Connected)"
        }
        let restoreItem = NSMenuItem(title: restoreTitle, action: #selector(restoreNow), keyEquivalent: "r")
        restoreItem.target = self
        menu.addItem(restoreItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 2. VOLUME CONTROL SLIDER (Interactive Menu Item)
        // -------------------------------------------------------------
        let volumeView = createVolumeControlView(state: volumeState)
        let volumeItem = NSMenuItem()
        volumeItem.view = volumeView
        menu.addItem(volumeItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 3. STATUS INDICATOR
        // -------------------------------------------------------------
        let statusTitle: String
        if let guarded = activeGuarded {
            if guarded.lowercased().contains("jump") {
                statusTitle = "🔵 Remote Desktop Session: \(guarded)"
            } else {
                statusTitle = "🔵 Active Guarded Session: \(guarded)"
            }
        } else if let cur = currentOut, AudioGuardEngine.shared.isGuarded(uid: cur.uid) {
            statusTitle = "🟡 Guarded Driver Active: \(cur.name)"
        } else if preferredMissing {
            statusTitle = "🟠 Preferred output not connected — pick one"
        } else if AudioGuardEngine.shared.guardedDeviceUIDs.isEmpty {
            statusTitle = "⚪ AudioGuard: No Drivers Guarded"
        } else {
            statusTitle = "🟢 AudioGuard: Active & Guarding"
        }
        let statusItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        menu.addItem(statusItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 4. OUTPUT DEVICES (Direct List for One-Click Switch)
        // -------------------------------------------------------------
        let outHeader = NSMenuItem(title: "OUTPUT DEVICES", action: nil, keyEquivalent: "")
        outHeader.isEnabled = false
        menu.addItem(outHeader)
        
        let outDevices = allDevices.filter { $0.isOutput }
        let visibleOutDevices = outDevices.filter { !AudioGuardEngine.shared.isHiddenOutput(uid: $0.uid) }
        
        for dev in visibleOutDevices {
            let isCurrent = dev.id == currentOut?.id
            let iconPrefix = dev.isVirtual ? "📡 " : "🔊 "
            let item = NSMenuItem(title: "\(iconPrefix)\(dev.name)", action: #selector(selectOutputDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            item.state = isCurrent ? .on : .off
            menu.addItem(item)
        }
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 5. INPUT DEVICES (Direct List for One-Click Switch)
        // -------------------------------------------------------------
        let inHeader = NSMenuItem(title: "INPUT DEVICES", action: nil, keyEquivalent: "")
        inHeader.isEnabled = false
        menu.addItem(inHeader)
        
        let inDevices = allDevices.filter { $0.isInput }
        let visibleInDevices = inDevices.filter { !AudioGuardEngine.shared.isHiddenInput(uid: $0.uid) }
        
        for dev in visibleInDevices {
            let isCurrent = dev.id == currentIn?.id
            let iconPrefix = dev.isVirtual ? "📡 " : "🎙️ "
            let item = NSMenuItem(title: "\(iconPrefix)\(dev.name)", action: #selector(selectInputDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            item.state = isCurrent ? .on : .off
            menu.addItem(item)
        }
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 6. PREFERRED FALLBACK SUBMENUS
        // -------------------------------------------------------------
        let prefOutMenu = NSMenu()
        let fallbackOutDevices = outDevices.filter { !AudioGuardEngine.shared.isHiddenOutput(uid: $0.uid) }
        let currentPrefOut = AudioGuardEngine.shared.preferredOutputUID
        for dev in fallbackOutDevices {
            let iconPrefix = dev.isVirtual ? "📡 " : "🔊 "
            let item = NSMenuItem(title: "\(iconPrefix)\(dev.name)", action: #selector(setPreferredOutput(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            if dev.uid == currentPrefOut { item.state = .on }
            prefOutMenu.addItem(item)
        }
        let prefOutMenuItem = NSMenuItem(title: "🎵 Preferred Fallback Output", action: nil, keyEquivalent: "")
        prefOutMenuItem.submenu = prefOutMenu
        menu.addItem(prefOutMenuItem)
        
        let prefInMenu = NSMenu()
        let fallbackInDevices = inDevices.filter { !AudioGuardEngine.shared.isHiddenInput(uid: $0.uid) }
        let currentPrefIn = AudioGuardEngine.shared.preferredInputUID
        for dev in fallbackInDevices {
            let iconPrefix = dev.isVirtual ? "📡 " : "🎙️ "
            let item = NSMenuItem(title: "\(iconPrefix)\(dev.name)", action: #selector(setPreferredInput(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            if dev.uid == currentPrefIn { item.state = .on }
            prefInMenu.addItem(item)
        }
        let prefInMenuItem = NSMenuItem(title: "🎙️ Preferred Fallback Input", action: nil, keyEquivalent: "")
        prefInMenuItem.submenu = prefInMenu
        menu.addItem(prefInMenuItem)
        
        // -------------------------------------------------------------
        // 7. GUARDED VIRTUAL DRIVERS & HIDDEN DEVICE FILTERING
        // -------------------------------------------------------------
        let virtualMenu = NSMenu()
        let virtualDevices = allDevices.filter { $0.isVirtual }
        for dev in virtualDevices {
            let isGuarded = AudioGuardEngine.shared.isGuarded(uid: dev.uid)
            let typeDesc = dev.isOutput && dev.isInput ? "(In/Out)" : (dev.isOutput ? "(Out)" : "(In)")
            let item = NSMenuItem(title: "\(dev.name) \(typeDesc)", action: #selector(toggleGuardedDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            item.state = isGuarded ? .on : .off
            virtualMenu.addItem(item)
        }
        let virtualMenuItem = NSMenuItem(title: "🛡️ Guarded Virtual Drivers", action: nil, keyEquivalent: "")
        virtualMenuItem.submenu = virtualMenu
        menu.addItem(virtualMenuItem)
        
        // Cascaded Submenu: Hidden Outputs
        let hiddenOutMenu = NSMenu()
        for dev in outDevices {
            let isHidden = AudioGuardEngine.shared.isHiddenOutput(uid: dev.uid)
            let iconPrefix = dev.isVirtual ? "📡 " : "🔊 "
            let item = NSMenuItem(title: "\(iconPrefix)\(dev.name)", action: #selector(toggleHiddenOutputDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            item.state = isHidden ? .on : .off
            hiddenOutMenu.addItem(item)
        }
        let hiddenOutMenuItem = NSMenuItem(title: "👁️‍🗨️ Hidden Outputs", action: nil, keyEquivalent: "")
        hiddenOutMenuItem.submenu = hiddenOutMenu
        menu.addItem(hiddenOutMenuItem)
        
        // Cascaded Submenu: Hidden Inputs
        let hiddenInMenu = NSMenu()
        for dev in inDevices {
            let isHidden = AudioGuardEngine.shared.isHiddenInput(uid: dev.uid)
            let iconPrefix = dev.isVirtual ? "📡 " : "🎙️ "
            let item = NSMenuItem(title: "\(iconPrefix)\(dev.name)", action: #selector(toggleHiddenInputDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dev.uid
            item.state = isHidden ? .on : .off
            hiddenInMenu.addItem(item)
        }
        let hiddenInMenuItem = NSMenuItem(title: "👁️‍🗨️ Hidden Inputs", action: nil, keyEquivalent: "")
        hiddenInMenuItem.submenu = hiddenInMenu
        menu.addItem(hiddenInMenuItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 8. AUTOMATION & BEHAVIOR SETTINGS
        // -------------------------------------------------------------
        let revertToggle = NSMenuItem(title: "Auto-Revert on App Disconnect", action: #selector(toggleAutoRevert), keyEquivalent: "")
        revertToggle.target = self
        revertToggle.state = AudioGuardEngine.shared.autoRevertOnDisconnect ? .on : .off
        menu.addItem(revertToggle)
        
        let blockToggle = NSMenuItem(title: "Block Guarded Drivers as Auto-Fallback", action: #selector(toggleBlockFallback), keyEquivalent: "")
        blockToggle.target = self
        blockToggle.state = AudioGuardEngine.shared.blockVirtualAsFallback ? .on : .off
        menu.addItem(blockToggle)
        
        let hudToggle = NSMenuItem(title: "Show iOS-Style Floating Volume HUD", action: #selector(toggleVolumeHUD), keyEquivalent: "")
        hudToggle.target = self
        hudToggle.state = AudioGuardEngine.shared.showVolumeHUD ? .on : .off
        menu.addItem(hudToggle)
        
        let notifToggle = NSMenuItem(title: "Show Notifications on Revert", action: #selector(toggleNotifications), keyEquivalent: "")
        notifToggle.target = self
        notifToggle.state = AudioGuardEngine.shared.showNotifications ? .on : .off
        menu.addItem(notifToggle)
        
        let launchToggle = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchToggle.target = self
        launchToggle.state = isLaunchAtLoginEnabled() ? .on : .off
        menu.addItem(launchToggle)
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 9. UPDATES & VERSION INFO
        // -------------------------------------------------------------
        let currentVer = UpdateManager.shared.currentVersion
        let checkTitle = UpdateManager.shared.isChecking ? "Checking for Updates..." : "Check for Updates..."
        let checkUpdateItem = NSMenuItem(title: checkTitle, action: #selector(manualCheckForUpdates), keyEquivalent: "")
        checkUpdateItem.target = self
        checkUpdateItem.isEnabled = !UpdateManager.shared.isChecking && !UpdateManager.shared.isUpdating
        menu.addItem(checkUpdateItem)
        
        let versionItem = NSMenuItem(title: "AudioGuard v\(currentVer)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // -------------------------------------------------------------
        // 10. QUIT
        // -------------------------------------------------------------
        let quitItem = NSMenuItem(title: "Quit AudioGuard", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }
    
    private func createVolumeControlView(state: VolumeState) -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 38))
        
        // Mute Button / Icon
        let muteBtn = NSButton(frame: NSRect(x: 12, y: 8, width: 24, height: 24))
        muteBtn.bezelStyle = .inline
        muteBtn.isBordered = false
        muteBtn.target = self
        muteBtn.action = #selector(toggleMute)
        muteBtn.isEnabled = state.hasVolumeControl
        let iconName = VolumeDisplayHelper.menuSymbolName(for: state)
        let muteLabel = state.hasVolumeControl ? (state.isMuted ? "Unmute" : "Mute") : "Fixed volume"
        muteBtn.image = NSImage(systemSymbolName: iconName, accessibilityDescription: muteLabel)
        muteBtn.setAccessibilityLabel(muteLabel)
        container.addSubview(muteBtn)
        self.muteButton = muteBtn
        
        // Slider
        let sliderValue = state.hasVolumeControl ? Double(state.volume) : 0.0
        let slider = NSSlider(value: sliderValue, minValue: 0.0, maxValue: 1.0, target: self, action: #selector(sliderChanged(_:)))
        slider.frame = state.hasVolumeControl
            ? NSRect(x: 42, y: 8, width: 175, height: 22)
            : NSRect(x: 42, y: 8, width: 140, height: 22)
        slider.isContinuous = true
        slider.isEnabled = state.hasVolumeControl
        slider.setAccessibilityLabel("Volume")
        container.addSubview(slider)
        self.volumeSlider = slider
        
        // Percentage / Fixed Volume Label
        let label = NSTextField(labelWithString: VolumeDisplayHelper.labelText(for: state))
        label.frame = state.hasVolumeControl
            ? NSRect(x: 222, y: 10, width: 50, height: 18)
            : NSRect(x: 188, y: 10, width: 84, height: 18)
        label.alignment = state.hasVolumeControl ? .left : .right
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        container.addSubview(label)
        self.volumeLabel = label
        
        return container
    }
    
    @objc func sliderChanged(_ sender: NSSlider) {
        let current = AudioManager.shared.getVolume()
        guard current.hasVolumeControl else { return }
        let val = Float(sender.doubleValue)
        AudioManager.shared.setVolume(val)
        let updated = AudioManager.shared.getVolume()
        updateVolumeControls(state: VolumeState(volume: val, isMuted: updated.isMuted, hasVolumeControl: updated.hasVolumeControl))
        updateStatusIcon()
    }
    
    @objc func toggleMute() {
        let state = AudioManager.shared.getVolume()
        guard state.hasVolumeControl else { return }
        AudioManager.shared.setMuted(!state.isMuted)
        updateMenu()
        updateStatusIcon()
    }
    
    func updateVolumeControls(state: VolumeState) {
        volumeSlider?.isEnabled = state.hasVolumeControl
        volumeSlider?.doubleValue = state.hasVolumeControl ? Double(state.volume) : 0.0
        volumeLabel?.stringValue = VolumeDisplayHelper.labelText(for: state)
        muteButton?.isEnabled = state.hasVolumeControl
        let iconName = VolumeDisplayHelper.menuSymbolName(for: state)
        let muteLabel = state.hasVolumeControl ? (state.isMuted ? "Unmute" : "Mute") : "Fixed volume"
        muteButton?.image = NSImage(systemSymbolName: iconName, accessibilityDescription: muteLabel)
        muteButton?.setAccessibilityLabel(muteLabel)
    }
    
    // MARK: - Actions
    @objc func selectOutputDevice(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.selectOutputDeviceFromMenu(uid: uid)
            updateMenu()
            updateStatusIcon()
        }
    }
    
    @objc func selectInputDevice(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.selectInputDeviceFromMenu(uid: uid)
            updateMenu()
        }
    }
    
    @objc func setPreferredOutput(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.preferredOutputUID = uid
            // If the user chooses this as preferred, unguard it automatically
            if AudioGuardEngine.shared.isGuarded(uid: uid) {
                AudioGuardEngine.shared.toggleGuarded(uid: uid)
            }
            updateMenu()
        }
    }
    
    @objc func setPreferredInput(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.preferredInputUID = uid
            if AudioGuardEngine.shared.isGuarded(uid: uid) {
                AudioGuardEngine.shared.toggleGuarded(uid: uid)
            }
            updateMenu()
        }
    }
    
    @objc func toggleGuardedDevice(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.toggleGuarded(uid: uid)
            updateMenu()
        }
    }
    
    @objc func toggleHiddenOutputDevice(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.toggleHiddenOutput(uid: uid)
            updateMenu()
        }
    }
    
    @objc func toggleHiddenInputDevice(_ sender: NSMenuItem) {
        if let uid = sender.representedObject as? String {
            AudioGuardEngine.shared.toggleHiddenInput(uid: uid)
            updateMenu()
        }
    }
    
    @objc func restoreNow() {
        AudioGuardEngine.shared.restorePreferredNow()
        updateMenu()
        updateStatusIcon()
    }
    
    @objc func installUpdate() {
        UpdateManager.shared.performUpdate()
        updateMenu()
    }
    
    @objc func manualCheckForUpdates() {
        UpdateManager.shared.checkForUpdates(silent: false)
        updateMenu()
    }
    
    @objc func toggleAutoRevert() {
        AudioGuardEngine.shared.autoRevertOnDisconnect.toggle()
        updateMenu()
    }
    
    @objc func toggleBlockFallback() {
        AudioGuardEngine.shared.blockVirtualAsFallback.toggle()
        updateMenu()
    }
    
    @objc func toggleVolumeHUD() {
        AudioGuardEngine.shared.showVolumeHUD.toggle()
        updateMenu()
    }
    
    @objc func toggleNotifications() {
        AudioGuardEngine.shared.showNotifications.toggle()
        updateMenu()
    }
    
    @objc func toggleLaunchAtLogin() {
        let newState = !isLaunchAtLoginEnabled()
        setLaunchAtLogin(enabled: newState)
        updateMenu()
    }
    
    private func isLaunchAtLoginEnabled() -> Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }
    
    private func setLaunchAtLogin(enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("Failed to toggle login item: \(error)")
            }
        }
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Main Entry Point
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
