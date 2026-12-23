import Foundation
import Observation

/// 可选的个人配置：~/.config/hamster-monitor/config.json，样子见 docs/config.example.json
struct Config: Decodable {
    struct Name: Decodable { let prefix: String; let name: String }
    var names: [Name]?          // 容器名以 prefix 开头的合并成一行（多个都符合时取最长的），按这里的顺序显示
    var units: [Name]?          // 还想看的 systemd 用户服务
    var paused: [String]?       // 这些停着是正常的，显示“已暂停”而不是警告
    static func load() -> Config {
        let u = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/hamster-monitor/config.json")
        return (try? JSONDecoder().decode(Config.self, from: Data(contentsOf: u))) ?? Config()
    }
}

/// 一个小任务：同一个项目的容器合并成一行
struct Job: Identifiable, Equatable { var id: String { name }; let name: String; let up: Int; let total: Int; let sick: Int; let paused: Bool }
struct Eater: Identifiable, Equatable { var id: String { name }; let name: String; let mb: Double }

struct Stats: Equatable {
    var host = "", cores = 0, days = 0.0, load = 0.0
    var cpu: Double? = nil, down: Double? = nil, up: Double? = nil          // 要两次读数相减，第一次没有
    var memUsed = 0.0, memTotal = 1.0, diskUsed = 0.0, diskTotal = 1.0
    var jobs: [Job] = [], eaters: [Eater] = []
    var mem: Double { memUsed / max(memTotal, 1) }
    var disk: Double { diskUsed / max(diskTotal, 1) }
}

extension Stats {        // 展示用的假数据：open 仓鼠监控.app --args -demo fake（或 fake-sleep、fake-sweat）
    static func sample(_ d: String) -> Stats { var s = base
        if d == "fake-sleep" { s.cpu = 0.02; s.down = 3_000; s.up = 1_000 }
        if d == "fake-sweat" { s.cpu = 0.91; s.memUsed = 14.9e9; s.jobs[2] = Job(name: "相册", up: 0, total: 1, sick: 0, paused: false) }
        return s }
    private static let base = Stats(host: "my-server", cores: 8, days: 42, load: 1.2, cpu: 0.36, down: 184_000, up: 52_000, memUsed: 9.8e9, memTotal: 16e9, diskUsed: 212e9, diskTotal: 512e9,
        jobs: [("网站", 3, false), ("数据库", 2, false), ("相册", 1, false), ("音乐", 1, false), ("笔记", 1, false), ("下载", 2, false), ("天气", 1, false), ("测试", 1, true)].map { Job(name: $0.0, up: $0.2 ? 0 : $0.1, total: $0.1, sick: 0, paused: $0.2) },
        eaters: [Eater(name: "Postgres", mb: 2900), Eater(name: "Node", mb: 1700), Eater(name: "Python", mb: 950), Eater(name: "Redis", mb: 410)])
}

/// 经 SSH 只读地取数据。服务器上不装东西，也不改任何东西。
@MainActor @Observable final class Server {
    var stats: Stats?
    var error: String?
    var loading = false
    var onUpdate: (() -> Void)?
    @ObservationIgnored private var config = Config()
    @ObservationIgnored var fast = false { didSet { if fast != oldValue { restart() } } }
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var last: (busy: Double, all: Double, rx: Double, tx: Double, t: Date)?

