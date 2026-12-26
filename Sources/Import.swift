import SwiftUI
import UniformTypeIdentifiers

struct ReferenceView: View {
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(spacing:0) {
            SheetTitle("frpc 0.38.0 · 配置支持范围")
            VStack(alignment:.leading,spacing:0){
                Pair("可视化编辑","TCP · UDP · HTTP · HTTPS")
                Pair("原生扩展类型","STCP · SUDP · XTCP · TCPMUX")
                Pair("原生规则","批量端口、访问者、健康检查、负载均衡")
                Pair("传输协议","TCP · KCP · WebSocket")
                Pair("客户端插件","7 种，包含 static_file、https2http 等")
                Pair("其他配置","TLS 证书、OIDC、请求头改写、includes")
                Notice(text:"strip_prefix 为表单扩展。原生模式遵循官方内核行为。",info:true).padding(.top,16)
                Link("查看官方完整配置",destination:URL(string:"https://github.com/fatedier/frp/blob/v0.38.0/conf/frpc_full.ini")!).padding(.top,14)
            }.padding(22)
        }.frame(width:540).background(Color.paper)
    }
}

struct ImportView: View {
    @ObservedObject var e:Engine
    @Environment(\.dismiss) var dismiss
    @State var mode = 0
    @State var url: URL?
    @State var plan:ImportPlan?
    @State var error = ""
    @State var drag = false
    @State var reference = false
    @State var confirm = false
    @State var skip = false

