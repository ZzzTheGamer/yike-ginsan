import AppKit
import ImageIO
import UniformTypeIdentifiers

@main
struct DesktopPetCheck {
    @MainActor
    static func main() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        // An asymmetric shape distinguishes the source image's top-left and AppKit's bottom-left axes.
        let side = 100
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        for y in 15..<75 {
            for x in 25..<(y < 40 ? 45 : 70) {
                let index = 4 * (y * side + x)
                rgba[index] = 220
                rgba[index + 3] = 255
            }
        }
        let source = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                             provider: CGDataProvider(data: Data(rgba) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, source, nil)
        precondition(CGImageDestinationFinalize(destination))
        let art = PetArt(url)!
        precondition(art.image.width == 47 && art.image.height == 62)
        let idleOnly = PetPoseLayout(rest: art, sip: nil)
        precondition(idleOnly.sip == nil)
        let frame = idleOnly.rest
        let size = idleOnly.size
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y) }
        precondition(art.contains(at(0.2, 0.85), in: frame))
        precondition(!art.contains(at(0.8, 0.85), in: frame))
        precondition(art.contains(at(0.8, 0.15), in: frame))
        precondition(!art.contains(CGPoint(x: -10, y: -20), in: frame))
        precondition(frame.width <= 160 && frame.height == 176)
        precondition(frame.minX == 3 && frame.minY == 4)
        precondition(size.width == ceil(frame.width) + 6 && size.height == 184)
        // The upper silhouette now extends past the former 147-point image height.
        let newlyClickable = CGPoint(x: frame.minX + 15, y: frame.maxY - 10)
        precondition(newlyClickable.y > frame.minY + 147 && art.contains(newlyClickable, in: frame))
        precondition(!art.contains(CGPoint(x: 2, y: frame.midY), in: frame))

        let alternateURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: alternateURL) }
        let alternate = CGImageDestinationCreateWithURL(alternateURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
        let narrower = source.cropping(to: CGRect(x: 0, y: 0, width: 55, height: 100))!
        CGImageDestinationAddImage(alternate, narrower, nil)
        precondition(CGImageDestinationFinalize(alternate))
        let sip = PetArt(alternateURL)!
        let layout = PetPoseLayout(rest: art, sip: sip)
        let sipRect = layout.sip!
        precondition(layout.rest.height == 176 && sipRect.height == 176)
        precondition(layout.rest.minY == 4 && sipRect.minY == 4)
        let restFoot = layout.rest.minX + layout.rest.width * art.footCenter
        let sipFoot = sipRect.minX + sipRect.width * sip.footCenter
        precondition(abs(restFoot - sipFoot) < 0.001)
        precondition(CGRect(origin: .zero, size: layout.size).contains(layout.rest.union(sipRect)))
        precondition(layout.size.width <= 166 && layout.size.height == 184)
        precondition(sip.contains(CGPoint(x: sipRect.minX + 8, y: sipRect.maxY - 12), in: sipRect))

        let wideURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: wideURL) }
        let wideDestination = CGImageDestinationCreateWithURL(wideURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
        let wideImage = source.cropping(to: CGRect(x: 0, y: 44, width: 100, height: 20))!
        CGImageDestinationAddImage(wideDestination, wideImage, nil)
        precondition(CGImageDestinationFinalize(wideDestination))
        let wide = PetPoseLayout(rest: PetArt(wideURL)!, sip: nil)
        precondition(abs(wide.rest.width - 160) < 0.001 && wide.rest.height < 176)
        precondition(wide.size.width == 166 && wide.size.height == ceil(wide.rest.height) + 8)

        let secondScreen = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        let smallScreen = CGRect(x: 0, y: 26, width: 1000, height: 700)
        let start = CGPoint(x: -360, y: 10)
        let placement = PetPlacement(origin: start, screen: secondScreen, size: size)
        precondition(placement.origin(screen: secondScreen, size: size) == start)
        let restored = CGRect(origin: placement.origin(screen: smallScreen, size: size), size: size)
        precondition(smallScreen.contains(restored))
        // An existing normalized location stays anchored when the pet grows.
        let oldSize = CGSize(width: 139, height: 155)
        let oldCorner = CGPoint(x: secondScreen.maxX - oldSize.width, y: secondScreen.minY)
        let savedCorner = PetPlacement(origin: oldCorner, screen: secondScreen, size: oldSize)
        let newCorner = savedCorner.origin(screen: smallScreen, size: layout.size)
        precondition(newCorner == CGPoint(x: smallScreen.maxX - layout.size.width, y: smallScreen.minY))
        let clamped = PetPlacement(origin: CGPoint(x: 5000, y: -5000), screen: smallScreen, size: size)
        let corner = clamped.origin(screen: smallScreen, size: size)
        precondition(corner.x + size.width == smallScreen.maxX && corner.y == smallScreen.minY)
        print("Passed 176-point pose height, 160-point width cap, panel padding, enlarged alpha hit targets, aligned feet, saved-position restoration, and visible screen clamping.")
    }
}
