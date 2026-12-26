import SwiftUI
import Network

struct SheetTitle: View {
    var title:String
    @Environment(\.dismiss) private var dismiss
    init(_ title:String) { self.title = title }
    var body: some View {
        HStack { Text(title).font(.system(size:16,weight:.semibold));Spacer();IconButton(icon:"xmark",help:"关闭"){dismiss()} }
            .padding(.horizontal,23).frame(height:59).overlay(alignment:.bottom){Hairline()}
    }
}
struct Input:View {
    var name:String
    @Binding var value:String
    var hint:String
    init(_ name:String,_ text:Binding<String>,_ hint:String = "") { self.name = name; _value = text; self.hint = hint }
    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            Text(name).font(.system(size:13,weight:.medium))
            TextField(hint,text:$value).framedInput().accessibilityLabel(name)
        }
    }
}
struct FormEditor:View {
    @ObservedObject var e:Engine
    @State var p:Profile
    @State var token:String
    @State var rule:Rule?
    @Environment(\.dismiss) var dismiss
    @State var message = ""
    @State var tested = ""
    @State var probe:NWConnection?
    @State var confirm = false
    @State var deleting = false
    let types = ["http","tcp","udp","https"]
    var exists:Bool { e.profiles.contains{$0.id == p.id} }
    var editing:Bool {p.rules.contains{$0.id == rule?.id}}
    var title:String { rule == nil ? (exists ? "编辑服务器" : "添加服务器") : (editing ? "编辑映射" : "新建映射") }
    func option(_ label:String,_ tip:String,_ value:Binding<Bool>) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:4) {Text(label);Text(tip).font(.system(size:12)).foregroundColor(.muted)}
            Spacer()
            Toggle(label,isOn:value).labelsHidden().toggleStyle(DeskSwitch()).accessibilityLabel(label)
        }.frame(minHeight:44).overlay(alignment:.bottom){Hairline()}
    }
    var serverFields: some View {
        VStack(alignment:.leading,spacing:15) {
            Input("服务器名称",$p.name,"例如：开发环境")
            HStack(spacing:14){Input("服务器地址",$p.host,"frp.example.net");Input("端口",$p.port).frame(width:112)}
            VStack(alignment:.leading,spacing:7) {
                Text("Token").font(.system(size:13,weight:.medium))
                SecureField("可选",text:$token).framedInput()
                Text("保存后由 macOS 钥匙串保管。").font(.system(size:12)).foregroundColor(.muted)
            }
            option("使用 TLS","加密客户端与服务器之间的连接。",$p.tls)
            if !tested.isEmpty {Notice(text:tested,info:true)}
        }.onChange(of:p.host+p.port){ _ in probe?.cancel();probe = nil; tested = "" }
    }
    func fields(_ r: Binding<Rule>) -> some View {
        VStack(alignment:.leading,spacing:13) {
            Segments(types.map{$0.uppercased()},Binding(get:{types.firstIndex(of:r.wrappedValue.kind) ?? 0},set:{r.wrappedValue.kind = types[$0];message = ""}))
            Input("映射名称",r.name,"例如：web_shop")
            HStack(spacing:14) {Input("本地地址",r.ip);Input("本地端口",r.port).frame(width:130)}
            if r.wrappedValue.web {
                Input("自定义域名",r.domain,"m.example.net")
                if r.wrappedValue.kind == "http" {
                    Input("匹配路径",Binding(get:{r.wrappedValue.locations ?? ""},set:{r.wrappedValue.locations = $0}),"/shop，多个路径用英文逗号分隔")
                    option("移除路径前缀","例如 /shop/list 转发为 /list。",Binding(get:{r.wrappedValue.stripPrefix ?? false},set:{r.wrappedValue.stripPrefix = $0}))
                }
            } else {
                Input("远程端口",r.remote,"1–65535")
            }
            option("启用映射","启用后外部用户可能访问此服务。",r.enabled)
        }
    }
    var body:some View {
        VStack(spacing:0) {
            SheetTitle(title)
            VStack(alignment:.leading,spacing:12) {
                if let r = Binding($rule) {fields(r)} else {serverFields}
                if !message.isEmpty {
                    if let r = rule, !r.web, let n = UInt16(r.remote), p.rules.contains(where:{$0.id != r.id && $0.kind == r.kind && $0.remote == r.remote && $0.enabled}), let free = nextPort(n,r.kind) {
                        Notice(text:message,label:"改用 \(free)"){rule?.remote = String(free);message = ""}
                    } else {Notice(text:message)}
                }
            }.padding(22)
            Hairline()
            HStack {
                if rule == nil {Button(probe == nil ? "测试连接" : "测试中…"){test()}.disabled(probe != nil).buttonStyle(.plain).foregroundColor(.selectedInk)}
                if editing { Button("删除映射…"){deleting = true;confirm = true}.buttonStyle(.plain).foregroundColor(.red) }
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button(e.wanted ? "检查并应用" : "保存"){prepare()}.buttonStyle(DeskButton(primary:true)).keyboardShortcut(.defaultAction)
            }.padding(.horizontal,23).frame(height:63)
        }.frame(width:495).background(Color.paper)
        .alert(deleting ? "删除映射？" : "应用变更？",isPresented:$confirm) {
            Button("取消",role:.cancel){deleting = false}
            Button(deleting ? "删除" : "确认应用",role:deleting ? .destructive : nil){save()}
        } message:{Text(e.wanted ? (p.id == e.selected ? "应用后 frpc 将重新连接，其他映射会短暂中断。" : "保存将断开当前服务器并切换到新配置。") : "将移除此映射，不影响本地服务。")}
        .onDisappear{probe?.cancel()}
    }
    func nextPort(_ n:UInt16,_ kind:String) -> Int? {
        let used = Set(p.rules.filter{$0.enabled && $0.kind == kind}.compactMap{Int($0.remote)})
        return ((Int(n)+1)..<65536).first{!used.contains($0)}
    }
    func candidate() -> Profile {
        var updated = p
        if let r = rule {
            if let i = updated.rules.firstIndex(where:{$0.id == r.id}) {
                if deleting { updated.rules.remove(at:i) } else { updated.rules[i] = r }
            } else { updated.rules.append(r) }
        }
        return updated
    }
    func prepare(){
        deleting = false
        do { _ = try candidate().ini(token); if e.wanted {confirm = true} else {save()} }
        catch {message = error.localizedDescription}
    }
    func save(){
        do {try e.save(candidate(),token:rule == nil ? token : nil);dismiss()}
        catch {message = error.localizedDescription}
    }
    func test(){
        guard !p.host.isEmpty,let n = UInt16(p.port),n > 0,let port = NWEndpoint.Port(rawValue:n) else { message = "请填写服务器地址和有效端口。"; return }
        message = ""; tested = ""
        let c = NWConnection(host:NWEndpoint.Host(p.host),port:port,using:.tcp)
        probe = c
        func finish(_ ok:Bool){
            guard probe === c else {return}
            probe = nil; c.stateUpdateHandler = nil; c.cancel()
            if ok {tested = "服务器端口可达，Token 和 TLS 将在正式连接时验证。"}
            else {message = "端口无法连接，请检查服务器地址、端口和网络。"}
        }
        c.stateUpdateHandler = { state in
            switch state {case .ready:finish(true);case .failed(_),.waiting(_):finish(false);default:break}
        }
        c.start(queue:.main)
        DispatchQueue.main.asyncAfter(deadline:.now()+5){finish(false)}
    }
}
