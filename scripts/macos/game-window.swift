// Prints the window number of the game's main window (the largest Hades II
// window; the others are thin strips), for screencapture -l. Used by
// scripts/dev.sh screenshot.
import CoreGraphics
import Foundation

let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
var best: (number: Int, area: Double)?
for window in windows {
    guard (window[kCGWindowOwnerName as String] as? String) == "Hades II",
          let number = window[kCGWindowNumber as String] as? Int,
          let bounds = window[kCGWindowBounds as String] as? [String: Any],
          let width = bounds["Width"] as? Double,
          let height = bounds["Height"] as? Double else { continue }
    if best == nil || width * height > best!.area {
        best = (number, width * height)
    }
}
guard let found = best else {
    FileHandle.standardError.write("the game's window was not found\n".data(using: .utf8)!)
    exit(1)
}
print(found.number)
