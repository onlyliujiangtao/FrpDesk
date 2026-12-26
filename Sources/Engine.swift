import AppKit
import Combine
import Network
import ServiceManagement

final class Engine: ObservableObject {
    @Published var profiles = [Profile]()
    @Published var selected: UUID?
    @Published var connectedAt: Date?
    @Published var state = "未连接" {
        didSet {
            if state != "已连接" { connectedAt = nil }
            else if oldValue != state { connectedAt = Date() }
        }
    }
    @Published var online = Set<String>(); @Published var failed = Set<String>(); @Published var unavailable = Set<String>()
    @Published var checked = Set<String>()
    @Published var checking = false
    @Published var loginApproval = false
    // Only the log viewer subscribes. Appending a line must not rebuild the dashboard.
    let logChanges = PassthroughSubject<Void,Never>()
    private(set) var logSequence = 0
    private(set) var logs = [String]()
    func clearLogs() {
        logs.removeAll()
        logChanges.send()
    }
    @Published var error = ""
    @Published var wanted = false
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var page = 0
    var current: Profile? { profiles.first { $0.id == selected } }
    private let prefs = UserDefaults.standard
    private var relay: Relay?
    private var process: Process?
    private var retry: DispatchWorkItem?
    private var probes = [NWConnection]()
    private var generation = UUID()
    init() {
        if let data = prefs.data(forKey:"profiles") {
            do { profiles = try JSONDecoder().decode([Profile].self,from:data) }
            catch { self.error = "无法解析保存的配置" }
        }
        selected = profiles.first { $0.id.uuidString == prefs.string(forKey:"selected") }?.id ?? profiles.first?.id
    }
    func save(_ p: Profile, token: String? = nil) throws {
        _ = try p.ini(token ?? "")
        if let t = token { try Vault.put(p.id,t) }
        if let i = profiles.firstIndex(where:{$0.id == p.id}) { profiles[i] = p }
        else { profiles.append(p) }
        prefs.set(try JSONEncoder().encode(profiles),forKey:"profiles")
        let resume = wanted && selected == p.id
        select(p.id)
        if resume { start() }
    }
    func link(_ file: NativeINI) throws {
        try file.verify()
        if let existing = profiles.first(where:{$0.nativeFile == file.url}) {
            select(existing.id)
            return
        }
        let p = Profile(name:file.url.deletingPathExtension().lastPathComponent,host:"原生 INI",nativeFile:file.url)
        let data = try JSONEncoder().encode(profiles + [p])
        profiles.append(p)
        prefs.set(data,forKey:"profiles")
        select(p.id)
    }
    func remove() {
        guard let id = selected else { return }
        do {
            if current?.nativeFile == nil { try Vault.put(id,"") }
            profiles.removeAll { $0.id == id }
            prefs.set(try JSONEncoder().encode(profiles),forKey:"profiles")
            select(profiles.first?.id)
        } catch { self.error = error.localizedDescription }
    }
    func select(_ id: UUID?) {
        stop(); selected = id; prefs.set(id?.uuidString,forKey:"selected"); page = 0
    }
    func note(_ s: String) {
        logSequence += 1
        logs.append(s.utf8.count > 8192 ? String(decoding:s.utf8.prefix(8192),as:UTF8.self) + "…" : s)
        if logs.count > 600 { logs.removeFirst(logs.count-600) }
        logChanges.send()
    }
    func stop() {
        wanted = false; retry?.cancel(); retry = nil
        generation = UUID()
        probes.forEach { $0.cancel() }; probes.removeAll()
        if let p = process, p.isRunning { p.terminate(); p.waitUntilExit() }
        checked = []; checking = false
        process = nil; relay = nil; state = "未连接"; online = []; failed = []; unavailable = []
    }
    func start() {
        stop()
        guard let profile = current else { return }
        do {
            let helper = Relay()
            let secret: String
            let ini: String
            if let file = profile.nativeFile {
                let config = try NativeINI(file)
                try config.verify()
                ini = ""
                secret = ""
            } else {
                secret = try Vault.read(profile.id)
                _ = try profile.ini(secret)
                ini = try helper.prepare(profile).ini(secret)
            }
            let p = Process(), input = Pipe(), output = Pipe()
            let run = generation
            p.executableURL = Bundle.main.url(forAuxiliaryExecutable:"frpc")
            guard p.executableURL != nil else { throw Issue("未找到内置 frpc，请运行打包后的应用。") }
            if let file = profile.nativeFile {
                p.currentDirectoryURL = file.deletingLastPathComponent()
                p.arguments = ["-c",file.path]
            } else {
                p.arguments = ["-c","/dev/stdin"]
            }
            p.standardInput = input; p.standardOutput = output; p.standardError = output
            try p.run()
            relay = helper
            if helper.task.isRunning {
                helper.task.terminationHandler = { [weak self] _ in
                    DispatchQueue.main.async {
                        guard let self, self.generation == run, self.relay != nil else { return }
                        self.note("路径转发组件退出，正在停止连接")
                        if p.isRunning { p.terminate() }
                    }
                }
            }
            process = p; wanted = true; state = "连接中"
            note("正在连接 " + (profile.nativeFile?.lastPathComponent ?? (profile.host + ":" + profile.port)))
            DispatchQueue.global().async {
                try? input.fileHandleForWriting.write(contentsOf:Data(ini.utf8))
                try? input.fileHandleForWriting.close()
            }
            DispatchQueue.global().async {
                var pending = Data()
                while true {
                    let chunk = output.fileHandleForReading.availableData
                    pending.append(chunk)
                    if chunk.isEmpty && !pending.isEmpty { pending.append(10) }
                    while let end = pending.firstIndex(of:10) {
                        var line = String(decoding:pending[..<end],as:UTF8.self)
                        pending.removeSubrange(...end)
                        line = line.replacingOccurrences(of:"\u{1B}\\[[0-9;]*m",with:"",options:.regularExpression)
                        if !secret.isEmpty { line = line.replacingOccurrences(of:secret,with:"••••") }
                        if profile.nativeFile != nil {
                            // Native files can contain arbitrary secrets, including in includes.
                            let events = ["login to server success","login to server failed","try to reconnect","start proxy success","start error","start proxy error"]
                            guard let event = events.first(where: { line.contains($0) }) else { continue }
                            line = event
                        }
                        let message = line
                        DispatchQueue.main.async { if self.generation == run { self.receive(message) } }
                    }
                    if chunk.isEmpty { break }
                }
                p.waitUntilExit()
                DispatchQueue.main.async {
                    guard self.generation == run else { return }
                    self.process = nil; self.relay = nil; self.online = []; self.failed = []; self.state = "连接中断"
                    if self.prefs.bool(forKey:"retry") && !self.logs.suffix(3).contains(where:{$0.contains("token in login")}) {
                        self.state = "5 秒后重试"
                        let job = DispatchWorkItem { if self.generation == run { self.start() } }
                        self.retry = job; DispatchQueue.main.asyncAfter(deadline:.now()+5,execute:job)
                    } else { self.wanted = false }
                }
            }
        } catch { self.error = error.localizedDescription }
    }
    func receive(_ line: String) {
        note(line)
        if line.contains("login to server success") { state = "已连接" }
        if line.contains("try to reconnect") || line.contains("login to server failed") {
            state = "连接中断"; online = []
            if !prefs.bool(forKey:"retry"), let p = process, p.isRunning { p.terminate() }
        }
        guard line.contains("start proxy") || line.contains("start error") else {return}
        for r in current?.rules ?? [] where line.contains("[\(r.name)]") {
            if line.contains("start proxy success") { online.insert(r.name); failed.remove(r.name) }
            if line.contains("start error") || line.contains("start proxy error") { failed.insert(r.name); online.remove(r.name) }
        }
    }
    func check(_ only: Rule? = nil) {
        probes.forEach { $0.cancel() }; probes.removeAll()
        if let only { checked.remove(only.name); unavailable.remove(only.name) } else { checked = []; unavailable = [] }
        checking = false
        for r in current?.rules ?? [] where (only == nil ? r.enabled : only?.id == r.id) && r.kind != "udp" {
            guard let port = UInt16(r.port), let endpoint = NWEndpoint.Port(rawValue:port) else { continue }
            let c = NWConnection(host:NWEndpoint.Host(r.ip),port:endpoint,using:.tcp)
            probes.append(c); checking = true
            func finish(_ bad: Bool) {
                guard let i = self.probes.firstIndex(where:{$0 === c}) else { return }
                self.probes.remove(at:i); c.cancel()
                self.checked.insert(r.name)
                self.checking = !self.probes.isEmpty
                if bad {
                    self.unavailable.insert(r.name)
                    self.note("[W] [\(r.name)] 本地连接失败 · " + r.local)
                } else { self.note("[I] [\(r.name)] 本地端口可达") }
            }
            c.stateUpdateHandler = { s in
                switch s { case .ready: finish(false); case .failed(_), .waiting(_): finish(true); default: break }
            }
            c.start(queue:.main)
            DispatchQueue.main.asyncAfter(deadline:.now()+3) { finish(true) }
        }
    }
    @MainActor func setLogin(_ value: Bool) {
        Task {
            do {
                if value { try SMAppService.mainApp.register() }
                else { try await SMAppService.mainApp.unregister() }
                loginApproval = SMAppService.mainApp.status == .requiresApproval
            } catch { self.error = "请将应用放入「应用程序」后重试。"+error.localizedDescription }
            login = SMAppService.mainApp.status == .enabled
        }
    }
}

