import AppKit
import ServiceManagement
import SwiftUI

func bytes(_ b: Double) -> String {
    let g = b / 1e9; if g >= 1 { return g >= 10 ? String(format: "%.0f GB", g) : String(format: "%.1f GB", g) }
    return String(format: "%.0f MB", b / 1e6)
}
func rate(_ b: Double?) -> String {
    guard let b else { return "–" }
    return b >= 1e6 ? String(format: "%.1f MB/s", b / 1e6) : String(format: "%.0f KB/s", b / 1e3)
}

struct Panel: View {
    let server: Server
    @AppStorage("wheel") private var wheel = Wheel.white
    @AppStorage("nap") private var nap = false
    @State private var settings = UserDefaults.standard.string(forKey: "demo") == "settings"
    var close: () -> Void
    var resized: (CGSize) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { if settings { SettingsPage(server: server, wheel: $wheel) { settings = false } } else { main } }
            .font(.system(size: 13)).monospacedDigit().padding(.init(top: 15, leading: 18, bottom: 13, trailing: 18)).frame(width: 340)
            .fixedSize(horizontal: false, vertical: true).onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
    }

    @ViewBuilder private var main: some View {
        let s = server.stats, m = nap ? Mood.asleep : mood(s, server.error)
        HStack(alignment: .firstTextBaseline) {
            Text((UserDefaults.standard.string(forKey: "demo") ?? "").hasPrefix("fake") ? "my-server" : server.host.isEmpty ? "仓鼠监控" : server.host).font(.system(size: 15, weight: .semibold)); Spacer()
            if let s { Text(s.days >= 1 ? "已开机 \(Int(s.days)) 天" : "已开机 \(Int(s.days * 24)) 小时").foregroundStyle(.secondary) }
        }
        HStack(spacing: 18) {
            HamsterView(mood: m, wheel: wheel, cps: pace(m, s), side: 170).frame(width: 170, height: 170).accessibilityLabel(m == .asleep ? "仓鼠在睡觉" : m == .sweating ? "仓鼠在冒汗，内存快满了" : "仓鼠在跑")
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(s?.cpu.map { "\(Int(($0 * 100).rounded()))" } ?? "–").font(.system(size: 46, weight: .semibold)).tracking(-1.5).contentTransition(.numericText())
                    if s?.cpu != nil { Text("%").font(.system(size: 22, weight: .semibold)) }
                }
                Text(s.map { "CPU，\($0.cores) 核" } ?? "CPU").foregroundStyle(.secondary).padding(.bottom, 9)
                Text("↓ \(rate(s?.down))"); Text("↑ \(rate(s?.up))")
            }
        }.padding(.leading, -8).padding(.top, 4).padding(.bottom, 12)
        if let e = server.error {
            HStack { Text(e).fontWeight(.medium); Spacer(); if s != nil { Text("下面是上次的数据").foregroundStyle(.secondary) } }.padding(.bottom, 10)
        } else if s == nil { Text("正在连接…").foregroundStyle(.secondary).padding(.bottom, 10) }
        if let s {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 7) {
                meter("内存", s.mem, "\(String(format: "%.1f", s.memUsed / 1e9)) / \(String(format: "%.1f", s.memTotal / 1e9)) GB")
                meter("硬盘", s.disk, "\(String(format: "%.0f", s.diskUsed / 1e9)) / \(String(format: "%.0f", s.diskTotal / 1e9)) GB")
            }
            if !s.jobs.isEmpty { line; title("小任务")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 22), GridItem(.flexible())], spacing: 6) { ForEach(s.jobs) { job($0) } } }
            line; title("最占内存")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) { ForEach(s.eaters) { e in meter(e.name, e.mb / max(s.eaters[0].mb, 1), bytes(e.mb * 1048576), 0.4) } }
        }
        line
        HStack {
            FootButton("打开终端") { if let u = URL(string: "ssh://\(server.host)") { NSWorkspace.shared.open(u) }; close() }
            Spacer(); FootButton(nap ? "叫醒它" : "让它睡觉") { nap.toggle(); server.onUpdate?() }
            Spacer(); FootButton(server.loading ? "刷新中" : "刷新") { Task { await server.refresh() } }
            Spacer(); FootButton("设置") { settings = true }
        }
    }
    private var line: some View { Rectangle().fill(.primary.opacity(0.12)).frame(height: 1).padding(.top, 12).padding(.bottom, 10) }
    private func title(_ t: String) -> some View { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 7) }
    private func meter(_ n: String, _ v: Double, _ t: String, _ ink: Double = 0.75) -> some View {
        GridRow { Text(n).lineLimit(1).fixedSize()
            GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.primary.opacity(0.13)); Capsule().fill(.primary.opacity(ink)).frame(width: max(5, g.size.width * min(v, 1))) } }.frame(height: 5)
            Text(t).gridColumnAlignment(.trailing) }.accessibilityElement(children: .combine)
    }
    private func job(_ j: Job) -> some View {
        let bad = !j.paused && (j.up < j.total || j.sick > 0)
        return HStack(spacing: 7) {
            Group { if bad { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)) } else if j.up == 0 { Circle().strokeBorder(.primary.opacity(0.6), lineWidth: 1.3) } else { Circle().fill(.primary.opacity(0.7)) } }.frame(width: 8, height: 8)
            Text(j.name).lineLimit(1).fontWeight(bad ? .semibold : .regular)
            if !bad, !j.paused, j.total > 1 { Text("\(j.total)").foregroundStyle(.secondary) }
            Spacer(minLength: 2)
            Text(j.paused ? "已暂停" : j.up == 0 ? "停了" : j.up < j.total ? "停了 \(j.total - j.up) 个" : j.sick > 0 ? "不正常" : "").foregroundStyle(bad ? .primary : .secondary).lineLimit(1).fixedSize()
        }.opacity(j.paused ? 0.75 : 1)
    }
}

