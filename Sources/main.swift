import AppKit
import SwiftUI

/// 不拦鼠标，点它等于点菜单栏按钮
final class IconView: NSView { let ham = HamsterLayer(); override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; ham.frame = bounds; ham.contentsGravity = .resizeAspect; layer!.addSublayer(ham) }
    required init?(coder: NSCoder) { fatalError() } }
final class GlassPanel: NSPanel { override var canBecomeKey: Bool { true } }

@MainActor final class App: NSObject, NSApplicationDelegate {
    let server = Server(); var item: NSStatusItem!, panel: GlassPanel!, icon = IconView(frame: .init(x: 0, y: 0, width: 24, height: 24)), watch: Any?
    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let b = item.button!; b.image = NSImage(size: .init(width: 24, height: 22)); b.imagePosition = .imageLeft; b.wantsLayer = true
        b.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium); b.title = "–"; b.target = self; b.action = #selector(toggle); b.toolTip = "仓鼠服务器监控"
        b.addSubview(icon); place()

        let host = NSHostingView(rootView: Panel(server: server) { [weak self] in self?.hide() } resized: { [weak self] z in DispatchQueue.main.async { self?.fit(z) } }); host.sizingOptions = [.intrinsicContentSize]
        panel = GlassPanel(contentRect: .init(x: 0, y: 0, width: 340, height: 600), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.level = .popUpMenu; panel.hasShadow = true; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.isReleasedWhenClosed = false; panel.hidesOnDeactivate = false
        let v = NSVisualEffectView(); v.material = .hudWindow; v.state = .active; v.blendingMode = .behindWindow
        let mask = NSImage(size: .init(width: 45, height: 45), flipped: false) { NSBezierPath(roundedRect: $0, xRadius: 22, yRadius: 22).fill(); return true }
        mask.capInsets = .init(top: 22, left: 22, bottom: 22, right: 22); mask.resizingMode = .stretch; v.maskImage = mask
        host.translatesAutoresizingMaskIntoConstraints = false; v.addSubview(host)
        NSLayoutConstraint.activate([host.topAnchor.constraint(equalTo: v.topAnchor), host.leadingAnchor.constraint(equalTo: v.leadingAnchor), host.trailingAnchor.constraint(equalTo: v.trailingAnchor)])
        panel.contentView = v
        if UserDefaults.standard.bool(forKey: "light") { panel.appearance = NSAppearance(named: .aqua) }
        NotificationCenter.default.addObserver(self, selector: #selector(anchor), name: NSWindow.didResizeNotification, object: panel)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        server.onUpdate = { [weak self] in self?.update() }; update(); server.restart()
        if CommandLine.arguments.contains("--open") || server.host.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.show() } }
    }
    /// 菜单栏太挤时（尤其有刘海的 Mac），系统会把图标藏起来
    var hidden: Bool { guard let w = item.button?.window else { return true }; return !w.occlusionState.contains(.visible) }
    /// 再次双击应用：直接弹出面板，图标被藏也能用
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows f: Bool) -> Bool { if !panel.isVisible { show() }; return false }
    /// 窗口跟着内容变高变矮，上边不动
    func fit(_ z: CGSize) { let f = panel.frame; if abs(f.height - z.height) > 0.5 { panel.setFrame(.init(x: f.minX, y: f.maxY - z.height, width: 340, height: z.height), display: true); panel.invalidateShadow(); anchor() } }
    @objc func woke() { server.restart() }
    func place() { let b = item.button!; icon.frame = CGRect(x: 5, y: (b.bounds.height - 24) / 2, width: 24, height: 24) }
    func update() {
        let s = server.stats, m = mood(s, server.error), b = item.button!
        b.title = server.error != nil ? "断开" : s?.cpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "–"
        place(); icon.ham.play(m == .asleep ? "icon-sleep" : "icon-run", px: 48, cps: UserDefaults.standard.bool(forKey: "nap") ? 0 : pace(m, s))
        b.setAccessibilityLabel("服务器 CPU \(b.title)")
    }
    @objc func toggle() { panel.isVisible ? hide() : show() }
    func show() {
        let dark = panel.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua   // 浅色时要更实一点，字才清楚
        (panel.contentView as? NSVisualEffectView)?.material = dark ? .hudWindow : .popover
        panel.layoutIfNeeded(); anchor(); panel.makeKeyAndOrderFront(nil); item.button?.highlight(true); server.fast = true
        if CommandLine.arguments.contains("--pin") { return }
        watch = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.hide() }
    }
    func hide() { panel.orderOut(nil); item.button?.highlight(false); server.fast = false; if let w = watch { NSEvent.removeMonitor(w); watch = nil } }
    /// 贴着图标正下方；内容变高变矮时上边不动
    @objc func anchor() {
        guard let w = item.button?.window, let sc = w.screen ?? NSScreen.main else { return }
        if hidden { let v = sc.visibleFrame, f = panel.frame, o = NSPoint(x: v.maxX - f.width - 12, y: v.maxY - 8 - f.height); if abs(f.minX - o.x) + abs(f.minY - o.y) > 0.5 { panel.setFrameOrigin(o) }; return }   // 图标看不见就靠右上角
        let r = w.frame, f = panel.frame, x = min(max(r.midX - f.width / 2, sc.visibleFrame.minX + 8), sc.visibleFrame.maxX - f.width - 8)
        let o = NSPoint(x: x, y: r.minY - 6 - f.height); if abs(f.minX - o.x) + abs(f.minY - o.y) > 0.5 { panel.setFrameOrigin(o) }
    }
}
MainActor.assumeIsolated {
    let app = NSApplication.shared, delegate = App(); app.setActivationPolicy(.accessory); app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
