import Foundation
import Security

struct Issue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct Rule: Identifiable, Codable {
    var id = UUID()
    var name = "", kind = "tcp", ip = "127.0.0.1", port = "8080", remote = "", domain = ""
    var enabled = true
    var locations: String?
    var stripPrefix: Bool?
    var paths: [String] {
        guard kind == "http", let raw = locations, !raw.isEmpty else { return ["/"] }
        return raw.components(separatedBy:",").map { $0.trimmingCharacters(in:.whitespaces) }
    }
    var routeKeys:[String] { paths.map { kind + ":" + (web ? domain.lowercased() + $0 : remote) } }
    var web: Bool { ["http","https"].contains(kind) }
    var local: String { "\(ip):\(port)" }
    func address(_ host: String) -> String { web ? domain + (paths.first == "/" ? "" : paths[0]) : host + ":" + remote }
}
struct Profile: Identifiable, Codable {
    var id = UUID()
    var name = "", host = "", port = "7000", tls = true
    var rules = [Rule]()
    var nativeFile: URL?
    func ini(_ token: String, export: Bool = false) throws -> String {
        guard nativeFile == nil else { throw Issue("原生配置请在源文件中管理。") }
        func valid(_ s: String) -> Bool {
            !s.isEmpty && s.range(of: #"^[a-zA-Z0-9_.-]+$"#, options: .regularExpression) != nil && !s.contains("\n")
        }
        func number(_ s: String) -> Bool { UInt16(s).map { $0 > 0 && String($0) == s } ?? false }
        guard !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, valid(host), number(port) else { throw Issue("请填写名称、服务器主机名或 IPv4 地址及有效端口（1–65535）。") }
        guard token.rangeOfCharacter(from:.controlCharacters) == nil, !token.contains("{{"), token == token.trimmingCharacters(in:.whitespaces) else { throw Issue("Token 包含不支持的字符。") }
        var s = "[common]\nserver_addr = \(host)\nserver_port = \(port)\ntls_enable = \(tls)\n"
        if !token.isEmpty { s += "token = \(token)\n" }
        if !export { s += "login_fail_exit = true\nlog_level = info\n" }
        var names = Set<String>(), endpoints = Set<String>()
        for r in rules {
            guard r.name.range(of:#"^[\p{L}\p{N}_.-]+$"#,options:.regularExpression) != nil, !r.name.contains("\n"), r.name.lowercased() != "common", names.insert(r.name).inserted else { throw Issue("映射名需唯一，只能包含文字、数字、点、横线及下划线。") }
            guard ["tcp","udp","http","https"].contains(r.kind), valid(r.ip), number(r.port), r.web ? valid(r.domain) : number(r.remote) else { throw Issue("请检查「\(r.name)」的地址、协议和端口。") }
            guard r.paths.allSatisfy({ $0.hasPrefix("/") && $0.range(of:"[^a-zA-Z0-9_./~-]",options:.regularExpression) == nil }) else { throw Issue("「\(r.name)」的路径需以 / 开头，多条用英文逗号分隔。") }
            guard r.enabled else { continue }
            for key in r.routeKeys {
                guard endpoints.insert(key).inserted else { throw Issue("「\(r.name)」与其他映射的端口或域名路径重复。") }
            }
            s += "\n[\(r.name)]\ntype = \(r.kind)\nlocal_ip = \(r.ip)\nlocal_port = \(r.port)\n"
            s += r.web ? "custom_domains = \(r.domain)\n" : "remote_port = \(r.remote)\n"
            if r.kind == "http" {
                if let raw = r.locations, !raw.isEmpty { s += "locations = " + r.paths.joined(separator:",") + "\n" }
                if let strip = r.stripPrefix { s += "strip_prefix = \(strip)\n" }
            }
        }
        return s
    }
    static func parse(_ text: String, name: String, appendTo: Profile? = nil, preview: Bool = false) throws -> (Profile,String) {
        var groups = [String:[String:String]](), order = [String](), section = ""
        for line in text.components(separatedBy:.newlines) {
            let l = line.trimmingCharacters(in:.whitespaces)
            if l.isEmpty || l.hasPrefix("#") || l.hasPrefix(";") { continue }
            if l.hasPrefix("[") && l.hasSuffix("]") {
                section = String(l.dropFirst().dropLast())
                guard groups[section] == nil else { throw Issue("重复的配置段") }
                groups[section] = [:]; order.append(section)
            } else {
                let pair = l.split(separator:"=",maxSplits:1,omittingEmptySubsequences:false).map { $0.trimmingCharacters(in:.whitespaces) }
                guard pair.count == 2, groups[section] != nil, groups[section]?[pair[0]] == nil else { throw Issue("INI 格式错误或字段重复") }
                groups[section]?[pair[0]] = pair[1]
            }
        }
        let fragment = groups["common"] == nil
        if fragment {
            guard let base = appendTo, !order.isEmpty else { throw Issue("缺少 [common]，请先选择服务器再导入映射片段。") }
            groups["common"] = ["server_addr":base.host,"server_port":base.port,"tls_enable":String(base.tls)]
        }
        guard let c = groups["common"], let host = c["server_addr"], let tls = Bool(c["tls_enable"] ?? "false") else { throw Issue("请检查 common、server_addr 和 tls_enable。") }
        var p = Profile(name:name,host:host,port:c["server_port"] ?? "7000",tls:tls)
        if fragment, let base = appendTo { p = base }
        for k in order {
            let g = groups[k]!
            let allowed = k == "common" ? ["server_addr","server_port","token","tls_enable"] : ["type","local_ip","local_port","remote_port","custom_domains","locations","strip_prefix"]
            if let key = g.keys.first(where:{ !allowed.contains($0) }) { throw Issue("暂不支持字段 \(key)，导入已取消，原文件未修改。") }
            if k != "common" {
                if g["type"] != "http" && (g["locations"] != nil || g["strip_prefix"] != nil) { throw Issue("仅 HTTP 映射支持路径配置。") }
                let strip = g["strip_prefix"]?.lowercased().trimmingCharacters(in:.whitespaces)
                if let v = strip, Bool(v) == nil { throw Issue("strip_prefix 需要 true 或 false。") }
                p.rules.append(Rule(name:k,kind:g["type"] ?? "tcp",ip:g["local_ip"] ?? "127.0.0.1",port:g["local_port"] ?? "",remote:g["remote_port"] ?? "",domain:g["custom_domains"] ?? "",locations:g["locations"],stripPrefix:strip.flatMap(Bool.init)))
            }
        }
        let token = c["token"] ?? ""
        if !preview { _ = try p.ini(token) }
        return (p,token)
    }
}
enum Vault {
    static func query(_ id: UUID) -> [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"local.FrpDesk.token",kSecAttrAccount as String:id.uuidString]
    }
    static func read(_ id: UUID) throws -> String {
        var q = query(id), result: CFTypeRef?
        q[kSecReturnData as String] = true
        let rc = SecItemCopyMatching(q as CFDictionary,&result)
        if rc == errSecItemNotFound { return "" }
        guard rc == errSecSuccess, let data = result as? Data else { throw Issue("无法读取钥匙串 (\(rc))") }
        return String(decoding:data,as:UTF8.self)
    }
    static func put(_ id: UUID,_ token: String) throws {
        var q = query(id)
        let v = [kSecValueData as String:Data(token.utf8)]
        var rc = token.isEmpty ? SecItemDelete(q as CFDictionary) : SecItemUpdate(q as CFDictionary,v as CFDictionary)
        if rc == errSecItemNotFound {
            if token.isEmpty { return }
            q.merge(v){$1}; rc = SecItemAdd(q as CFDictionary,nil)
        }
        guard rc == errSecSuccess else { throw Issue("无法更新钥匙串 (\(rc))") }
    }
}

// Keep advanced configurations in their original directory so includes and
// relative certificate paths resolve exactly as they do in the CLI.
struct NativeINI {
    let url: URL
    let text: String
    let sections: [String]
    init(_ url: URL) throws {
        self.url = url
        text = try String(contentsOf:url,encoding:.utf8)
        sections = text.components(separatedBy:.newlines).compactMap { line in
            let s = line.trimmingCharacters(in:.whitespaces)
            guard s.hasPrefix("["), let end = s.firstIndex(of:"]") else { return nil }
            return String(s[s.index(after:s.startIndex)..<end])
        }
        guard sections.contains("common") else { throw Issue("原生模式需要带 [common] 的完整 INI。") }
    }
    func verify() throws {
        guard let executable = Bundle.main.url(forAuxiliaryExecutable:"frpc") else { throw Issue("找不到内置 frpc。") }
        let p = Process()
        p.executableURL = executable
        p.currentDirectoryURL = url.deletingLastPathComponent()
        p.arguments = ["verify","-c",url.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Issue("frpc 0.38.0 校验失败。请检查配置段、端口、证书及 includes 文件。") }
    }
}

struct ImportPlan {
    var base:Profile
    var additions:[Rule]
    var token:String?
    var conflicts:[UUID:String] = [:]
    var selection = Set<UUID>()

