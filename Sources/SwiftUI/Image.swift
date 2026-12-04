import CoreFoundation
import QtBridge

extension CGImage {
    @_spi(Qt) public static func rgba8(_ pixels: Data, width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, width <= Int(Int32.max), height <= Int(Int32.max), width <= Int.max / 4 else { return nil }
        let rowBytes = width * 4
        guard pixels.count.isMultiple(of: rowBytes), pixels.count / rowBytes == height else { return nil }
        let data = pixels.withUnsafeBytes { bytes in
            CFDataCreate(nil, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count)
        }
        guard let data, let provider = CGDataProvider(data: data), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: rowBytes, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

public nonisolated struct Image: View, Equatable, Sendable {
    public enum Orientation: UInt8, CaseIterable, Hashable, Sendable {
        case up, upMirrored, down, downMirrored, left, leftMirrored, right, rightMirrored
    }
    public enum ResizingMode: Hashable, Sendable { case tile, stretch }
    public enum Interpolation: Hashable, Sendable { case none, low, medium, high }

    let source: CGImage?
    let systemName: String?
    let scale: CGFloat
    let orientation: Orientation
    private let label: String?
    var caps = EdgeInsets()
    var resizing: ResizingMode?
    var interpolation: Interpolation?

    public init(systemName: String) {
        self.systemName = systemName
        source = nil
        scale = 1
        orientation = .up
        label = systemName.replacingOccurrences(of: ".", with: " ")
    }

    public init(decorative cgImage: CGImage, scale: CGFloat, orientation: Orientation = .up) {
        self.init(source: cgImage, scale: scale, orientation: orientation, label: nil)
    }

    public init(_ cgImage: CGImage, scale: CGFloat, orientation: Orientation = .up, label: Text) {
        self.init(source: cgImage, scale: scale, orientation: orientation, label: label.string)
    }

    @_spi(Qt) public init?(rgba8 pixels: Data, width: Int, height: Int, scale: CGFloat = 1, orientation: Orientation = .up) {
        guard let cg = CGImage.rgba8(pixels, width: width, height: height) else { return nil }
        self.init(decorative: cg, scale: scale, orientation: orientation)
    }

    private init(source: CGImage, scale: CGFloat, orientation: Orientation, label: String?) {
        systemName = nil
        self.source = source
        self.scale = scale.isFinite && scale > 0 ? scale : 1
        self.orientation = orientation
        self.label = label
    }

    public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: ResizingMode = .stretch) -> Image {
        var copy = self
        copy.caps = capInsets
        copy.resizing = resizingMode
        return copy
    }

    public func interpolation(_ interpolation: Interpolation) -> Image {
        var copy = self
        copy.interpolation = interpolation
        return copy
    }

    public static func == (lhs: Image, rhs: Image) -> Bool {
        lhs.systemName == rhs.systemName && lhs.source === rhs.source && lhs.scale == rhs.scale && lhs.orientation == rhs.orientation &&
        lhs.label == rhs.label && lhs.caps == rhs.caps && lhs.resizing == rhs.resizing && lhs.interpolation == rhs.interpolation
    }

    @MainActor @ViewBuilder public var body: some View {
        if let label {
            Raster(image: self).accessibilityElement(children: .ignore).accessibilityAddTraits(.isImage).accessibilityLabel(label)
        } else {
            Raster(image: self).accessibilityHidden(true)
        }
    }
}

extension Image {
    func naturalSize(in environment: EnvironmentValues) -> CGSize {
        guard let source else {
            let extent = environment.font?.size ?? Font.body.size
            return CGSize(width: extent, height: extent)
        }
        let rotated = orientation.rawValue >= Orientation.left.rawValue
        return CGSize(width: CGFloat(rotated ? source.height : source.width) / scale,
                      height: CGFloat(rotated ? source.width : source.height) / scale)
    }

    func withRaster(in environment: EnvironmentValues, _ draw: (QSRasterImage) -> Void) {
        var bitmap = source
        var rasterScale = scale
        if let systemName {
            let points = naturalSize(in: environment).width
            guard points.isFinite, points > 0 else { return }
            let extent = Int32(min(1024, max(1, ceil(points * max(1, environment.displayScale)))))
            var pixels: Data?
            _ = qs_symbol_image(systemName, extent, environment.foreground.argb(environment.colorScheme), &pixels) { raw, bytes, count, _ in
                if let raw, let bytes { raw.assumingMemoryBound(to: Data?.self).pointee = Data(bytes: bytes, count: count) }
            }
            bitmap = pixels.flatMap { CGImage.rgba8($0, width: Int(extent), height: Int(extent)) }
            rasterScale = CGFloat(extent) / points
        }
        guard let source = bitmap, let data = source.dataProvider?.data else { draw(QSRasterImage()); return }
        let rtl = environment.layoutDirection == .rightToLeft
        let smooth = interpolation.map { $0 != .none } ?? source.shouldInterpolate
        withExtendedLifetime(data) {
            draw(QSRasterImage(bytes: CFDataGetBytePtr(data), width: Int32(source.width), height: Int32(source.height),
                               stride: source.bytesPerRow, alpha: Int32(source.alphaInfo.rawValue),
                               little: source.bitmapInfo.contains(.byteOrder32Little) ? 1 : 0,
                               orientation: Int32(orientation.rawValue), scale: rasterScale, smooth: smooth ? 1 : 0,
                               left: max(0, rtl ? caps.trailing : caps.leading), top: max(0, caps.top),
                               right: max(0, rtl ? caps.leading : caps.trailing), bottom: max(0, caps.bottom),
                               tile: resizing == .tile ? 1 : 0))
        }
    }
}

private struct Raster: Primitive {
    let image: Image

