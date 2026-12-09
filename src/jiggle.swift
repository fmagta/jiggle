import Foundation
import CoreGraphics
import IOKit.pwr_mgt
import ApplicationServices

// Under launchd stdout is a file, not a tty, so it defaults to block buffering
// and the startup line below would sit in the buffer rather than reach
// ~/Library/Logs/jiggle.log. Nothing flushes it, because a process meant to run
// for days never exits. Line buffering writes each line as it is printed. The
// Accessibility warning never needed this: it goes out through a direct,
// unbuffered write to the stderr descriptor.
setvbuf(stdout, nil, _IOLBF, 0)

let usage = """
jiggle - keep this Mac awake by nudging the mouse and holding a display-sleep assertion

USAGE
  jiggle [options]

OPTIONS
  -i, --interval N   seconds between nudges (default 10)
  -p, --pixels N     largest random nudge distance in points (default 10)
  -t, --duration M   stop after M minutes (default 0 = run until Ctrl-C)
      --no-move      hold the power assertion only, never touch the mouse
      --no-assert    move the mouse only, hold no power assertion
  -h, --help         show this help
"""

var interval: Double = 10
var pixels: CGFloat = 10
var durationMinutes: Double = 0
var moveMouse = true
var holdAssertion = true

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(2)
}

let argv = CommandLine.arguments
var i = 1
while i < argv.count {
    let arg = argv[i]
    func value() -> String {
        guard i + 1 < argv.count else { fail("missing value for \(arg)") }
        i += 1
        return argv[i]
    }
    switch arg {
    case "-i", "--interval": guard let v = Double(value()), v > 0 else { fail("bad interval") }; interval = v
    case "-p", "--pixels":   guard let v = Double(value()), v >= 1 else { fail("bad pixels") }; pixels = CGFloat(v)
    case "-t", "--duration": guard let v = Double(value()), v >= 0 else { fail("bad duration") }; durationMinutes = v
    case "--no-move":   moveMouse = false
    case "--no-assert": holdAssertion = false
    case "-h", "--help": print(usage); exit(0)
    default: fail("unknown argument: \(arg)\n\n" + usage)
    }
    i += 1
}

// Hold a display-sleep assertion. This is the same IOKit API caffeinate -d uses,
// and unlike the mouse nudge it needs no Accessibility permission.
var assertionID = IOPMAssertionID(0)
if holdAssertion {
    let result = IOPMAssertionCreateWithName(
        kIOPMAssertionTypeNoDisplaySleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn),
        "jiggle is keeping the display awake" as CFString,
        &assertionID)
    if result != kIOReturnSuccess {
        FileHandle.standardError.write("warning: could not create power assertion (\(result))\n".data(using: .utf8)!)
        holdAssertion = false
    }
}

func releaseAssertion() {
    if holdAssertion { IOPMAssertionRelease(assertionID) }
}

if moveMouse && !AXIsProcessTrusted() {
    FileHandle.standardError.write("""
    warning: no Accessibility permission, so synthetic mouse moves will be
             ignored and the screen saver will still start. Grant it in System
             Settings > Privacy & Security > Accessibility - to whichever app
             runs jiggle from a shell, or to this binary itself when launchd
             starts it. The power assertion still works without it.

    """.data(using: .utf8)!)
}

func cursorLocation() -> CGPoint {
    CGEvent(source: nil)?.location ?? .zero
}

// Screen bounds in the flipped, top-left-origin space CGEvent uses.
let screen = CGDisplayBounds(CGMainDisplayID())

// Move to a random nearby point and leave the cursor there. The old version
// stepped out and straight back, which posts a net-zero pair of moves; those
// can coalesce before IOHIDSystem sees them, so the idle timer is not always
// reset. A single real displacement always resets it, and randomising the
// offset keeps the stream from looking like a fixed synthetic pattern.
func nudge() {
    let from = cursorLocation()
    let dx = CGFloat.random(in: 1...pixels) * (Bool.random() ? 1 : -1)
    let dy = CGFloat.random(in: 1...pixels) * (Bool.random() ? 1 : -1)
    let to = CGPoint(
        x: min(max(from.x + dx, screen.minX), screen.maxX - 1),
        y: min(max(from.y + dy, screen.minY), screen.maxY - 1))
    CGEvent(mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: to,
            mouseButton: .left)?.post(tap: .cghidEventTap)
}

let deadline = durationMinutes > 0 ? Date().addingTimeInterval(durationMinutes * 60) : Date.distantFuture

var stopping = false

// These sources must outlive the loop that creates them. A DispatchSourceSignal
// stops delivering the moment it is deallocated, and SIG_IGN has already taken
// away the default terminate-on-signal behaviour, so dropping the reference
// would leave the signal doing nothing at all.
// SIGHUP is ignored outright, with no handler. A jiggle started from a shell is
// a child of that terminal, so closing the window would otherwise HUP it dead
// without ever releasing the assertion. Ignoring the signal lets it keep running
// after the terminal is gone; SIGTERM is still the way to stop it.
signal(SIGHUP, SIG_IGN)

var signalSources: [DispatchSourceSignal] = []
for sig in [SIGINT, SIGTERM] {
    signal(sig, SIG_IGN)
    let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    src.setEventHandler {
        stopping = true
        print("\nstopping, releasing assertion")
        releaseAssertion()
        exit(0)
    }
    src.resume()
    signalSources.append(src)
}

var parts: [String] = []
if holdAssertion { parts.append("display-sleep assertion held") }
if moveMouse { parts.append("nudging up to \(Int(pixels))pt every \(Int(interval))s") }
let until = durationMinutes > 0 ? "for \(Int(durationMinutes)) min" : "until Ctrl-C"
print("jiggle: \(parts.joined(separator: ", ")) \(until) (pid \(getpid()))")

DispatchQueue.global().async {
    while !stopping && Date() < deadline {
        if moveMouse { nudge() }
        Thread.sleep(forTimeInterval: interval)
    }
    print("jiggle: duration elapsed, releasing assertion")
    releaseAssertion()
    exit(0)
}

dispatchMain()