struct FootButton: View {
    let t: String, act: () -> Void; @State private var on = false
    init(_ t: String, _ act: @escaping () -> Void) { self.t = t; self.act = act }
    var body: some View {
        Button(action: act) { Text(t).fontWeight(.medium).padding(.horizontal, 9).padding(.vertical, 5).background(.primary.opacity(on ? 0.12 : 0), in: .rect(cornerRadius: 7)).contentShape(.rect) }
            .buttonStyle(.plain).onHover { on = $0 }.padding(.horizontal, -9).padding(.vertical, -5)
    }
}

struct SettingsPage: View {
    let server: Server; @Binding var wheel: Wheel; var back: () -> Void
    @State private var host = ""
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var note = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { FootButton("‹ 返回", back); Spacer(); Text("设置").font(.system(size: 15, weight: .semibold)); Spacer(); Text("‹ 返回").hidden() }
            HStack(spacing: 14) { Text("滚轮颜色"); Spacer()
                ForEach(Wheel.allCases.filter(\.ready)) { w in Button { wheel = w } label: { Circle().fill(w.swatch).overlay(Circle().strokeBorder(.black.opacity(0.15))).frame(width: 22, height: 22).padding(3).overlay(Circle().strokeBorder(.primary, lineWidth: wheel == w ? 2 : 0)) }.buttonStyle(.plain).help(w.label).accessibilityLabel(w.label) } }
            HamsterView(mood: .running, wheel: wheel, cps: 1.2, side: 150).frame(width: 150, height: 150).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("服务器"); Spacer(); TextField("my-server", text: $host).textFieldStyle(.roundedBorder).frame(width: 150).onSubmit(save); Button("保存", action: save).disabled(host.isEmpty || host == server.host) }
                Text("填 ~/.ssh/config 里的名字，要能免密码登录").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Toggle("开机时自动打开", isOn: $login).toggleStyle(.switch).controlSize(.small).onChange(of: login) { _, on in
                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; note = "" } catch { note = "没设置成功，请先把应用放进“应用程序”文件夹"; login = SMAppService.mainApp.status == .enabled } }
            if !note.isEmpty { Text(note).font(.system(size: 12)) }
            FootButton("退出仓鼠") { NSApp.terminate(nil) }
        }.onAppear { host = server.host }
    }
    private func save() { let h = host.trimmingCharacters(in: .whitespaces); if !h.isEmpty { server.host = h; back() } }
}
