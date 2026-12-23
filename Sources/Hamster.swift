import AppKit
import SwiftUI

enum Mood: Equatable { case asleep, running, sweating }
enum Wheel: String, CaseIterable, Identifiable { case white, sky, mint
    var id: String { rawValue }
    var ready: Bool { FileManager.default.fileExists(atPath: Bundle.main.resourceURL!.appending(path: "run-\(rawValue)/f00.png").path) }
    var label: String { ["white": "白色", "sky": "天蓝", "mint": "薄荷绿"][rawValue]! }
    var swatch: Color { switch self { case .white: Color(red: 0.93, green: 0.95, blue: 1); case .sky: Color(red: 0.38, green: 0.65, blue: 0.93); case .mint: Color(red: 0.5, green: 0.84, blue: 0.74) } }
}

enum Frames {
    nonisolated(unsafe) private static var cache: [String: [CGImage]] = [:]
    static func load(_ set: String, px: Int) -> [CGImage] {
        let key = "\(set)-\(px)"; if let c = cache[key] { return c }
        let dir = Bundle.main.resourceURL!.appending(path: set)
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let r: [CGImage] = files.compactMap { u in       // 先解码好，播放时不再占 CPU
            guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil),
                  let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
            c.interpolationQuality = .high; c.draw(im, in: CGRect(x: 0, y: 0, width: px, height: px)); return c.makeImage()
        }
        cache[key] = r; return r
    }
    static func drop(except keep: String) { for k in cache.keys where (k.hasPrefix("run-") || k.hasPrefix("sleep-")) && !k.contains(keep) { cache[k] = nil } }
}

/// 播放逐帧动画的图层。改速度时保持当前姿势，不会跳一下
final class HamsterLayer: CALayer {
    private var current = ""
    func play(_ set: String, px: Int, cps: Double) {
        let f = Frames.load(set, px: px); guard !f.isEmpty else { return }
        if current != "\(set)-\(px)" {
            current = "\(set)-\(px)"; removeAnimation(forKey: "run")
            let a = CAKeyframeAnimation(keyPath: "contents"); a.values = f; a.calculationMode = .discrete; a.duration = 1; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
            CATransaction.begin(); CATransaction.setDisableActions(true); contents = f[0]; CATransaction.commit(); add(a, forKey: "run")
        }
        let t = superlayer?.convertTime(CACurrentMediaTime(), from: nil) ?? CACurrentMediaTime(), local = convertTime(t, from: superlayer)
        if abs(Double(speed) - cps) > 0.04 { timeOffset = local; beginTime = t; speed = Float(cps) }
    }
}

func mood(_ s: Stats?, _ err: String?) -> Mood {
    if UserDefaults.standard.bool(forKey: "nap") { return .asleep }      // 用户点了“让它睡觉”
    guard let s, err == nil else { return .asleep }
    if s.mem > 0.85 { return .sweating }
    return (s.cpu ?? 0.2) < 0.06 ? .asleep : .running
}
/// CPU 0% 每秒约 0.95 圈，100% 约 2.4 圈
func pace(_ m: Mood, _ s: Stats?) -> Double { m == .asleep ? 0.3 : 0.95 + 1.45 * (s?.cpu ?? 0.2) }

struct HamsterView: NSViewRepresentable {
    let mood: Mood, wheel: Wheel, cps: Double, side: CGFloat
    final class V: NSView { let ham = HamsterLayer(); var drops: [CAShapeLayer] = []
        override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; layer!.addSublayer(ham) }
        required init?(coder: NSCoder) { fatalError() }
        func sweat(_ on: Bool, _ s: CGFloat) {
            if on == !drops.isEmpty { return }
            drops.forEach { $0.removeFromSuperlayer() }; drops = []
            guard on else { return }
            for (i, p) in [(0.73, 0.62), (0.77, 0.55), (0.69, 0.67)].enumerated() {
                let d = CAShapeLayer(), h = s * 0.075, w = h * 0.68, path = CGMutablePath()
                path.move(to: CGPoint(x: 0, y: h * 0.6)); path.addCurve(to: CGPoint(x: 0, y: -h * 0.4), control1: CGPoint(x: w * 0.9, y: -h * 0.05), control2: CGPoint(x: w * 0.55, y: -h * 0.4))
                path.addCurve(to: CGPoint(x: 0, y: h * 0.6), control1: CGPoint(x: -w * 0.55, y: -h * 0.4), control2: CGPoint(x: -w * 0.9, y: -h * 0.05))
                d.path = path; d.fillColor = CGColor(red: 0.42, green: 0.76, blue: 0.98, alpha: 1); d.position = CGPoint(x: s * p.0, y: s * p.1); d.opacity = 0; d.zPosition = 9; layer!.addSublayer(d); drops.append(d)
                let m = CABasicAnimation(keyPath: "position"); m.fromValue = NSValue(point: d.position); m.toValue = NSValue(point: CGPoint(x: d.position.x + s * 0.07, y: d.position.y + s * 0.03 - CGFloat(i) * s * 0.03))
                let o = CAKeyframeAnimation(keyPath: "opacity"); o.values = [0, 1, 1, 0]; o.keyTimes = [0, 0.2, 0.6, 1]
                for (k, a) in [("p", m), ("o", o)] as [(String, CAAnimation)] { a.duration = 1.2; a.repeatCount = .infinity; a.timeOffset = Double(i) * 0.4; a.isRemovedOnCompletion = false; d.add(a, forKey: k) }
            }
        }
    }
    func makeNSView(context: Context) -> V { V(frame: .init(x: 0, y: 0, width: side, height: side)) }
    func updateNSView(_ v: V, context: Context) {
        v.ham.frame = CGRect(x: 0, y: 0, width: side, height: side)
        Frames.drop(except: wheel.rawValue)
        v.ham.play((mood == .asleep ? "sleep-" : "run-") + wheel.rawValue, px: Int(side * 2), cps: cps); v.sweat(mood == .sweating, side)
    }
}
