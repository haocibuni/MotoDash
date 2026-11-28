import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// A code-native navigation mark; the OS supplies the icon's rounded-square mask.
func renderIcon(size: Int, to url: URL) throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: size * 4, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(CGColor(colorSpace: colorSpace, components: [0.055, 0.345, 0.86, 1])!)
    context.fill(CGRect(x: 0, y: 0, width: size, height: size))
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    context.translateBy(x: 0, y: 1024); context.scaleBy(x: 1, y: -1)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 512, y: 180))
    path.addLine(to: CGPoint(x: 772, y: 800))
    path.addLine(to: CGPoint(x: 512, y: 670))
    path.addLine(to: CGPoint(x: 252, y: 800))
    path.closeSubpath()
    context.setFillColor(CGColor(gray: 1, alpha: 1)); context.addPath(path); context.fillPath()
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "MotoNavIcon", code: 1) }
}
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
try renderIcon(size: 1024, to: root.appendingPathComponent("ios/MotoNav/Assets.xcassets/AppIcon.appiconset/icon.png"))
try FileManager.default.createDirectory(at: root.appendingPathComponent("output/ios"), withIntermediateDirectories: true)
try renderIcon(size: 256, to: root.appendingPathComponent("output/ios/icon-layout2-preview.png"))
print("Generated opaque 1024px app icon and 256px preview.")
