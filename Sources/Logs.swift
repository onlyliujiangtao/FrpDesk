import SwiftUI
import Combine

struct LogLine: Identifiable {
    let id:Int
    let safe:String, level:String, time:String, source:String, message:String
    init(_ raw:String, index:Int = 0) {
        id = index
        let text = raw.replacingOccurrences(of:#"(?i)(token|password|authorization|secret|http_pwd|admin_pwd|sk)\s*[:=]\s*.*"#,with:"$1 = ••••",options:.regularExpression)
            .replacingOccurrences(of:#"\b(?:\d{1,3}\.){3}\d{1,3}\b"#,with:"[IP]",options:.regularExpression)
        safe = text
        level = text.contains("[E]") || text.contains("failed") || text.contains("start error") ? "ERROR" : text.contains("[W]") ? "WARN" : "INFO"
        time = text.range(of:#"\d\d:\d\d:\d\d"#,options:.regularExpression).map{String(text[$0])} ?? "—"
        let parts = text.components(separatedBy:"] ")
        let last = parts.dropLast().last?.components(separatedBy:"[").last ?? ""
        source = last.count < 2 || last.contains(".go:") || last.range(of:"^[0-9a-f]{16}$",options:.regularExpression) != nil ? "frpc" : last
        message = parts.last ?? text
    }
}
struct LogView:View {
    let e:Engine
    @Binding var query:String
    @State var filter = 0
    @State var paused = false
    @State var lines = [LogLine]()
    @State var selected:LogLine?
    private func refresh() {
        if e.logs.isEmpty { paused = false; lines = []; return }
        guard !paused else { return }
        let first = e.logSequence - e.logs.count + 1
        let next = max(first,(lines.last?.id ?? 0) + 1)
        if next > e.logSequence { return }
        lines.removeAll { $0.id < first }
        for id in next...e.logSequence {
            lines.append(LogLine(e.logs[id-first],index:id))
        }
    }
    var entries:[LogLine] {
        lines.reversed().filter {
            (filter == 0 || $0.level == (filter == 1 ? "WARN":"ERROR")) && (query.isEmpty || $0.safe.localizedCaseInsensitiveContains(query))
        }
    }
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:10) {
                Segments(["全部","警告","错误"],$filter)
                Spacer()
                SearchBox(text:$query,hint:"搜索日志")
                Button {paused.toggle(); if !paused {refresh()}} label:{ Label(!paused ? "暂停滚动":"继续滚动",systemImage:!paused ? "pause":"play") }
            }.padding(.top,26).padding(.bottom,16)
            HStack(spacing:0) {
                Text("时间").frame(width:95,alignment:.leading);Text("级别").frame(width:73,alignment:.leading)
                Text("来源").frame(width:148,alignment:.leading);Text("消息").frame(maxWidth:.infinity,alignment:.leading)
            }.font(.system(size:12)).foregroundColor(.muted).padding(.horizontal,10).frame(height:35).background(Color.soft,in:RoundedRectangle(cornerRadius:7))
            ScrollView {
                LazyVStack(spacing:0) {
                    let list = entries
                    if list.isEmpty {Text("暂无匹配的日志").foregroundColor(.muted).padding(30)}
                    ForEach(list) { line in
                        Button {selected = line} label:{
                            HStack(spacing:0) {
                                Text(line.time).font(.custom("Menlo",size:12)).frame(width:95,alignment:.leading)
                                Text(line.level).foregroundColor(line.level == "ERROR" ? .red : line.level == "WARN" ? .warningInk : .selectedInk).font(.custom("Menlo",size:11)).frame(width:73,alignment:.leading)
                                Text(line.source).frame(width:148,alignment:.leading)
                                Text(line.message).frame(maxWidth:.infinity,alignment:.leading)
                            }.lineLimit(1).font(.system(size:13)).padding(.horizontal,10).frame(height:47).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Hairline()
                    }
                }
            }
            Hairline()
            HStack {DotStatus(!paused ? "实时更新" : "已暂停",!paused ? .positive : .muted);Spacer();Text("仅保留最近 600 行 · 已隐藏 IP 和敏感字段").font(.system(size:12)).foregroundColor(.muted)}.frame(height:54)
        }.padding(.horizontal,29).onAppear {refresh()}
        .onReceive(e.logChanges.filter { e.logs.isEmpty }) {
            paused = false
            selected = nil
            lines = []
        }
        .onReceive(e.logChanges.throttle(for:.milliseconds(250),scheduler:RunLoop.main,latest:true)) { refresh() }
        .sheet(item:$selected){line in
            VStack(alignment:.leading,spacing:0) {
                SheetTitle("日志详情")
                VStack(alignment:.leading,spacing:8) {
                    Pair("时间",line.time);Pair("来源",line.source);Pair("日志级别",line.level)
                    ScrollView {Text(line.safe).font(.custom("Menlo",size:12)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:100).padding(12).background(Color.soft,in:RoundedRectangle(cornerRadius:9))
                    HStack {Spacer();Button("复制脱敏日志"){copyText(line.safe);selected = nil}.buttonStyle(DeskButton(primary:true))}
                }.padding(22)
            }.frame(width:500).background(Color.paper)
        }
    }
}