    var host: String {
        get { UserDefaults.standard.string(forKey: "host") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "host"); stats = nil; error = nil; last = nil; restart() }
    }

    func restart() {
        loop?.cancel()
        loop = Task { while !Task.isCancelled { await refresh(); try? await Task.sleep(for: .seconds(fast ? 3 : 15)) } }
    }

    func refresh() async {
        if let d = UserDefaults.standard.string(forKey: "demo"), d.hasPrefix("fake") { stats = .sample(d); onUpdate?(); return }
        guard !loading else { return }
        let h = host; guard !h.isEmpty else { error = "还没填服务器，点“设置”填一个"; onUpdate?(); return }
        loading = true; defer { loading = false }; config = Config.load()
        let units = (config.units ?? []).map(\.prefix).filter { $0.wholeMatch(of: #/[A-Za-z0-9_][A-Za-z0-9_.@-]*/#) != nil }.joined(separator: " ")
        let script = "UNITS=\"\(units)\"\n" + Self.script
        let r = await Task.detached { SSH.run(host: h, script: script) }.value
        guard h == host else { return }
        switch r {
        case .success(let text): parse(text)
        case .failure(let e): error = e.message; last = nil
        }
        onUpdate?()
    }

    // 只有读取命令
    nonisolated static let script = #"""
    export LC_ALL=C
    echo "HOST $(hostname)"; echo "CORES $(nproc)"; echo "UP $(cut -d' ' -f1 /proc/uptime)"; echo "LOAD $(cut -d' ' -f1 /proc/loadavg)"
    awk '/^cpu /{i=$5+$6; t=0; for(k=2;k<=9;k++)t+=$k; print "CPU",t-i,t}' /proc/stat
    d=$(ip route show default 2>/dev/null | awk '{for(i=1;i<NF;i++)if($i=="dev"){print $(i+1);exit}}')
    [ -n "$d" ] && echo "NET $(cat /sys/class/net/$d/statistics/rx_bytes) $(cat /sys/class/net/$d/statistics/tx_bytes)"
    awk '/^MemTotal/{t=$2}/^MemAvailable/{a=$2}END{print "MEM",(t-a)*1024,t*1024}' /proc/meminfo
    df -B1 -P / | awk 'NR==2{print "DISK",$3,$3+$4}'
    ps -eo rss=,comm= | awk '{r=$1;$1="";sub(/^ /,"");s[$0]+=r}END{for(k in s)print "PS",s[k]/1024,k}' | sort -k2 -nr | head -12
    command -v docker >/dev/null && timeout 5 docker ps -a --format 'DOCK {{.Names}}|{{.State}}|{{.Status}}|{{.Label "com.docker.compose.project"}}' 2>/dev/null
    for u in $UNITS; do s=$(systemctl --user is-active $u 2>/dev/null); [ -n "$s" ] && [ "$s" != inactive ] && echo "UNIT $u $s"; done
    echo END
    """#

    func parse(_ text: String) {
        guard text.contains("\nEND") else { error = "数据没读全，稍后会自动重试"; return }
        var s = Stats(), ps: [String: Double] = [:], order: [String] = [], g: [String: (up: Int, n: Int, sick: Int)] = [:]
        for line in text.split(separator: "\n") {
            let p = line.split(separator: " ", maxSplits: 1).map(String.init); guard p.count == 2 else { continue }
            let f = p[1].split(separator: " ").map(String.init), n = f.map { Double($0) ?? 0 }
            switch p[0] {
            case "HOST": s.host = p[1]
            case "CORES": s.cores = Int(n[0])
            case "UP": s.days = n[0] / 86400
            case "LOAD": s.load = n[0]
            case "CPU" where n.count == 2: cur.busy = n[0]; cur.all = n[1]
            case "NET" where n.count == 2: cur.rx = n[0]; cur.tx = n[1]
            case "MEM" where n.count == 2: s.memUsed = n[0]; s.memTotal = n[1]
            case "DISK" where n.count == 2: s.diskUsed = n[0]; s.diskTotal = n[1]
            case "PS" where f.count >= 2: ps[Self.pretty(f.dropFirst().joined(separator: " ")), default: 0] += n[0]
            case "DOCK":
                let c = p[1].split(separator: "|", omittingEmptySubsequences: false).map(String.init); guard c.count >= 3 else { continue }
                if c[1] == "exited", c[2].hasPrefix("Exited (0)") { continue }      // 跑完就退出的一次性任务
                let k = config.names?.filter { c[0].hasPrefix($0.prefix) }.max { $0.prefix.count < $1.prefix.count }?.name ?? (c.count > 3 && !c[3].isEmpty ? c[3] : c[0])   // 没配置就按 compose 项目合并
                if g[k] == nil { order.append(k); g[k] = (0, 0, 0) }
                g[k]!.n += 1; if c[1] == "running" { g[k]!.up += 1 }; if c[2].contains("unhealthy") { g[k]!.sick += 1 }
            case "UNIT" where f.count == 2:
                let k = config.units?.first { $0.prefix == f[0] }?.name ?? f[0]; order.append(k); g[k] = (f[1] == "active" ? 1 : 0, 1, 0)
            default: break
            }
        }
        cur.t = .now
        if let l = last, cur.all > l.all {
            s.cpu = max(0, min(1, (cur.busy - l.busy) / (cur.all - l.all)))
            let dt = max(cur.t.timeIntervalSince(l.t), 0.5); s.down = max(0, cur.rx - l.rx) / dt; s.up = max(0, cur.tx - l.tx) / dt
        } else { s.cpu = stats?.cpu; s.down = stats?.down; s.up = stats?.up }
        let first = last == nil; last = cur
        let rank = (config.names ?? []).map(\.name) + (config.units ?? []).map(\.name), rest = config.paused ?? []
        s.jobs = order.map { Job(name: $0, up: g[$0]!.up, total: g[$0]!.n, sick: g[$0]!.sick, paused: rest.contains($0) && g[$0]!.up == 0) }
            .sorted { a, b in a.paused != b.paused ? b.paused : (rank.firstIndex(of: a.name) ?? 99, a.name) < (rank.firstIndex(of: b.name) ?? 99, b.name) }
        s.eaters = ps.map { Eater(name: $0.key, mb: $0.value) }.sorted { $0.mb > $1.mb }.prefix(4).map { $0 }
        stats = s; error = nil
        if first { Task { try? await Task.sleep(for: .seconds(1)); await refresh() } }   // 尽快凑够两次读数
    }
    @ObservationIgnored private var cur = (busy: 0.0, all: 0.0, rx: 0.0, tx: 0.0, t: Date.now)

    static func pretty(_ c: String) -> String {
        if c.wholeMatch(of: #/\d+\.\d+\.\d+/#) != nil { return "Claude" }     // Claude Code 的进程名就是版本号
        let m = ["chromium": "Chromium", "chrome": "Chrome", "claude": "Claude", "postgres": "Postgres", "node": "Node", "dockerd": "Docker", "caddy": "Caddy"]
        if c.hasPrefix("python") { return "Python" }; if c.hasPrefix("next-server") { return "Next.js" }
        return m[c] ?? c
    }
}

struct SSHError: Error { let message: String }
enum SSH {
    nonisolated static func run(host: String, script: String) -> Result<String, SSHError> {
        // 别名只允许普通字符，避免被当成 ssh 参数
        guard host.wholeMatch(of: #/[A-Za-z0-9_][A-Za-z0-9_.@-]*/#) != nil else { return .failure(.init(message: "服务器名字只能用字母、数字、点和横线")) }
        let p = Process(), i = Pipe(), o = Pipe(), e = Pipe()
        p.executableURL = URL(filePath: "/usr/bin/ssh")
        p.arguments = ["-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "-o", "ServerAliveInterval=5", "-o", "ServerAliveCountMax=2",
                       "-o", "ControlMaster=auto", "-o", "ControlPersist=60", "-o", "ControlPath=/tmp/hamster-\(getuid())-%C", host, "bash -s"]
        p.standardInput = i; p.standardOutput = o; p.standardError = e
        do { try p.run() } catch { return .failure(.init(message: "没法启动 ssh")) }
        let kill = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: kill)
        try? i.fileHandleForWriting.write(contentsOf: Data(script.utf8)); try? i.fileHandleForWriting.close()
        let out = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit(); kill.cancel()
        if p.terminationStatus == 0 || out.contains("\nEND") { return .success(out) }
        // 后台保持的连接会占着错误输出，所以只取当前已有的内容
        let msg = String(decoding: e.fileHandleForReading.availableData, as: UTF8.self)
        if msg.contains("Permission denied") { return .failure(.init(message: "服务器不认这台 Mac 的钥匙")) }
        if msg.contains("Could not resolve") { return .failure(.init(message: "找不到叫 \(host) 的服务器")) }
        if msg.contains("Host key verification") { return .failure(.init(message: "服务器身份变了，先在终端里连一次确认")) }
        return .failure(.init(message: "连不上，看看网络或 VPN 开了没有"))
    }
}
