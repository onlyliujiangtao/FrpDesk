import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

extension Desk {
    func option(_ title:String,_ help:String,_ value:Binding<Bool>) -> some View {
        setting(title,help){Toggle(title,isOn:value).labelsHidden().toggleStyle(DeskSwitch()).accessibilityLabel(title)}
    }
    func setting<Controls: View>(_ title:String,_ help:String,@ViewBuilder controls:()->Controls) -> some View {
        HStack(spacing:10) {
            VStack(alignment:.leading,spacing:5) {
                Text(title).fontWeight(.medium)
                Text(help).font(.system(size:12)).foregroundColor(.muted)
            }
            Spacer();controls()
        }.frame(height:69).overlay(alignment:.bottom){Hairline()}
    }
    func heading(_ title:String) -> some View {
        Text(title).font(.system(size:13,weight:.semibold)).foregroundColor(.muted).padding(.top,24).padding(.bottom,5)
    }
    var preferences:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:0) {
                if tab == 0 {
                    heading("启动与连接")
                    option("登录 Mac 时自动启动","由 macOS 登录项管理，首次开启可能需要批准。",Binding(get:{e.login},set:{e.setLogin($0)}))
                    option("启动后自动连接","恢复上次选中的服务器及已启用映射。",$connect)
                    option("连接中断后自动重试","启动失败后每 5 秒重试一次。手动断开后停止重试。",$retry)
                    heading("菜单栏与通知")
                    option("启动时仅显示菜单栏图标","点击菜单栏图标可以重新打开主窗口。",$silent)
                    option("关闭窗口后继续运行","保留现有连接，退出应用时断开。",$background)
                    option("连接异常时通知我","连接中断或映射注册失败时发送系统通知。",$notify)
                    Notice(text:"菜单栏可查看连接状态、复制访问地址和断开连接。",info:true).padding(.top,16)
                } else { configSettings }
            }.padding(.horizontal,29).padding(.bottom,16)
        }
    }
    var configSettings:some View {
        VStack(alignment:.leading,spacing:0) {
            heading("个性化")
            setting("外观","只影响 FrpDesk 的显示。") {
                let choices = ["light","dark","system"]
                Segments(["浅色","深色","跟随系统"],Binding(get:{choices.firstIndex(of:theme) ?? 0},set:{theme = choices[$0]})).onChange(of:theme){applyTheme($0)}
            }
            option("关闭窗口时确认","避免误停正在使用的服务。",$askClose)
            heading("配置管理")
            setting("导入配置","导入表单规则，或关联完整的原生 INI。") {
                Button {editor = .importer} label:{Label("导入配置",systemImage:"square.and.arrow.down")}
            }
            setting("导出当前服务器","仅导出已启用的表单映射，不含 Token。") {
                Button("导出 INI"){if let p = e.current {export(p)}}.disabled(e.current == nil || e.current?.nativeFile != nil)
            }
            setting("备份与恢复","保存全部表单服务器及映射。原生文件需单独备份。"){
                Button("恢复备份"){restore()}
                Button("创建备份"){backup()}
            }
            heading("关于")
            setting("FrpDesk","内置 frpc 0.38.0 · macOS 13 及以上"){
                Button("支持的规则"){editor = .reference}.buttonStyle(.plain).foregroundColor(.selectedInk)
            }
        }
    }
    func write(_ data:Data,_ name:String) {
        let panel = NSSavePanel();panel.nameFieldStringValue = name
        guard panel.runModal() == .OK,let url = panel.url else {return}
        do {try data.write(to:url,options:.atomic);flash("已保存 "+url.lastPathComponent)}
        catch {e.error = error.localizedDescription}
    }
    func export(_ p:Profile) {
        request = Request(title:"导出当前服务器",message:"导出 \(p.name) 已启用的映射，不含 Token。单独运行官方 frpc 不会执行 strip_prefix 扩展。",button:"导出 INI"){
            do{write(Data(try p.ini("",export:true).utf8),"frpc.ini")}catch{e.error = error.localizedDescription}
        }
    }
    func backup() {
        let profiles = e.profiles.filter{$0.nativeFile == nil}
        request = Request(title:"创建配置备份",message:"备份 \(profiles.count) 台表单服务器及映射状态。不会包含 Token 或原生文件。",button:"选择保存位置"){
            do {write(try JSONEncoder().encode(profiles),"FrpDesk.json")}catch{e.error = error.localizedDescription}
        }
    }
    func restore() {
        let panel = NSOpenPanel();panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK,let url = panel.url else {return}
        do {
            var items = try JSONDecoder().decode([Profile].self,from:Data(contentsOf:url))
            guard !items.isEmpty else {throw Issue("备份为空。")}
            for i in items.indices {
                items[i].id = UUID()
                items[i].name += "（恢复）"
                _ = try items[i].ini("")
                guard Set(items[i].rules.map(\.id)).count == items[i].rules.count else {throw Issue("备份映射重复")}
            }
            let summary = items.prefix(5).map(\.name).joined(separator:"、")
            request = Request(title:"恢复 \(items.count) 台服务器？",message:summary+"。保留现有配置，恢复后请重新填写 Token。",button:"恢复为副本"){
                do {
                    let combined = e.profiles + items
                    UserDefaults.standard.set(try JSONEncoder().encode(combined),forKey:"profiles")
                    e.profiles = combined
                    if e.selected == nil {e.select(items.first?.id)}
                    flash("已恢复配置副本")
                } catch {e.error = error.localizedDescription}
            }
        } catch {e.error = error.localizedDescription}
    }
    func exportLogs(){
        write(Data(e.logs.map{LogLine($0).safe}.joined(separator:"\n").utf8),"FrpDesk.log")
    }
    func linked(_ p:Profile,_ file:URL) -> some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text(p.name).font(.title.bold()).lineLimit(1)
                Text("原生 INI").foregroundColor(.selectedInk)
                Text(e.state).foregroundColor(.muted)
                Spacer()
                Button("显示源文件"){NSWorkspace.shared.activateFileViewerSelecting([file])}
                connectionButton()

            }
            Text(file.path).textSelection(.enabled).foregroundColor(.muted)
            Notice(text:"由 frpc 0.38.0 读取，编辑源文件后重新连接生效。",info:true,label:"重新校验"){
                do {try NativeINI(file).verify();flash("语法校验通过")}catch{e.error = error.localizedDescription}
            }
            if let config = try? NativeINI(file) {
                Text("主文件配置段").fontWeight(.medium)
                ScrollView {
                    VStack(alignment:.leading,spacing:13){
                        ForEach(Array(config.sections.enumerated()),id:\.offset){_,name in
                            Text("["+name+"]").font(.custom("Menlo",size:13)).frame(maxWidth:.infinity,alignment:.leading)
                            Hairline()
                        }
                    }
                }
            } else { Text("无法读取原文件，请检查文件位置。").foregroundColor(.warningInk);Spacer() }
            Text("仅显示主文件配置段。原生模式不执行 FrpDesk 的路径前缀移除扩展。").foregroundColor(.muted)
            HStack {Button("支持的规则"){editor = .reference}; Spacer();Button("取消关联"){removeServer(p)};Button("查看日志"){logQuery = "";e.page = 1}}
        }.padding(29)
    }
}
