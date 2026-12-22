#if os(macOS)
import AppKit
import ScreenCaptureKit
import Vision
import os

/// Workouts on Mac can expose its entire sidebar as one unnamed AX element.
/// Only the English Dashboard layout is eligible for this fallback.
enum WorkoutSidebar {
    struct Label {
        let text: String
        let confidence: Float
        let bounds: CGRect  // Vision coordinates, normalized from the bottom left
    }

    static func strip(window: CGRect, scroll: CGRect) -> CGRect? {
        let width = (scroll.minX - window.minX).rounded()
        guard window.width >= 640, (440...3200).contains(window.height),
              (45...125).contains(width), scroll.width > window.width * 0.75,
              scroll.height > window.height * 0.65, abs(window.maxX - scroll.maxX) < 16,
              scroll.minY >= window.minY, scroll.maxY <= window.maxY + 2 else { return nil }
        return CGRect(origin: window.origin, size: CGSize(width: width, height: window.height))
    }

    static func more(in strip: CGRect, labels: [Label]) -> CGPoint? {
        var points: [CGPoint] = []
        for name in ["Dashboard", "Workout", "Levels", "More"] {
            let matches = labels.filter { $0.text == name }
            guard matches.count == 1, let label = matches.first, label.confidence >= 0.5 else { return nil }
            let box = label.bounds
            guard CGRect(x: 0, y: 0, width: 1, height: 1).contains(box),
                  (0.35...0.65).contains(box.midX), (4...26).contains(box.height * strip.height),
                  box.width * strip.width >= 12 else { return nil }
            points.append(CGPoint(x: strip.minX + box.midX * strip.width,
                                  y: strip.maxY - box.midY * strip.height))
        }
        // The add button separates Workout from Levels. Reject a different order,
        // uneven steps, or unrelated text elsewhere in the window.
        let gap = points[1].y - points[0].y
        guard (0.6...1.25).contains(gap / strip.width),
              (1.4...2.3).contains((points[2].y - points[1].y) / gap),
              (0.8...1.2).contains((points[3].y - points[2].y) / gap),
              points.allSatisfy({ abs($0.x - points[3].x) <= strip.width * 0.12 }) else { return nil }
        return points[3]
    }

    static func windowID(pid: pid_t, frame: CGRect) -> CGWindowID? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
                as? [[String: Any]] else { return nil }
        return matchingWindow(pid: pid, frame: frame, windows: list)
    }

    static func matchingWindow(pid: pid_t, frame: CGRect, windows: [[String: Any]]) -> CGWindowID? {
        let matches = windows.filter { item in
            guard item[kCGWindowOwnerPID as String] as? pid_t == pid,
                  item[kCGWindowLayer as String] as? Int == 0,
                  let bounds = item[kCGWindowBounds as String] as? NSDictionary else { return false }
            return CGRect(dictionaryRepresentation: bounds as CFDictionary) == frame
        }
        guard matches.count == 1 else { return nil }
        return matches[0][kCGWindowNumber as String] as? CGWindowID
    }

    // Called on the export worker. No callback can deliver a click after timeout.
    static func locate(pid: pid_t, windowID: CGWindowID, frame: CGRect, strip: CGRect) -> CGPoint? {
        guard CGPreflightScreenCaptureAccess() else { return nil }
        let deadline = DispatchTime.now() + 5
        let done = DispatchSemaphore(value: 0)
        let point = OSAllocatedUnfairLock<CGPoint?>(initialState: nil)
        SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { content, _ in
            guard DispatchTime.now() < deadline, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  let window = content?.windows.first(where: { $0.windowID == windowID }),
                  window.owningApplication?.processID == pid, window.frame == frame,
                  let display = content?.displays.first(where: { CGDisplayBounds($0.displayID).contains(strip) })
            else { done.signal(); return }
            // A display filter restricted to this one window supports a source rectangle.
            // No desktop, other apps, audio or persistent screenshots.
            let filter = SCContentFilter(display: display, including: [window])
            let origin = CGDisplayBounds(display.displayID).origin
            let config = SCStreamConfiguration()
            config.sourceRect = strip.offsetBy(dx: -origin.x, dy: -origin.y)
            config.width = Int(strip.width * 2)
            config.height = Int(strip.height * 2)
            config.showsCursor = false
            SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, _ in
                defer { done.signal() }
                guard let image else { return }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .fast
                request.recognitionLanguages = ["en-US"]
                request.usesLanguageCorrection = true
                request.minimumTextHeight = 0.002
                do { try VNImageRequestHandler(cgImage: image).perform([request]) } catch { return }
                let labels = (request.results ?? []).compactMap { observation -> Label? in
                    guard let match = observation.topCandidates(1).first else { return nil }
                    return Label(text: match.string, confidence: match.confidence, bounds: observation.boundingBox)
                }
                let target = more(in: strip, labels: labels)
                point.withLock { $0 = target }
            }
        }
        guard done.wait(timeout: deadline) == .success else { return nil }
        return point.withLock { $0 }
    }
}
#endif
