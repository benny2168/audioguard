import Cocoa
import ServiceManagement
import UserNotifications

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
        var isOnPreferred = false
        if let targetDev = targetDev {
            if let currentOut = AudioManager.shared.getDefaultOutputDevice(), currentOut.uid == targetDev.uid {
                restoreTitle = "✓ On Preferred Audio (\(targetDev.name))"
                isOnPreferred = true
            } else {
                restoreTitle = "⚡ Switch to Preferred Audio (\(targetDev.name))"
            }
        } else if let fallback = AudioGuardEngine.shared.fallbackOutputDevice(from: allDevices) {
            restoreTitle = preferredMissing
                ? "⚡ Switch to Fallback Audio (\(fallback.name) — Preferred disconnected)"
                : "⚡ Switch to Preferred Audio (\(fallback.name))"
        } else {
            restoreTitle = "⚡ Switch to Preferred Audio (Not Connected)"
        }
        let restoreItem = NSMenuItem(
            title: restoreTitle,
            action: isOnPreferred ? nil : #selector(restoreNow),
            keyEquivalent: isOnPreferred ? "" : "r"
        )
        restoreItem.target = isOnPreferred ? nil : self
        restoreItem.isEnabled = !isOnPreferred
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
        
        let outDevices = DeviceListFilter.menuOutputs(from: allDevices)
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
        
        let inDevices = DeviceListFilter.menuInputs(from: allDevices)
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
        let noneInItem = NSMenuItem(title: "None", action: #selector(setPreferredInput(_:)), keyEquivalent: "")
        noneInItem.target = self
        noneInItem.representedObject = nil
        if currentPrefIn == nil { noneInItem.state = .on }
        prefInMenu.addItem(noneInItem)
        prefInMenu.addItem(NSMenuItem.separator())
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
        } else {
            AudioGuardEngine.shared.preferredInputUID = nil
        }
        updateMenu()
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