    func elements(in context: Context) -> [Element] {
        let widget = context.widget(QSRaster)
        let ideal = image.naturalSize(in: context.environment)
        image.withRaster(in: context.environment) { qs_raster_image(widget, $0) }
        return [Element { image.resizing == nil ? ideal : $0.replacingUnspecifiedDimensions(by: ideal) } place: { rect, _ in
            qs_place(widget, rect.minX, rect.minY, rect.width, rect.height)
        }]
    }
}


/// Direct-push raster buffer for live video (camera preview, remote video, playback).
/// Pushing frames repaints only the mounted Qt RasterWidget(s) without triggering
/// Host.render() or full-window material backdrop recomputation.
@_spi(Qt) @MainActor
public final class QtLiveRasterSource {
    public enum Fit: Int32, Sendable { case stretch = 0, contain = 1, cover = 2 }
    fileprivate struct Frame { var pixels: Data; var width: Int; var height: Int; var bgra: Bool }
    fileprivate struct Target { var widget: UnsafeMutableRawPointer; var fit: Fit }
    private var current: Frame?
    private var targets: [UInt: Target] = [:]

    public init() {}

    public func present(rgba8 pixels: Data, width: Int, height: Int) {
        present(pixels: pixels, width: width, height: height, bgra: false)
    }

    public func present(bgra8 pixels: Data, width: Int, height: Int) {
        present(pixels: pixels, width: width, height: height, bgra: true)
    }

    private func present(pixels: Data, width: Int, height: Int, bgra: Bool) {
        guard width > 0, height > 0, pixels.count >= width * height * 4 else { return }
        let frame = Frame(pixels: pixels, width: width, height: height, bgra: bgra)
        current = frame
        for target in targets.values {
            Self.push(frame, to: target.widget, fit: target.fit)
        }
    }

    public func clear() {
        current = nil
        for target in targets.values {
            qs_raster_rgba(target.widget, nil, 0, 0, target.fit.rawValue, 0)
        }
    }

    fileprivate func isAttached(key: UInt, fit: Fit) -> Bool {
        targets[key]?.fit == fit
    }

    fileprivate func attach(key: UInt, widget: UnsafeMutableRawPointer, fit: Fit) {
        targets[key] = Target(widget: widget, fit: fit)
        if let current {
            Self.push(current, to: widget, fit: fit)
        } else {
            qs_raster_rgba(widget, nil, 0, 0, fit.rawValue, 0)
        }
    }

    fileprivate func detach(key: UInt) {
        targets.removeValue(forKey: key)
    }

    private static func push(_ frame: Frame, to widget: UnsafeMutableRawPointer, fit: Fit) {
        frame.pixels.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            qs_raster_rgba(widget, base, Int32(frame.width), Int32(frame.height), fit.rawValue, frame.bgra ? 1 : 0)
        }
    }
}

@_spi(Qt)
public struct QtLiveRasterView: View, Primitive {
    let source: QtLiveRasterSource
    let fit: QtLiveRasterSource.Fit

    public init(source: QtLiveRasterSource, fit: QtLiveRasterSource.Fit = .cover) {
        self.source = source
        self.fit = fit
    }

    public var body: Never { fatalError() }

    func elements(in context: Context) -> [Element] {
        let entry = context.host.mount(path: context.path + [.widget(QSRaster.rawValue)], kind: QSRaster, parent: context.parent)
        if !context.host.isMeasuringAlternative {
            let key = UInt(bitPattern: entry.widget)
            if !source.isAttached(key: key, fit: fit) {
                context.host.mountCleanups.removeValue(forKey: entry.id)?()
                source.attach(key: key, widget: entry.widget, fit: fit)
                context.host.mountCleanups[entry.id] = { [weak source] in source?.detach(key: key) }
            }
        }
        return [Element { $0.replacingUnspecifiedDimensions(by: CGSize(width: 10, height: 10)) } place: { rect, _ in
            qs_place(entry.widget, rect.minX, rect.minY, rect.width, rect.height)
        }]
    }
}
