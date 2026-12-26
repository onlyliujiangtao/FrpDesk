// Compiled separately with the production delegate. No saved profiles or auto-connect.
func measure(_ stage:String) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/4)
    let result = withUnsafeMutablePointer(to:&info) { ptr in
        ptr.withMemoryRebound(to:integer_t.self,capacity:Int(count)) {
            task_info(mach_task_self_,task_flavor_t(TASK_VM_INFO),$0,&count)
        }
    }
    precondition(result == KERN_SUCCESS)
    print(stage,String(format:"%.2f MiB",Double(info.phys_footprint)/1048576))
    fflush(stdout)
}
let app = NSApplication.shared
let delegate = AppDelegate()
let e = delegate.engine
var demo = Profile(name:"Demo",host:"127.0.0.1",rules:(1...6).map{Rule(name:"demo_\($0)",kind:"http",port:"8080",domain:"app.example.org",locations:"/demo\($0)")})
let env = ProcessInfo.processInfo.environment
let connected = env["BENCH_FRPS"] != nil
if let port = env["BENCH_FRPS"], let service = env["BENCH_HTTP"] {
    demo.port = port
    for i in demo.rules.indices {
        demo.rules[i].domain = "127.0.0.1"
        demo.rules[i].port = service
        demo.rules[i].stripPrefix = true
    }
}
func verifyConnection() {
    guard let port = env["BENCH_VHOST"] else { return }
    precondition(e.online.count == 6)
    let url = URL(string:"http://127.0.0.1:\(port)/demo1/check")!
    let reply = try? String(contentsOf:url)
    precondition(reply == "/check")
    print("forwarding OK")
}
e.profiles = [demo]; e.selected = demo.id
app.delegate = delegate
weak var previous:NSWindow?
func after(_ body:@escaping ()->Void) {DispatchQueue.main.asyncAfter(deadline:.now()+1.2,execute:body)}
after {
    measure("silent")
    if connected {e.start()}
    after {
    verifyConnection()
    measure("background")
    delegate.home()
    after {
        measure("open")
        previous = delegate.window
        delegate.window?.performClose(nil)
        after {
            verifyConnection()
            measure("closed")
            print("released",previous == nil)
            precondition(previous == nil)
            delegate.home()
            after {
                measure("reopened")
                for i in 0..<650 {e.note("[I] test \(i)")}
                precondition(e.logs.count == 600)
                delegate.logs()
                after {
                    measure("logs")
                    delegate.window?.performClose(nil)
                    after { verifyConnection(); measure("afterLogs"); e.stop();exit(0) }
                }
            }
        }
    }
}
}
app.run()
