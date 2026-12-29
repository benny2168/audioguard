import Cocoa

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