private final class Relay {
    let task = Process()
    let input = Pipe()
    func prepare(_ profile: Profile) throws -> Profile {
        let indices = profile.rules.indices.filter {
            let r = profile.rules[$0]
            return r.enabled && r.kind == "http" && r.stripPrefix == true && r.paths != ["/"]
        }
        guard !indices.isEmpty else { return profile }
        struct Route: Encodable { let target: String; let paths: [String] }
        let data = try JSONEncoder().encode(indices.map { Route(target:profile.rules[$0].local,paths:profile.rules[$0].paths) })
        guard let url = Bundle.main.url(forAuxiliaryExecutable:"PathRelay") else { throw Issue("缺少路径转发组件。") }
        let output = Pipe()
        task.executableURL = url
        task.standardInput = input
        task.standardOutput = output
        try task.run()
        try input.fileHandleForWriting.write(contentsOf:data)
        let reply = output.fileHandleForReading.readDataToEndOfFile()
        guard let ports = try? JSONDecoder().decode([UInt16].self,from:reply), ports.count == indices.count else { throw Issue("无法启动路径转发组件。") }
        var result = profile
        for (index,port) in zip(indices,ports) {
            result.rules[index].ip = "127.0.0.1"
            result.rules[index].port = String(port)
            result.rules[index].stripPrefix = nil
        }
        return result
    }
    deinit {
        try? input.fileHandleForWriting.close()
        if task.isRunning { task.terminate() }
    }
}
