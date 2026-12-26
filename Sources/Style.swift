import SwiftUI

extension Color {
    static func ink(_ light: Int,_ dark: Int) -> Color {
        Color(nsColor:NSColor(name:nil) { appearance in
            let v = appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed:CGFloat(v>>16)/255,green:CGFloat(v>>8 & 255)/255,blue:CGFloat(v & 255)/255,alpha:1)
        })
    }
    static let paper = ink(0xffffff,0x1e222e)
    static let soft = ink(0xf4f6fa,0x282e3c)
    static let tintFill = ink(0xeef0ff,0x303455)
    static let outlineInk = ink(0xd9dfea,0x43495e)
    static let rail = ink(0xedf1f9,0x181c27)
    static let primaryInk = ink(0x1f2739,0xeaf1fa)
    static let muted = ink(0x6a7589,0xaebdd0)
    static let accentInk = ink(0x5059d9,0x5059d9)
    static let selectedInk = ink(0x5059d9,0x9ea5ff)
    static let selectionFill = ink(0xdfe4fb,0x34395a)
    static let strokeInk = ink(0xe9ecf2,0x303747)
    static let positive = ink(0x12805f,0x61dba9)
    static let warningInk = ink(0xb46016,0xffbe77)
}
struct DeskButton: ButtonStyle {
    var primary = false
    var destructive = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size:13,weight:.medium))
            .foregroundColor(primary ? .white : .primaryInk)
            .padding(.horizontal,14).frame(height:33)
            .background(destructive ? Color.red : primary ? Color.accentInk : .paper,in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(primary ? .clear : Color.ink(0xd7dce2,0x465365)))
            .shadow(color:.black.opacity(0.07),radius:1,y:1).opacity(!enabled ? 0.42 : c.isPressed ? 0.66 : 1)
            .contentShape(Rectangle())
    }
}
struct DeskSwitch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: {
            Capsule().fill(c.isOn ? Color.accentInk : Color.ink(0xbcc5d0,0x546071))
                .frame(width:34,height:20)
                .overlay(alignment:c.isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width:16,height:16).shadow(color:.black.opacity(0.15),radius:1,y:1).padding(2)
                }.animation(.easeOut(duration:0.14),value:c.isOn)
        }.buttonStyle(.plain).accessibilityValue(c.isOn ? "开启" : "关闭")
    }
}
struct Hairline: View {
    var body: some View { Color.strokeInk.frame(height:1) }
}

@MainActor func applyTheme(_ theme: String) {
    switch theme {
    case "system": NSApp.appearance = nil
    case "dark": NSApp.appearance = NSAppearance(named:.darkAqua)
    default: NSApp.appearance = NSAppearance(named:.aqua)
    }
}

struct Segments: View {
    let labels: [String]
    @Binding var index: Int
    init(_ labels: [String],_ index: Binding<Int>) { self.labels = labels; _index = index }
    var body: some View {
        HStack(spacing:2) {
            ForEach(labels.indices,id:\.self) { i in
                Button { index = i } label: {
                    Text(labels[i]).font(.system(size:12,weight:.medium))
                        .foregroundColor(i == index ? .primaryInk : .muted)
                        .padding(.horizontal,12).frame(height:28)
                        .background(i == index ? Color.paper : .clear,in:RoundedRectangle(cornerRadius:6))
                        .shadow(color:.black.opacity(i == index ? 0.09 : 0),radius:2,y:1)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(3).background(Color.soft,in:RoundedRectangle(cornerRadius:9))
    }
}

struct DotStatus: View {
    let label: String
    let color: Color
    init(_ label: String,_ color: Color = .muted) { self.label = label; self.color = color }
    var body: some View {
        HStack(spacing:7) {
            Circle().fill(color == .positive ? Color.ink(0x22b488,0x4ed3aa) : color == .muted ? Color.ink(0xaab2c1,0x9da4b6) : .orange).frame(width:7,height:7)
            Text(label).font(.system(size:12,weight:.medium)).foregroundColor(color)
        }.fixedSize()
    }
}

struct Notice: View {
    var text: String
    var info = false
    var label = ""
    var action: () -> Void = {}
    var body: some View {
        HStack(spacing:10) {
            Image(systemName:info ? "info.circle" : "exclamationmark.circle")
            Text(text).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
            if !label.isEmpty { Button(label,action:action).buttonStyle(.plain).font(.system(size:13,weight:.medium)) }
        }.padding(12).foregroundColor(info ? .selectedInk : .warningInk)
            .background(info ? Color.tintFill : Color.ink(0xfff6e9,0x422f21),in:RoundedRectangle(cornerRadius:9))
    }
}

struct IconButton: View {
    let icon: String, help: String
    let action: () -> Void
    var body: some View {
        Button(action:action) { Image(systemName:icon).font(.system(size:14)).frame(width:25,height:28).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundColor(.muted).help(help).accessibilityLabel(help)
    }
}
struct SearchBox: View {
    @Binding var text: String
    var hint = "搜索名称、路径或端口"
    @FocusState private var focus: Bool
    var body: some View {
        HStack(spacing:7) {
            Image(systemName:"magnifyingglass")
            TextField(hint,text:$text).textFieldStyle(.plain).focused($focus).foregroundColor(.primaryInk)
            if !text.isEmpty { IconButton(icon:"xmark",help:"清空") { text = "" } }
            else { Text("⌘ F").font(.system(size:11)) }
        }.font(.system(size:12)).foregroundColor(.muted).padding(.horizontal,10).frame(width:223,height:33)
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(focus ? Color.selectedInk : .outlineInk))
            .background(Button(""){focus = true}.keyboardShortcut("f").opacity(0))
    }
}
struct Pair: View {
    var name:String, value:String
    init(_ name:String,_ value:String) { self.name = name; self.value = value }
    var body: some View {
        HStack { Text(name).foregroundColor(.muted); Spacer(); Text(value).textSelection(.enabled).multilineTextAlignment(.trailing) }
            .font(.system(size:13)).padding(.vertical,12).overlay(alignment:.bottom){Hairline()}
    }
}
extension View {
    func framedInput() -> some View {
        textFieldStyle(.plain).font(.system(size:13)).padding(.horizontal,11).frame(height:36)
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Color.outlineInk).allowsHitTesting(false))
    }
    func tile(_ color: Color = .selectedInk) -> some View {
        frame(width:33,height:33).foregroundColor(color).background(color.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
    }
}
func copyText(_ s: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s,forType:.string)
}