    func choose(){
        let panel = NSOpenPanel()
        if panel.runModal() == .OK,let file = panel.url { load(file) }
    }
    func load(_ file: URL) {
        url = file; plan = nil; error = ""; skip = false
        do {
            if mode == 1 { _ = try NativeINI(file) }
            else { plan = try ImportPlan(String(contentsOf:file,encoding:.utf8),name:file.deletingPathExtension().lastPathComponent,current:e.current) }
        } catch {self.error = error.localizedDescription}
    }
    func save(){
        do {
            if let plan {
                let profile = try plan.result()
                if plan.token == nil && e.selected != profile.id {throw Issue("所选服务器已更改，请重新导入。")}
                try e.save(profile,token:plan.token)
                if !e.wanted && !plan.selection.isEmpty { e.error = "已添加 \(plan.selection.count) 条映射。请确认服务和访问权限后再连接。" }
            } else if let url,mode == 1 {try e.link(NativeINI(url))}
            else {return}
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
    var picker: some View {
        VStack(alignment:.leading,spacing:16) {
            Segments(["可视化导入","关联原生 INI"],$mode)
            VStack(spacing:11) {
                Image(systemName:"doc.badge.plus").font(.system(size:29))
                Text("将 frpc.ini 拖到此处").fontWeight(.semibold)
                Button("选择文件"){choose()}
            }.foregroundColor(.selectedInk).frame(maxWidth:.infinity).padding(27)
                .background(drag ? Color.selectionFill : Color.tintFill,in:RoundedRectangle(cornerRadius:12))
                .overlay(RoundedRectangle(cornerRadius:12).stroke(Color.selectedInk.opacity(0.6),style:StrokeStyle(lineWidth:1.2,dash:[5])))
                .onDrop(of:[UTType.fileURL],isTargeted:$drag) { items in
                    guard let item = items.first else { return false }
                    item.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier) { data,_ in
                        guard let data,let url = URL(dataRepresentation:data,relativeTo:nil),url.isFileURL else {return}
                        DispatchQueue.main.async {load(url)}
                    }
                    return true
                }
            Text(mode == 0 ? "导入完整 INI 新建服务器，或向当前表单服务器追加映射片段。保存前可逐条确认。" : "保留插件、访问者和 includes。每次连接时从源文件目录读取最新配置。").foregroundColor(.muted)
            Button("查看 0.38.0 支持范围"){reference = true}.buttonStyle(.plain).foregroundColor(.selectedInk)
        }
    }
    func review(_ value:ImportPlan) -> some View {
        VStack(alignment:.leading,spacing:10) {
            Text((value.token == nil ? "追加到 " : "新建服务器 ")+value.base.name+" · 已选 \(value.selection.count) 条").font(.headline)
            HStack { Text("映射名称").frame(width:180,alignment:.leading);Text("本地服务").frame(width:142,alignment:.leading);Text("外部访问地址");Spacer();Text("导入结果") }.font(.system(size:12)).foregroundColor(.muted)
            ScrollView {
                VStack(spacing:0) {
                    ForEach(value.additions.filter{!skip || value.conflicts[$0.id] == nil}) { r in
                        HStack {
                            Toggle(r.name,isOn:Binding(get:{value.selection.contains(r.id)},set:{enabled in
                                if enabled {plan?.selection.insert(r.id)} else {plan?.selection.remove(r.id)}
                            })).toggleStyle(.checkbox).frame(width:180,alignment:.leading).disabled(value.conflicts[r.id] != nil)
                            Text(r.local).frame(width:142,alignment:.leading)
                            Text(r.address(value.base.host)).truncationMode(.middle).help(r.address(value.base.host))
                            Spacer()
                            Text(value.conflicts[r.id] == nil ? "可新增" : "冲突").foregroundColor(value.conflicts[r.id] == nil ? .positive : .warningInk)
                        }.lineLimit(1).font(.system(size:12)).frame(height:38)
                        Hairline()
                    }
                }
            }.frame(height:CGFloat(min(7,value.additions.count))*39)
            if let reason = value.conflicts.values.sorted().first,!skip {
                Notice(text:reason,label:"跳过冲突项"){skip = true}
            } else {
                Notice(text:"不会覆盖现有映射。VNC 端口 5900 默认不勾选，确认访问权限后再启用。",info:true)
            }
        }
    }
    var body: some View {
        VStack(spacing:0) {
            SheetTitle(url == nil ? "导入配置" : mode == 0 ? "确认导入" : "关联原生 INI")
            VStack(alignment:.leading,spacing:15) {
                if let url {
                    HStack {
                        Image(systemName:"doc.text").tile()
                        Text(url.lastPathComponent).lineLimit(1).help(url.path)
                        Spacer()
                        Button("更换文件"){self.url = nil; plan = nil; error = ""}.buttonStyle(.plain).foregroundColor(.selectedInk)
                    }.padding(12).background(Color.soft,in:RoundedRectangle(cornerRadius:9))
                    if let plan { review(plan) }
                    else if mode == 1 {
                        Pair("读取方式","连接时读取最新内容")
                        Pair("相对路径","以原文件目录为准")
                        Pair("编辑方式","在原文件中修改")
                        Notice(text:"请只关联可信文件，原生模式不执行 strip_prefix 扩展。")
                        Button("显示源文件"){NSWorkspace.shared.activateFileViewerSelecting([url])}
                    }
                    if mode == 0 && (plan == nil || plan?.conflicts.isEmpty == false) {
                        Button("改用原生 INI"){mode = 1;load(url)}
                    }
                } else {picker}
                if !error.isEmpty {Notice(text:error)}
            }.padding(22)
            if url != nil {
                Hairline()
                HStack {
                    Spacer(); Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                    Button(mode == 1 ? "校验并关联" : "保存所选配置"){ if e.wanted {confirm = true} else {save()} }.buttonStyle(DeskButton(primary:true)).disabled(mode == 0 && plan == nil)
                }.padding(16)
            }
        }.frame(width:plan == nil ? 500 : 700).background(Color.paper)
        .sheet(isPresented:$reference){ReferenceView()}
        .alert("应用导入配置？",isPresented:$confirm) {
            Button("取消",role:.cancel){};Button("继续"){save()}
        } message:{Text(plan?.base.id == e.selected ? "追加后将重新连接，所选映射会立即生效。" : "将断开现有连接并切换到新配置。")}
    }
}
