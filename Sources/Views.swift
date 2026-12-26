import SwiftUI
import ServiceManagement

enum Editor: Identifiable {
    case server(Profile,String), mapping(Profile,Rule), importer, reference
    var id: Int { switch self { case .server: return 1; case .mapping: return 2; case .importer: return 3; case .reference: return 4 } }
}
struct Request: Identifiable {
    let id = UUID()
    var title:String, message:String, button:String
    var destructive = false
    var action:()->Void
}
struct Desk: View {
    @ObservedObject var e: Engine
    @State var editor: Editor?
    @State var request: Request?
    @State var detail: Rule?
    @State var diagnosis = false
    @State var hovered: UUID?
    @State var checked = Set<UUID>()
    @State var batch = false
    @State var search = ""
    @State var filter = 0
    @State var tab = 0
    @State var logQuery = ""
    @State var toast = ""
    @State var toastID = UUID()
    @AppStorage("theme") var theme = "light"
    @AppStorage("connect") var connect = false
    @AppStorage("retry") var retry = true
    @AppStorage("background") var background = true
    @AppStorage("silent") var silent = false
    @AppStorage("notify") var notify = false
    @AppStorage("askClose") var askClose = true

    func flash(_ message:String) {
        let id = UUID()
        toastID = id; toast = message
        DispatchQueue.main.asyncAfter(deadline:.now()+2) { if toastID == id { toast = "" } }
    }
    func resetList() { detail = nil; filter = 0; checked = []; batch = false; search = ""; hovered = nil }
    func item(_ title:String,_ icon:String,_ page:Int) -> some View {
        let active = e.page == page
        return Button { e.page = page; logQuery = "" } label: {
            HStack(spacing:11) {
                Image(systemName:icon).frame(width:17).foregroundColor(active ? .selectedInk : .muted)
                Text(title).fontWeight(active ? .semibold : .regular); Spacer()
            }.foregroundColor(active ? .selectedInk : .primaryInk).padding(.horizontal,12).frame(height:39)
                .background(active ? Color.selectionFill : .clear,in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    func select(_ p:Profile) {
        if e.selected == p.id { e.page = 0; return }
        if e.wanted {
            request = Request(title:"切换到\(p.name)？",message:"当前服务器上的映射会全部断开。切换后保持离线，等待你手动连接。",button:"断开并切换"){e.select(p.id)}
        } else { e.select(p.id) }
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:3) {
            HStack(spacing:11) {
                Image(systemName:"arrow.left.arrow.right").font(.system(size:19,weight:.medium)).foregroundColor(.white)
                    .frame(width:36,height:36).background(LinearGradient(colors:[.ink(0x8794ff,0x8794ff),.accentInk,.ink(0x393abc,0x393abc)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:10))
                    .shadow(color:Color.accentInk.opacity(0.2),radius:3,y:2)
                Text("FrpDesk").font(.system(size:20,weight:.bold)).tracking(-0.7)
            }.padding(.leading,9).padding(.top,60).padding(.bottom,23)
            item("端口映射","arrow.left.arrow.right",0)
            item("运行日志","terminal",1)
            HStack {
                Text("服务器").font(.system(size:12,weight:.semibold)).foregroundColor(.muted)
                Spacer()
                IconButton(icon:"plus",help:"添加服务器"){editor = .server(Profile(),"")}
            }.padding(.leading,12).padding(.trailing,4).padding(.top,16)
            ScrollView {
                VStack(spacing:3) {
                    ForEach(e.profiles) { p in
                        Button { select(p) } label: {
                            HStack(spacing:11) {
                                Circle().fill(e.selected == p.id && e.state == "已连接" ? Color.ink(0x22b488,0x45cc99) : Color.ink(0xaab2c1,0x738194)).frame(width:7,height:7)
                                Text(p.name).font(.system(size:13,weight:.medium)).lineLimit(1)
                                Spacer()
                                if e.selected == p.id { Image(systemName:"checkmark").font(.system(size:11)).foregroundColor(.muted) }
                            }.padding(.horizontal,12).frame(height:39).background(e.selected == p.id ? Color.paper.opacity(0.55) : .clear,in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            item("设置","slider.horizontal.3",2)
            Label("frpc 0.38.0",systemImage:"shippingbox").font(.system(size:11,design:.monospaced)).foregroundColor(.muted).padding(.leading,12).padding(.top,9)
        }.padding(.horizontal,14).padding(.bottom,16).frame(width:223).background(Color.rail)
    }
    var header: some View {
        HStack(spacing:9) {
            Text(["端口映射","运行日志","设置"][e.page]).font(.system(size:16,weight:.semibold))
            Spacer()
            if e.page == 0 {
                Button { editor = .importer } label: { Label("导入",systemImage:"square.and.arrow.down") }
                if let p = e.current,p.nativeFile == nil {
                    Button { editor = .mapping(p,Rule(kind:"http")) } label: { Label("新建映射",systemImage:"plus") }.buttonStyle(DeskButton(primary:true))
                }
            } else if e.page == 2 { Segments(["启动与后台","外观与配置"],$tab) }
            else {
                Button { exportLogs() } label:{Label("导出脱敏日志",systemImage:"square.and.arrow.down")}
                IconButton(icon:"trash",help:"清空日志"){request = Request(title:"清空运行日志？",message:"仅清除内存中的记录，不影响映射和配置。",button:"清空",destructive:true){e.clearLogs()}}
            }
        }.padding(.horizontal,29).frame(height:67).overlay(alignment:.bottom){Hairline()}
    }
    func empty(_ p: Profile?) -> some View {
        VStack(spacing:13) {
            HStack(spacing:0) {
                Image(systemName:"desktopcomputer").frame(width:46,height:46).overlay(Circle().stroke(Color.selectedInk.opacity(0.38)))
                Path { path in path.move(to:.zero); path.addLine(to:CGPoint(x:45,y:0)) }.stroke(style:StrokeStyle(lineWidth:1,dash:[4,4])).frame(width:45,height:1)
                Image(systemName:"arrow.left.arrow.right").font(.system(size:30)).foregroundColor(.white).frame(width:62,height:62).background(Color.accentInk,in:RoundedRectangle(cornerRadius:18))
                Path { path in path.move(to:.zero); path.addLine(to:CGPoint(x:45,y:0)) }.stroke(style:StrokeStyle(lineWidth:1,dash:[4,4])).frame(width:45,height:1)
                Image(systemName:"server.rack").frame(width:46,height:46).overlay(Circle().stroke(Color.selectedInk.opacity(0.38)))
            }.font(.system(size:20)).foregroundColor(.selectedInk).padding(.bottom,20)
            Text(p == nil ? "连接你的第一台服务器" : "添加第一条映射").font(.system(size:24,weight:.bold))
            Text(p == nil ? "导入已有的 frpc.ini，或手动填写服务器地址和认证信息。" : "选择本地服务，再设置供外部访问的端口或域名。").font(.system(size:13)).foregroundColor(.muted)
            HStack {
                Button { editor = .importer } label:{Label("导入 INI",systemImage:"square.and.arrow.down")}
                Button { if let p {editor = .mapping(p,Rule(kind:"http"))} else {editor = .server(Profile(),"")} } label:{Label(p == nil ? "添加服务器" : "新建映射",systemImage:"plus")}.buttonStyle(DeskButton(primary:true))
            }.padding(.top,10)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var body: some View {
        HStack(spacing:0) {
            sidebar
            VStack(alignment:.leading,spacing:0) {
                header
                if e.page == 2 { preferences }
                else if e.page == 1 { LogView(e:e,query:$logQuery) }
                else if let p = e.current {
                    if let url = p.nativeFile { linked(p,url) }
                    else { dashboard(p) }
                } else { empty(nil) }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }.background(Color.paper)
        .overlay(alignment:.trailing) {
            if let r = detail, let p = e.current {
                ZStack(alignment:.trailing) {
                    Color.black.opacity(0.18).onTapGesture { detail = nil }
                    inspector(p,r).transition(.move(edge:.trailing))
                }
            }
        }
        .overlay(alignment:.bottom) {
            if !toast.isEmpty { Text(toast).padding(11).foregroundColor(.white).background(Color.black.opacity(0.82),in:RoundedRectangle(cornerRadius:10)).padding(.bottom,22).allowsHitTesting(false) }
        }
        .font(.system(size:14)).foregroundColor(.primaryInk).buttonStyle(DeskButton()).tint(.accentInk)
        .frame(minWidth:1030,minHeight:608).ignoresSafeArea()
        .onChange(of:e.current?.rules.map(\.id)){ _ in resetList() }
        .onChange(of:e.selected){ _ in resetList() }
        .onChange(of:e.page){ _ in detail = nil }
        .sheet(item:$editor) { edit in
            Group {
                switch edit {
                case let .server(p,t): FormEditor(e:e,p:p,token:t,rule:nil)
                case let .mapping(p,r): FormEditor(e:e,p:p,token:"",rule:r)
                case .importer: ImportView(e:e)
                case .reference: ReferenceView()
                }
            }.buttonStyle(DeskButton()).foregroundColor(.primaryInk).tint(.accentInk)
        }
        .alert(item:$request){ r in
            Alert(title:Text(r.title),message:Text(r.message),primaryButton:r.destructive ? .destructive(Text(r.button),action:r.action) : .default(Text(r.button),action:r.action),secondaryButton:.cancel(Text("取消")))
        }
        .alert("FrpDesk",isPresented:Binding(get:{!e.error.isEmpty},set:{if !$0 {e.error = ""}})){Button("好"){e.error = ""}} message:{Text(e.error)}
        .alert("需要批准登录项",isPresented:$e.loginApproval) {
            Button("打开系统设置"){SMAppService.openSystemSettingsLoginItems()}
            Button("稍后",role:.cancel){}
        } message:{Text("请在「系统设置 → 通用 → 登录项」中允许 FrpDesk。")}
    }
}
