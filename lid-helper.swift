// lid-awake helper: built-in display and keyboard backlight, and thermal state.
// Uses the same private frameworks as Insomnia (MIT, github.com/krishhgg/Insomnia),
// checked on macOS 26. Each part fails soft: if an API is missing it prints "-"
// for reads and leaves that light alone for writes.
//
//   lid-helper get              -> "<display> <keyboard>" (0..1, or "-")
//   lid-helper set <d> <k>      -> set either; pass "-" to skip one
//   lid-helper sleep-display    -> what `pmset displaysleepnow` does
//   lid-helper thermal          -> nominal | fair | serious | critical
import CoreGraphics
import Foundation
import IOKit
import IOKit.pwr_mgt

typealias GetB = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
typealias SetB = @convention(c) (CGDirectDisplayID, Float) -> Int32

func builtInDisplay() -> CGDirectDisplayID? {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var n: UInt32 = 0
    guard CGGetOnlineDisplayList(16, &ids, &n) == .success else { return nil }
    return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
}

let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
func dsSym<T>(_ name: String) -> T? { ds.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: T.self) } }

func displayGet() -> Float? {
    guard let d = builtInDisplay(), let get: GetB = dsSym("DisplayServicesGetBrightness") else { return nil }
    var v: Float = 0
    return get(d, &v) == 0 ? v : nil
}

func displaySet(_ v: Float) -> Bool {
    guard let d = builtInDisplay(), let set: SetB = dsSym("DisplayServicesSetBrightness") else { return false }
    return set(d, min(max(v, 0), 1)) == 0
}

// KeyboardBrightnessClient (CoreBrightness). Selectors and their type
// encodings are checked before use, as Insomnia does.
@objc protocol KBClient: NSObjectProtocol {
    @objc(copyKeyboardBacklightIDs) func copyKeyboardBacklightIDs() -> NSArray?
    @objc(isKeyboardBuiltIn:) func isKeyboardBuiltIn(_ id: UInt64) -> Bool
    @objc(brightnessForKeyboard:) func brightness(forKeyboard id: UInt64) -> Float
    @objc(setBrightness:forKeyboard:) func setBrightness(_ v: Float, forKeyboard id: UInt64) -> Bool
}

let expected: [String: String] = [
    "copyKeyboardBacklightIDs": "@@:", "isKeyboardBuiltIn:": "B@:Q",
    "brightnessForKeyboard:": "f@:Q", "setBrightness:forKeyboard:": "B@:fQ",
]

func keyboard() -> (KBClient, UInt64)? {
    guard Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load() == true,
          let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
    for (sel, enc) in expected {
        guard let m = class_getInstanceMethod(cls, NSSelectorFromString(sel)),
              let raw = method_getTypeEncoding(m),
              String(cString: raw).filter({ !$0.isNumber }) == enc else { return nil }
    }
    let obj = cls.init()
    let client = unsafeBitCast(obj, to: KBClient.self)
    guard let ids = client.copyKeyboardBacklightIDs() as? [NSNumber] else { return nil }
    guard let id = ids.map(\.uint64Value).first(where: { client.isKeyboardBuiltIn($0) }) else { return nil }
    return (client, id)
}

func fmt(_ v: Float?) -> String { v.map { String(format: "%.4f", $0) } ?? "-" }

let args = CommandLine.arguments.dropFirst()
switch args.first {
case "get":
    let kb = keyboard()
    print(fmt(displayGet()), fmt(kb.map { $0.0.brightness(forKeyboard: $0.1) }))
case "set" where args.count == 3:
    let a = Array(args)
    var ok = true
    if let d = Float(a[1]) { ok = displaySet(d) && ok }
    if let k = Float(a[2]) {
        if let (c, id) = keyboard() { ok = c.setBrightness(k, forKeyboard: id) && ok } else { ok = false }
    }
    exit(ok ? 0 : 1)
case "sleep-display":
    let w = IORegistryEntryFromPath(kIOMainPortDefault, "IOService:/IOResources/IODisplayWrangler")
    guard w != 0 else { exit(1) }
    defer { IOObjectRelease(w) }
    exit(IORegistryEntrySetCFProperty(w, "IORequestIdle" as CFString, kCFBooleanTrue) == KERN_SUCCESS ? 0 : 1)
case "thermal":
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: print("nominal")
    case .fair: print("fair")
    case .serious: print("serious")
    case .critical: print("critical")
    @unknown default: print("unknown")
    }
default:
    FileHandle.standardError.write("usage: lid-helper get | set <display|-> <keyboard|-> | sleep-display | thermal\n".data(using: .utf8)!)
    exit(2)
}
