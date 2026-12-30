import DisplayKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let usage = """
Usage:
  displayctl list
  displayctl modes <display> [--all]          Undistorted sizes (--all: low resolution too)
  displayctl set <display> <width>x<height> [Hz]
  displayctl brightness <display> [0-100]
  displayctl main <display>
  displayctl rotate <display> <0|90|180|270>
  displayctl mirror <display> <display|off>   Shows the second one's picture on the first
  displayctl mirror <on|off>                  All show the main one's, or none
<display> is a number from list, or part of a name.
"""

var args = Array(CommandLine.arguments.dropFirst())
let showAll = args.contains("--all")
args.removeAll { $0 == "--all" }

func display(_ index: Int) -> Display {
    guard args.count > index else { fail(usage) }
    let query = args[index]
    let found = Display.all().filter {
        String($0.id) == query || $0.name.localizedCaseInsensitiveContains(query)
    }
    guard found.count == 1 else { fail("\(found.count) displays match '\(query)'.") }
    return found[0]
}

func describe(_ m: DisplayMode) -> String {
    "\(m.width)x\(m.height)\(m.isHiDPI ? " HiDPI" : "") @\(m.hertz)Hz"
}

switch args.first {
case "list":
    for d in Display.all() {
        let native = d.nativePixels.map { "\($0.width)x\($0.height)" } ?? "?"
        print("\(d.id)  \(d.name)  panel \(native)  now \(d.currentMode.map(describe) ?? "?")")
    }
case "modes":
    let d = display(1), current = d.currentMode
    for m in d.undistortedModes(hiDPIOnly: !showAll) {
        let rates = d.refreshRates(for: m).map { "\($0.hertz)" + ($0.isHiDPI && !m.isHiDPI ? " (HiDPI)" : "") }
        print(current?.hasSameSize(as: m) == true ? "*" : " ", describe(m), " rates:", rates.joined(separator: ", "))
    }
case "set":
    let d = display(1)
    guard args.count > 2 else { fail(usage) }
    let wanted = args[2].lowercased().split(separator: "x").compactMap { Int($0) }
    guard wanted.count == 2 else { fail(usage) }
    // HiDPI sorts last, so it wins when a size has both.
    guard let size = d.undistortedModes(hiDPIOnly: false)
        .last(where: { $0.width == wanted[0] && $0.height == wanted[1] }) else {
        fail("\(args[2]) doesn't fit this panel. See 'displayctl modes'.")
    }
    var mode = size
    if args.count > 3 {
        let rates = d.refreshRates(for: size)
        guard let rate = rates.first(where: { String($0.hertz) == args[3] }) else {
            fail("Refresh rates at \(args[2]): \(rates.map { String($0.hertz) }.joined(separator: ", "))")
        }
        mode = rate
    }
    do { try d.setMode(mode, permanently: true) } catch { fail(error.localizedDescription) }
    print(describe(mode))
case "brightness":
    let d = display(1)
    if d.isBuiltin {
        if args.count > 2 {
            guard let percent = Int(args[2]), (0...100).contains(percent) else { fail(usage) }
            guard BuiltinBrightness.write(Double(percent) / 100, to: d.id) else { fail("Couldn't change the brightness.") }
        }
        guard let value = BuiltinBrightness.read(d.id) else { fail("\(d.name): Couldn't read the brightness.") }
        print("\(Int((value * 100).rounded()))%")
        break
    }
    guard let ddc = DDC(display: d.id) else { fail("\(d.name): No DDC connection found.") }
    guard let value = ddc.read(DDC.brightness) else { fail("\(d.name): The monitor doesn't answer over DDC.") }
    if args.count > 2 {
        guard let percent = Int(args[2]), (0...100).contains(percent) else { fail(usage) }
        guard ddc.write(DDC.brightness, percent * value.max / 100) else { fail("Couldn't change the brightness.") }
        print("\(percent)%")
    } else {
        print("\(value.current * 100 / value.max)%")
    }
case "main":
    do { try Arrangement.setMain(display(1).id) } catch { fail(error.localizedDescription) }
case "rotate":
    let d = display(1)
    guard args.count > 2, let degrees = Int(args[2]) else { fail(usage) }
    do { try MainActor.assumeIsolated { try Arrangement.rotate(d.id, to: degrees) } } catch { fail(error.localizedDescription) }
case "mirror":
    do {
        if args.count == 2, ["on", "off"].contains(args[1]) {
            try Arrangement.setMirrored(args[1] == "on")
        } else {
            guard args.count == 3 else { fail(usage) }
            let shown = args[2] == "off" ? nil : display(2).id
            guard shown != display(1).id else { fail("A display can't mirror itself.") }
            try Arrangement.setMirror(display(1).id, of: shown)
        }
    } catch { fail(error.localizedDescription) }
default:
    fail(usage)
}
