import Foundation
let ini = """
[common]
server_addr = 127.0.0.1
server_port = \(CommandLine.arguments[1])
tls_enable = true
[preview]
type = tcp
local_ip = 127.0.0.1
local_port = \(CommandLine.arguments[2])
remote_port = \(CommandLine.arguments[3])
"""
let (profile,_) = try Profile.parse(ini,name:"loopback")
let exported = try profile.ini("",export:true)
let (copy,_) = try Profile.parse(exported,name:"copy")
precondition(copy.rules.count == 1 && copy.tls)
var bad = profile
bad.rules.append(profile.rules[0])
precondition((try? bad.ini("")) == nil)
precondition((try? Profile.parse(ini+"\nplugin = test",name:"reject")) == nil)
let keys = ["shop","uc","gw","cgi","event-tracking-t1"]
let web = keys.map { key in
    """
    [web_\(key)]
    type = http
    local_port = \(key == "uc" ? "8300" : "8100")
    custom_domains = test.example.org
    locations = /\(key)
    strip_prefix = true
    """
}.joined(separator:"\n")
let fragment = web + """

[mac_inter_vnc]
type = tcp
local_ip = 127.0.0.1
local_port = 5900
remote_port = 15901
"""
let base = Profile(name:"base",host:"127.0.0.1")
var preview = try ImportPlan(fragment,name:"fragment",current:base)
precondition(preview.additions.count == 6 && preview.selection.count == 5)
let five = try preview.result()
precondition(five.rules.count == 5 && five.id == base.id && preview.token == nil)
preview.selection.insert(preview.additions.last!.id)
let six = try preview.result()
precondition(six.rules.count == 6 && six.rules.last?.port == "5900")
let conflicts = try ImportPlan(fragment,name:"dup",current:five)
precondition(conflicts.conflicts.count == 5 && conflicts.selection.isEmpty)
precondition((try? conflicts.result()) == nil)
let imported = try ImportPlan(ini,name:"new",current:five)
precondition(imported.base.id != five.id && imported.selection.count == 1)
print("IMPORT PASS")
let (mixed,_) = try Profile.parse(fragment,name:"import",appendTo:base)
precondition(mixed.id == base.id && mixed.rules.count == 6)
let backup = try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(mixed))
let (roundtrip,_) = try Profile.parse(backup.ini("",export:true),name:"copy")
precondition(roundtrip.rules.last?.local == "127.0.0.1:5900" && roundtrip.rules.last?.remote == "15901")
precondition(roundtrip.rules.prefix(5).allSatisfy{$0.stripPrefix == true})
precondition((try? Profile.parse(web.replacingOccurrences(of:"/uc",with:"/shop"),name:"dup",appendTo:base)) == nil)
var live = profile
for var rule in mixed.rules.prefix(5) {
    rule.domain = "127.0.0.1"
    rule.port = CommandLine.arguments[rule.name == "web_uc" ? 5 : 2]
    live.rules.append(rule)
}
live.rules.append(Rule(name:"keep",kind:"http",port:CommandLine.arguments[2],domain:"127.0.0.1",locations:"/keep",stripPrefix:false))
let e = Engine()
e.profiles = [live]; e.selected = profile.id
e.start()
let deadline = Date().addingTimeInterval(12)
while Date() < deadline && e.online.count < live.rules.count && e.error.isEmpty {
    RunLoop.main.run(until:Date().addingTimeInterval(0.1))
}
print(e.logs,e.error,e.state,e.online)
guard e.state == "已连接", e.online.contains("preview") else { e.stop(); exit(1) }
let response = try? String(contentsOf:URL(string:"http://127.0.0.1:"+CommandLine.arguments[3])!)
for key in keys + ["keep"] {
    for path in ["","/hello?x=42","/a%2Fb"] {
        let address = "http://127.0.0.1:" + CommandLine.arguments[4] + "/" + key + path
        let result = try? String(contentsOf:URL(string:address)!)
        let expected = (key == "uc" ? "uc" : "shop") + (key == "keep" ? "/keep"+path : (path.isEmpty ? "/" : path))
        guard result == expected else {
            print("FAIL",address,result ?? "nil",expected); e.stop(); exit(1)
        }
    }
}
e.stop()
precondition(response == "shop/" && !e.wanted)
print("PASS")

let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
defer { try? FileManager.default.removeItem(at:dir) }
let nativeFile = dir.appendingPathComponent("frpc.ini")
let parts = ini.components(separatedBy:"[preview]")
try (parts[0]+"includes = ./routes/*.ini\n").write(to:nativeFile,atomically:true,encoding:.utf8)
let routes = dir.appendingPathComponent("routes")
try FileManager.default.createDirectory(at:routes,withIntermediateDirectories:true)
try ("[preview]"+parts[1]+"\nuse_compression = true\n").write(to:routes.appendingPathComponent("one.ini"),atomically:true,encoding:.utf8)
let native = try NativeINI(nativeFile)
try native.verify()
var linked = Profile(name:"test",host:"原生 INI",nativeFile:nativeFile)
e.profiles = [linked]; e.selected = linked.id
e.start()
let until = Date().addingTimeInterval(6)
while Date() < until && !e.logs.suffix(2).contains("start proxy success") {
    RunLoop.main.run(until:Date().addingTimeInterval(0.1))
}
let rawResponse = try? String(contentsOf:URL(string:"http://127.0.0.1:"+CommandLine.arguments[3])!)
e.stop()
precondition(rawResponse == "shop/")
print("NATIVE PASS")
