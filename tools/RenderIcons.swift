// Build with Dashboard/CadenceBrand.swift and Dashboard/History.swift on macOS.
// Run from the repository root. Both app icons use the dashboard's vector mark.
import SwiftUI

@main
struct RenderIcons {
    @MainActor
    static func main() throws {
        let folder = URL(fileURLWithPath: "Dashboard/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var images: [[String: String]] = []
        try save(CadenceIcon(), size: 1024, url: folder.appending(path: "iOS.png"), opaque: true)
        images.append(["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "iOS.png"])
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = size * scale
                let side = CGFloat(pixels) * 0.8125
                let shape = RoundedRectangle(cornerRadius: side * 0.224, style: .continuous)
                let icon = CadenceIcon()
                    .frame(width: side, height: side)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: side * 0.004))
                    .shadow(color: .black.opacity(0.24), radius: side * 0.028, y: side * 0.02)
                let filename = "Mac-\(size)@\(scale)x.png"
                try save(icon, size: pixels, url: folder.appending(path: filename), opaque: false)
                images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x",
                               "filename": filename])
            }
        }
        let metadata: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
        let json = try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys])
        try (json + Data([10])).write(to: folder.appending(path: "Contents.json"))
    }

    @MainActor
    static func save(_ view: some View, size: Int, url: URL, opaque: Bool) throws {
        let renderer = ImageRenderer(content: view.frame(width: CGFloat(size), height: CGFloat(size)))
        renderer.isOpaque = opaque
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        guard let image = renderer.cgImage,
              let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: alpha.rawValue) else { throw CocoaError(.coderInvalidValue) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        guard let icon = context.makeImage(),
              let data = NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
