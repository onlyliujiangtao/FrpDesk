import SwiftUI

extension Desk {
    func editServer(_ p:Profile) {
        do { editor = .server(p,try Vault.read(p.id)) } catch { e.error = error.localizedDescription }
    }
    func removeServer(_ p:Profile) {
        let native = p.nativeFile != nil
        request = Request(title:native ? "取消关联？" : "删除服务器？",message:native ? "停止当前连接并保留原文件。" : "将删除 \(p.name) 和它的 \(p.rules.count) 条映射，以及保存的 Token。此操作无法撤销。",button:native ? "取消关联" : "删除服务器",destructive:true){e.remove()}
    }
    func connectionButton() -> some View {
        Button { e.wanted ? e.stop() : e.start() } label:{
            Label(e.wanted ? (e.state == "已连接" ? "断开连接" : "取消连接") : "连接",systemImage:e.wanted ? "power" : "bolt")
        }.buttonStyle(DeskButton(primary:!e.wanted))
    }
    func summary(_ p:Profile) -> some View {
        HStack(spacing:10) {
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    Text(p.name).font(.system(size:25,weight:.bold)).lineLimit(1)
                    DotStatus(e.state,e.state == "已连接" ? .positive : e.state == "未连接" ? .muted : .warningInk)
                        .padding(.horizontal,9).padding(.vertical,4).background(e.state == "已连接" ? Color.positive.opacity(0.08) : .soft,in:RoundedRectangle(cornerRadius:6))
                }
                HStack(spacing:9) {
                    Text(p.host+":"+p.port).font(.system(size:12,design:.monospaced)).textSelection(.enabled).lineLimit(1)
                    Text("·")
                    Label(p.tls ? "TLS" : "未启用 TLS",systemImage:p.tls ? "checkmark.shield" : "shield.slash")
                    if let since = e.connectedAt {
                        Text("·")
                        TimelineView(.periodic(from:since,by:60)) { time in
                            let m = max(0,Int(time.date.timeIntervalSince(since))/60)
                            Text(m < 1 ? "刚刚连接" : "已连接 " + (m >= 60 ? "\(m/60) 小时 " : "") + "\(m%60) 分钟")
                        }
                    }
                }.foregroundColor(.muted).font(.system(size:12))
            }
            Spacer()
            connectionButton()
            Menu {
                Button("编辑服务器"){editServer(p)}
                Button("重新连接"){e.start()}
                Button("导出配置"){export(p)}
                Divider()
                Button("删除服务器…",role:.destructive){removeServer(p)}
            } label: {Image(systemName:"ellipsis").frame(width:26,height:30)}
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("服务器操作")
        }.frame(height:105)
    }
    func bad(_ r:Rule) -> Bool { r.enabled && (e.failed.contains(r.name) || e.unavailable.contains(r.name)) }
    func active(_ r:Rule) -> Bool { r.enabled && e.online.contains(r.name) && !bad(r) }
    func visible(_ p:Profile) -> [Rule] {
        p.rules.filter { r in
            guard filter == 0 || filter == 1 && active(r) || filter == 2 && bad(r) || filter == 3 && !r.enabled else { return false }
            return search.isEmpty || [r.name,r.kind,r.local,r.address(p.host),r.paths.joined(separator:",")].joined(separator:" ").localizedCaseInsensitiveContains(search)
        }
    }
    func dashboard(_ p:Profile) -> some View {
        let good = p.rules.filter(active).count
        let badRules = p.rules.filter(bad)
        let off = p.rules.filter{!$0.enabled}.count
        let filtered = visible(p)
        return VStack(spacing:0) {
            VStack(spacing:0) {
                summary(p)
                if e.state == "连接中断" || e.state == "5 秒后重试" {
                    Notice(text:e.logs.suffix(4).contains(where:{$0.contains("token in login")}) ? "认证失败，请检查 Token。已暂停重试。" : "无法连接服务器，请检查地址、端口和运行日志。",label:"检查配置"){ editServer(p) }.padding(.bottom,12)
                } else if let r = badRules.first {
                    Notice(text:r.name + (e.failed.contains(r.name) ? " · 注册失败，请查看服务器返回的错误。" : " · 本地端口 \(r.port) 连接失败。"),label:"查看原因"){inspect(r,true)}.padding(.bottom,12)
                }
                if p.rules.isEmpty { empty(p) }
                else {
                    HStack(spacing:10) {
                        if batch {
                            Text("已选 \(checked.count) 条")
                            Button("全选"){checked = Set(filtered.map(\.id))}
                            Button("启用"){change(p,checked,true)}.disabled(checked.isEmpty)
                            Button("停用"){change(p,checked,false)}.disabled(checked.isEmpty)
                            Spacer()
                            Button("完成"){ batch = false; checked = [] }.buttonStyle(.plain).foregroundColor(.selectedInk)
                        } else {
                            Segments(["全部  \(p.rules.count)","已注册  \(good)","异常  \(badRules.count)","停用  \(off)"],$filter)
                            Spacer()
                            SearchBox(text:$search)
                            IconButton(icon:"checklist",help:"批量管理"){batch = true}
                        }
                    }.padding(.bottom,16)
                    tableHeader
                    if filtered.isEmpty {
                        VStack(spacing:12) {
                            Image(systemName:"magnifyingglass").font(.title)
                            Text("没有匹配的映射").font(.headline)
                            Button("清除筛选"){search = ""; filter = 0}
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing:0) {
                                ForEach(filtered) { r in row(p,r); Hairline() }
                            }
                        }
                    }
                }
            }.padding(.horizontal,29)
            Hairline()
            HStack(spacing:15) {
                DotStatus("\(good) 条已注册",good > 0 ? .positive : .muted)
                DotStatus("\(off) 条停用")
                Spacer()
                Button { e.check() } label:{ Label(e.checking ? "检测中…" : "检测本地端口",systemImage:"waveform.path.ecg") }.disabled(e.checking || !p.rules.contains{$0.enabled && $0.kind != "udp"})
                Divider().frame(height:16)
                Button { logQuery = ""; e.page = 1 } label:{Label("查看日志",systemImage:"terminal")}
            }.font(.system(size:12)).buttonStyle(.plain).foregroundColor(.muted).padding(.horizontal,29).frame(height:54)
        }.onChange(of:e.checking) { checking in
            if !checking && !e.checked.isEmpty && detail == nil { flash("检测了 \(e.checked.count) 个端口，\(e.unavailable.count) 个异常") }
        }
    }
    var tableHeader: some View {
        HStack(spacing:0) {
            Text("映射名称").frame(width:182,alignment:.leading)
            Text("本地地址").frame(width:169,alignment:.leading)
            Text("外部访问地址").frame(maxWidth:.infinity,alignment:.leading)
            Text("状态").frame(width:99,alignment:.leading)
            Text("启用").frame(width:78,alignment:.leading)
        }.font(.system(size:12)).foregroundColor(.muted).padding(.horizontal,10).frame(height:34).background(Color.soft,in:RoundedRectangle(cornerRadius:7))
    }
    func status(_ r: Rule) -> DotStatus {
        if !r.enabled { return DotStatus("已停用") }
        if e.failed.contains(r.name){return DotStatus("注册失败",.warningInk)}
        if e.unavailable.contains(r.name){return DotStatus("本地异常",.warningInk)}
        if e.online.contains(r.name){return DotStatus("已注册",.positive)}
        return DotStatus(e.wanted ? "等待注册" : "未连接")
    }
    func inspect(_ r:Rule,_ diagnose:Bool = false) {
        diagnosis = diagnose
        withAnimation(.easeOut(duration:0.18)){detail = r}
        if diagnose && r.kind != "udp" { e.check(r) }
    }
    func copy(_ value:String) { copyText(value); flash("已复制 "+value) }
    func change(_ p:Profile,_ ids:Set<UUID>,_ on:Bool) {
        var updated = p
        let affected = p.rules.filter{ids.contains($0.id) && $0.enabled != on}
        guard !affected.isEmpty else {flash("所选映射已处于目标状态");return}
        for i in updated.rules.indices where ids.contains(updated.rules[i].id) { updated.rules[i].enabled = on }
        let desc = (on ? "启用 " : "停用 ") + (affected.count == 1 ? affected[0].name : "\(affected.count) 条映射")
        let save = {
            do { try e.save(updated); resetList(); flash("已"+desc) } catch {e.error = error.localizedDescription}
        }
        if e.wanted { request = Request(title:"应用映射变更？",message:desc+"。frpc 需要重新连接，其他映射会短暂中断。",button:"应用并重连",action:save) }
        else { save() }
    }
    func delete(_ p:Profile,_ r:Rule) {
        request = Request(title:"删除映射？",message:"将从 \(p.name) 移除 \(r.name)。"+(e.wanted ? "其他映射会短暂中断。" : "本地服务不受影响。"),button:"删除映射",destructive:true) {
            var updated = p; updated.rules.removeAll{$0.id == r.id}
            do { try e.save(updated); resetList() } catch { e.error = error.localizedDescription }
        }
    }
    func edit(_ p:Profile,_ r:Rule) {detail = nil; editor = .mapping(p,r)}
    @ViewBuilder func actions(_ p:Profile,_ r:Rule) -> some View {
        Button("映射详情"){inspect(r)}
        Button("复制外部访问地址"){copy(r.address(p.host))}
        Button("编辑映射"){ edit(p,r) }
        Button("连接诊断"){inspect(r,true)}
        Divider()
        Button("删除映射…",role:.destructive){delete(p,r)}
    }
    func row(_ p:Profile,_ r:Rule) -> some View {
        let highlight = hovered == r.id || checked.contains(r.id)
        let address = r.address(p.host)
        let prefix = r.web ? r.domain : p.host+":"
        return HStack(spacing:0) {
            Button {
                if batch { if !checked.insert(r.id).inserted {checked.remove(r.id)} }
                else {inspect(r)}
            } label: {
                HStack(spacing:0) {
                    HStack(spacing:10) {
                        if batch {Image(systemName:checked.contains(r.id) ? "checkmark.square.fill" : "square").foregroundColor(.selectedInk)}
                        else {Image(systemName:r.web ? (r.kind == "https" ? "lock" : "globe") : (r.kind == "udp" ? "antenna.radiowaves.left.and.right" : "desktopcomputer")).tile(r.web ? .selectedInk : .positive)}
                        VStack(alignment:.leading,spacing:4) {
                            Text(r.name).font(.system(size:13,weight:.medium)).truncationMode(.middle).help(r.name)
                            Text(r.kind.uppercased()).font(.custom("Menlo",size:10)).foregroundColor(.muted)
                        }
                    }.padding(.trailing,12).frame(width:182,alignment:.leading)
                    HStack {Text(r.local).font(.custom("Menlo",size:12)); Spacer(); Image(systemName:"arrow.right").font(.system(size:12)).foregroundColor(.muted).padding(.trailing,18)}.frame(width:169).help(r.local)
                    HStack(spacing:0) {
                        Text(prefix).foregroundColor(.muted).truncationMode(.middle)
                        Text(String(address.dropFirst(prefix.count))).fontWeight(.semibold).layoutPriority(1)
                        if r.paths.count > 1 {Text(" +\(r.paths.count-1)").foregroundColor(.selectedInk)}
                    }.font(.custom("Menlo",size:12)).frame(maxWidth:.infinity,alignment:.leading).help(address)
                }.frame(height:62).contentShape(Rectangle())
            }.buttonStyle(.plain)
            IconButton(icon:"doc.on.doc",help:"复制外部地址"){copy(address)}.opacity(highlight ? 1 : 0).padding(.trailing,4)
            status(r).frame(width:99,alignment:.leading)
            Toggle(r.name,isOn:Binding(get:{r.enabled},set:{change(p,[r.id],$0)})).labelsHidden().toggleStyle(DeskSwitch()).accessibilityLabel("启用 "+r.name).frame(width:53,alignment:.leading).disabled(batch)
            Menu {actions(p,r)} label:{Image(systemName:"ellipsis").frame(width:25,height:30)}
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("映射操作")
        }.lineLimit(1).padding(.horizontal,10).background(highlight ? Color.tintFill : .clear,in:RoundedRectangle(cornerRadius:7))
            .onHover { inside in if inside {hovered = r.id} else if hovered == r.id {hovered = nil} }
            .contextMenu {actions(p,r)}
    }
    func example(_ r:Rule) -> some View {
        let path = r.paths[0].trimmingCharacters(in:CharacterSet(charactersIn:"/"))
        let prefix = path.isEmpty ? "" : "/"+path
        let target = r.stripPrefix == true ? "" : prefix
        let value = "\(prefix)/items?id=1\n  ↓\n\(r.local)\(target)/items?id=1"
        return VStack(alignment:.leading) {
            Text("请求转发示例").font(.headline)
            Text(value).font(.custom("Menlo",size:12)).lineSpacing(5).frame(maxWidth:.infinity,alignment:.leading)
                .padding(14).background(Color.soft,in:RoundedRectangle(cornerRadius:9))
        }
    }
    func inspector(_ p:Profile,_ r:Rule) -> some View {
        VStack(spacing:0) {
            HStack {Text(diagnosis ? "连接诊断" : "映射详情").font(.headline); Spacer(); Button {detail = nil} label:{Image(systemName:"xmark").frame(width:26,height:26)}.buttonStyle(.plain).keyboardShortcut(.cancelAction).help("关闭")}.padding(.horizontal,23).frame(height:62)
            Hairline()
            ScrollView {
                VStack(alignment:.leading,spacing:10) {
                    HStack {Image(systemName:"point.3.connected.trianglepath.dotted").tile(); Text(r.name).font(.title3.bold());Spacer();status(r)}
                    if diagnosis {
                        Pair("本地端口",r.kind == "udp" ? "不检测 UDP" : e.checking ? "检测中…" : e.unavailable.contains(r.name) ? "连接失败" : e.checked.contains(r.name) ? "可达" : "未检测")
                        Pair("frps 登录",e.state)
                        Pair("映射注册",e.failed.contains(r.name) ? "失败" : e.online.contains(r.name) ? "已注册" : "未注册")
                        Pair("公网可达性","未检测")
                        Notice(text:e.failed.contains(r.name) ? "服务器拒绝注册，请在日志里检查端口或域名冲突。" : e.unavailable.contains(r.name) ? "请检查本地服务是否启动，以及地址和端口是否正确。" : "本地检测结果不代表公网可达。",info:!bad(r))
                        if r.kind != "udp" { Button("重新检测"){e.check(r)}.disabled(e.checking) }
                    } else {
                        Text("访问地址").font(.headline).padding(.top,9)
                        ForEach(r.paths,id:\.self) { path in
                            let value = r.web ? r.domain + (path == "/" ? "" : path) : r.address(p.host)
                            HStack { Text(value).font(.custom("Menlo",size:12)).textSelection(.enabled);Spacer();IconButton(icon:"doc.on.doc",help:"复制"){copy(value)} }.padding(10).background(Color.soft,in:RoundedRectangle(cornerRadius:9))
                        }
                        Pair("协议",r.kind.uppercased())
                        Pair("本地服务",r.local)
                        if r.kind == "http" {
                            Pair("移除路径前缀",r.stripPrefix == true ? "已开启" : "关闭")
                            example(r)
                        }
                        HStack {Text("启用此映射");Spacer();Toggle("",isOn:Binding(get:{r.enabled},set:{change(p,[r.id],$0)})).toggleStyle(DeskSwitch())}
                    }
                    HStack {
                        Button("相关日志"){logQuery = r.name;e.page = 1}
                        Button(diagnosis ? "返回详情" : "连接诊断"){inspect(r,!diagnosis)}
                    }.buttonStyle(.plain).foregroundColor(.selectedInk).padding(.top,9)
                }.padding(23)
            }
            Hairline()
            HStack {Button("删除"){delete(p,r)}.buttonStyle(.plain).foregroundColor(.red);Spacer();Button("关闭"){detail = nil};Button("编辑映射"){edit(p,r)}.buttonStyle(DeskButton(primary:true))}.padding(16)
        }.frame(width:410).background(Color.paper.shadow(color:.black.opacity(0.13),radius:16,x:-8))
    }
}
