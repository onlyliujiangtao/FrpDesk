import SwiftUI
import AppKit
import Combine
import UserNotifications
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let engine = Engine()
    var window: NSWindow?
    private var lastFrame: NSRect?
    let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    var subscriptions = Set<AnyCancellable>()
    let defaults = UserDefaults.standard
    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults:["background":true,"retry":true,"askClose":true])
        applyTheme(defaults.string(forKey:"theme") ?? "light")
        let menu = NSMenu(); menu.delegate = self; status.menu = menu
        let bar = NSMenu()
        let app = NSMenu(); let edit = NSMenu()
        for m in [app,edit] { let entry = NSMenuItem(); bar.addItem(entry); entry.submenu = m }
        app.addItem(withTitle:"打开主窗口",action:#selector(home),keyEquivalent:"o").target = self
        app.addItem(withTitle:"设置…",action:#selector(settings),keyEquivalent:",").target = self
        app.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        app.addItem(withTitle:"退出 FrpDesk",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        edit.title = "编辑"
        for (name,selector,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(selector),keyEquivalent:key)
        }
        NSApp.mainMenu = bar
        engine.$state.removeDuplicates().sink { [weak self] state in
            guard let self else {return}
            let symbol = state == "已连接" ? "arrow.left.arrow.right.circle.fill" : "arrow.left.arrow.right.circle"
            let image = NSImage(systemSymbolName:symbol,accessibilityDescription:state)?
                .withSymbolConfiguration(.init(pointSize:17,weight:.medium))
            image?.isTemplate = true
            self.status.button?.image = image
            self.status.button?.toolTip = "FrpDesk · "+state
            if state == "连接中断" { self.notify(state) }
        }.store(in:&subscriptions)
        engine.$failed.removeDuplicates().sink { [weak self] names in
            if !names.isEmpty { self?.notify("映射注册失败："+names.sorted().joined(separator:"、")) }
        }.store(in:&subscriptions)
        if !defaults.bool(forKey:"silent") || engine.current == nil { show() }
        if defaults.bool(forKey:"connect") { engine.start() }
    }
    var lastNotice = Date.distantPast
    func notify(_ message: String) {
        guard defaults.bool(forKey:"notify"), Date().timeIntervalSince(lastNotice) > 60 else {return}
        lastNotice = Date()
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options:[.alert,.sound]) { ok,_ in
            if ok {
                let content = UNMutableNotificationContent()
                content.title = "FrpDesk"; content.body = message
                center.add(UNNotificationRequest(identifier:"connection",content:content,trigger:nil))
            }
        }
    }
    private func indicator(_ color:NSColor) -> NSImage {
        NSImage(size:NSSize(width:16,height:16),flipped:false) { _ in
            color.setFill()
            NSBezierPath(ovalIn:NSRect(x:4,y:4,width:8,height:8)).fill()
            return true
        }
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        @discardableResult
        func add(_ title:String,_ action:Selector?,_ symbol:String = "",_ key:String = "") -> NSMenuItem {
            let item = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            item.target = self
            if !symbol.isEmpty {
                item.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            }
            return item
        }
        let connected = engine.state == "已连接"
        let color:NSColor = connected ? .systemGreen : engine.state == "未连接" ? .systemGray : .systemOrange
        add((engine.current?.name ?? "FrpDesk")+" · "+engine.state,nil).image = indicator(color)
        menu.addItem(.separator())
        if let p = engine.current {
            add(connected ? "断开连接" : engine.wanted ? "取消连接" : "连接",#selector(toggle),"power")
            if connected { add("重新连接",#selector(reconnect),"arrow.clockwise") }
            if p.nativeFile == nil {
                let mappings = NSMenu(title:"端口映射")
                let count = p.rules.filter { engine.online.contains($0.name) }.count
                let suffix = connected ? "     \(count)/\(p.rules.count)" : ""
                add("端口映射"+suffix,nil,"arrow.left.arrow.right").submenu = mappings
                let summary = p.rules.isEmpty ? "暂无映射" : "\(count) 条已注册 · 点击映射复制地址"
                mappings.addItem(withTitle:summary,action:nil,keyEquivalent:"")
                if !p.rules.isEmpty { mappings.addItem(.separator()) }
                for r in p.rules {
                    let failed = engine.failed.contains(r.name) || engine.unavailable.contains(r.name)
                    let registered = engine.online.contains(r.name)
                    let item = mappings.addItem(withTitle:r.name,action:#selector(copyRule(_:)),keyEquivalent:"")
                    item.target = self
                    item.image = indicator(failed ? .systemOrange : registered ? .systemGreen : .systemGray)
                    item.representedObject = r.address(p.host)
                    item.toolTip = r.address(p.host)
                }
                mappings.addItem(.separator())
                mappings.addItem(withTitle:"管理映射…",action:#selector(home),keyEquivalent:"").target = self
            }
            menu.addItem(.separator())
        }
        add("打开主窗口",#selector(home),"macwindow","o")
        add("运行日志",#selector(logs),"terminal")
        add("设置…",#selector(settings),"gearshape",",")
        menu.addItem(.separator())
        add("退出 FrpDesk",#selector(quit),"","q")
    }
    @objc func copyRule(_ sender:NSMenuItem) {
        if let value = sender.representedObject as? String {copyText(value)}
    }
    @objc func home(){engine.page = 0;show()}
    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController:NSHostingController(rootView:Desk(e:engine)))
        window.title = "FrpDesk"; window.titleVisibility = .hidden
        window.styleMask.formUnion([.resizable,.fullSizeContentView,.closable,.miniaturizable])
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.setContentSize(NSSize(width:1168,height:714)); window.center()
        if let frame = NSScreen.main?.visibleFrame {
            window.setContentSize(NSSize(width:min(1168,frame.width-28),height:min(714,frame.height-24)))
            window.center()
        }
        window.isReleasedWhenClosed = false; window.delegate = self
        if let frame = lastFrame, NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) {
            window.setFrame(frame,display:false)
        }
        return window
    }
    @objc func show() {
        NSApp.setActivationPolicy(.regular)
        let current = window ?? makeWindow()
        window = current
        if current.isMiniaturized { current.deminiaturize(nil) }
        current.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    @objc func settings() { engine.page = 2; show() }
    @objc func logs() { engine.page = 1; show() }
    @objc func toggle() { engine.wanted ? engine.stop() : engine.start() }
    @objc func reconnect() { engine.start() }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationDidBecomeActive(_ notification: Notification) { engine.login = SMAppService.mainApp.status == .enabled }
    var exiting = false
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if engine.wanted && !exiting {
            let dialog = NSAlert()
            dialog.messageText = "退出 FrpDesk？"
            dialog.informativeText = "退出会中断当前连接。也可以只关闭主窗口，在菜单栏继续运行。"
            dialog.addButton(withTitle:"取消")
            dialog.addButton(withTitle:"仅关闭窗口")
            dialog.addButton(withTitle:"退出并断开")
            switch dialog.runModal() {
            case .alertThirdButtonReturn: break
            case .alertSecondButtonReturn: window?.close(); return .terminateCancel
            default: return .terminateCancel
            }
        }
        exiting = true
        return .terminateNow
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        guard !exiting else {return true}
        if defaults.bool(forKey:"askClose") {
            let dialog = NSAlert()
            dialog.messageText = "关闭窗口后继续运行？"
            dialog.informativeText = "在后台运行会保留当前连接。可以从菜单栏重新打开窗口。"
            dialog.addButton(withTitle:defaults.bool(forKey:"background") ? "在后台运行" : "退出应用")
            dialog.addButton(withTitle:"取消")
            dialog.addButton(withTitle:defaults.bool(forKey:"background") ? "退出应用" : "在后台运行")
            let response = dialog.runModal()
            guard response != .alertSecondButtonReturn else {return false}
            if (response == .alertFirstButtonReturn) == defaults.bool(forKey:"background") {
                return true
            } else {exiting = true; quit()}
            return false
        }
        if !defaults.bool(forKey:"background") {quit();return false}
        return true
    }
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        lastFrame = closing.frame
        window = nil
        closing.delegate = nil
        if !exiting {
            NSApp.setActivationPolicy(.accessory)
            // Let AppKit finish closing before detaching the SwiftUI hierarchy.
            DispatchQueue.main.async {
                closing.contentViewController = nil
                closing.contentView = nil
                // Return unused allocator pages once the view graph has drained.
                DispatchQueue.main.asyncAfter(deadline:.now()+0.5) { [weak self] in
                    guard let self, self.window == nil else {return}
                    malloc_zone_pressure_relief(nil,0)
                }
            }
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication,hasVisibleWindows flag: Bool) -> Bool { show(); return false }
    func applicationWillTerminate(_ notification: Notification) { engine.stop() }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
