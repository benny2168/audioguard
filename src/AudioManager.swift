import Cocoa
import CoreAudio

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