    init(_ text:String, name:String, current:Profile?) throws {
        let (parsed,key) = try Profile.parse(text,name:name,appendTo:current?.nativeFile == nil ? current : nil,preview:true)
        let append = parsed.id == current?.id
        base = parsed
        let count = append ? current?.rules.count ?? 0 : 0
        additions = Array(parsed.rules.dropFirst(count))
        base.rules = Array(parsed.rules.prefix(count))
        token = append ? nil : key
        _ = try base.ini(key)
        var names = Set(base.rules.map(\.name))
        var endpoints = Set(base.rules.filter(\.enabled).flatMap(\.routeKeys))
        for rule in additions {
            var single = base
            single.rules = [rule]
            do {
                _ = try single.ini(key)
                guard !names.contains(rule.name) else {throw Issue("映射名「\(rule.name)」已存在。")}
                guard endpoints.isDisjoint(with:rule.routeKeys) else {throw Issue("「\(rule.name)」的域名路径或端口重复。")}
                names.insert(rule.name)
                endpoints.formUnion(rule.routeKeys)
                if !(rule.kind == "tcp" && rule.port == "5900") { selection.insert(rule.id) }
            } catch {
                conflicts[rule.id] = error.localizedDescription
            }
        }
    }
    func result() throws -> Profile {
        var result = base
        let chosen = additions.filter { selection.contains($0.id) && conflicts[$0.id] == nil }
        guard !chosen.isEmpty || additions.isEmpty else { throw Issue("请至少选择一条有效规则。") }
        result.rules += chosen
        _ = try result.ini(token ?? "")
        return result
    }
}
