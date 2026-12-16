import QtBridge
import XCTest
@_spi(Qt) @testable import SwiftUI

@MainActor private final class SceneProbe {
    var open: OpenWindowAction?
    var dismiss: DismissWindowAction?
    var panels = 0
    var groups = 0
    var closed = 0
    var multiple = false
    var documents: [Binding<Int?>] = []
    var drafts: [Binding<Int>] = []
    var defaults = 0
}
private struct ProbeContent: View {
    let key: String
    let probe: SceneProbe
    @Environment(\.openWindow) var open
    @Environment(\.dismissWindow) var dismiss
    @Environment(\.supportsMultipleWindows) var multiple
    var body: some View {
        Text(key).onAppear {
            probe.multiple = multiple
            switch key {
            case "root": probe.open = open
            case "panel": probe.panels += 1; probe.dismiss = dismiss
            default: probe.groups += 1
            }
        }.onDisappear { probe.closed += 1 }
    }
}
private struct ProbeApp: App {
    let probe: SceneProbe
    init() { probe = SceneProbe() }
    var body: some Scene {
        WindowGroup("Root", id: "root") { ProbeContent(key: "root", probe: probe) }
        Window(Text("Inspector"), id: "panel") { ProbeContent(key: "panel", probe: probe) }
            .defaultSize(width: 92, height: 64)
        WindowGroup(id: "document") { ProbeContent(key: "document", probe: probe) }
        WindowGroup(Text("Number"), id: "number", for: Int.self) { value in
            Text(String(describing: value.wrappedValue))
                .onAppear { probe.documents.append(value) }
                .onDisappear { probe.closed += 1 }
        }
        WindowGroup("Draft", id: "draft", for: Int.self) { value in
            Text(String(value.wrappedValue))
                .onAppear { probe.drafts.append(value) }
                .onDisappear { probe.closed += 1 }
        } defaultValue: {
            probe.defaults += 1
            return 100 + probe.defaults
        }
    }
}

private struct ResizableApp: App {
    var sizing = WindowResizability.contentSize
    var resize = WindowInteractionBehavior.automatic
    init() {}
    var body: some Scene {
        Window("Resize", id: "size") {
            Color.white.frame(minWidth: 100, maxWidth: 250, minHeight: 60, maxHeight: 160)
                .windowResizeBehavior(resize)
        }
        .defaultSize(CGSize(width: 200, height: 100))
        .windowResizability(sizing)
    }
}

private struct LaunchApp: App {
    let probe = SceneProbe()
    var first = SceneLaunchBehavior.automatic
    var detail = SceneLaunchBehavior.automatic
    var extra = SceneLaunchBehavior.automatic
    var body: some Scene {
        WindowGroup(id: "root") { ProbeContent(key: "root", probe: probe) }
            .defaultLaunchBehavior(first)
        Window("Inspector", id: "detail") { ProbeContent(key: "panel", probe: probe) }
            .defaultLaunchBehavior(detail)
        Window("Extra", id: "extra") { ProbeContent(key: "extra", probe: probe) }
            .defaultLaunchBehavior(extra)
    }
}

private struct StackingApp: App {
    @State var level = WindowLevel.floating
    var body: some Scene {
        Window("Inspector", id: "inspector") {
            Button("Move behind") { level = .desktop }.accessibilityIdentifier("lower")
        }
        .windowLevel(level)
        .defaultLaunchBehavior(.presented)
        Window("Main", id: "main") { Text("Main") }
            .windowLevel(.normal)
            .defaultLaunchBehavior(.presented)
    }
}

private struct WindowControlApp: App {
    let probe = SceneProbe()
    @State private var guarded = true

    var body: some Scene {
        Window("Guarded", id: "guarded") {
            VStack {
                if guarded {
                    GeometryReader { _ in
                        Text("Guarded")
                            .windowDismissBehavior(.disabled)
                            .windowFullScreenBehavior(.disabled)
                            .windowResizeBehavior(.disabled)
                            .windowDismissBehavior(.automatic)
                    }
                    Text("Other preference")
                        .windowDismissBehavior(.enabled)
                        .windowMinimizeBehavior(.disabled)
                }
                Button("Unlock") { guarded = false }.accessibilityIdentifier("unlock")
                ProbeContent(key: "panel", probe: probe)
            }
            .windowDismissBehavior(.enabled)
            .windowMinimizeBehavior(.automatic)
            .windowFullScreenBehavior(.enabled)
            .windowResizeBehavior(.enabled)
        }.defaultLaunchBehavior(.presented)
        Window("Independent", id: "other") {
            ProbeContent(key: "other", probe: probe)
        }.defaultLaunchBehavior(.presented)
    }
}

private struct PositionedApp: App {
    func scene(_ name: String, at anchor: UnitPoint) -> some Scene {
        Window(name, id: name) { Text(name) }
            .defaultSize(width: 220, height: 100)
            .defaultPosition(anchor)
            .defaultLaunchBehavior(.presented)
    }
    var body: some Scene {
        scene("Top left", at: .topLeading)
        scene("Bottom right", at: .bottomTrailing)
        scene("Quarter", at: .init(x: 0.25, y: 0.5))
    }
}

@MainActor @Observable private final class GeometryProbe {
    var records: [Int: Data] = [:]
    var writes = 0

    func binding(_ key: Int) -> Binding<Data?> {
        Binding(get: { self.records[key] }, set: {
            self.records[key] = $0
            self.writes += 1
        })
    }
}

private struct GeometryApp: App {
    let probe = SceneProbe()
    let geometry = GeometryProbe()

    var body: some Scene {
        Window("Main", id: "main") { ProbeContent(key: "root", probe: probe) }
            .defaultSize(width: 230, height: 130)
            .defaultPosition(.topLeading)
            .qtWindowGeometry(geometry.binding(0))
            .defaultLaunchBehavior(.presented)
        WindowGroup("Document", id: "document", for: Int.self) { _ in
            Color.white
        } defaultValue: { 1 }
        .defaultSize(width: 210, height: 110)
        .qtWindowGeometry(for: Int.self) { geometry.binding($0) }
        .defaultLaunchBehavior(.presented)
    }
}

final class WindowSceneTests: XCTestCase {
    @MainActor func testGeometryRestoresIndependentFramesAndAvoidsDuplicateWrites() async throws {
        let app = GeometryApp()
        let windows = AppWindows(app)
        let hosts = try XCTUnwrap(windows.launchWindows())
        let root = try XCTUnwrap(hosts.first)
        let document = try XCTUnwrap(hosts.last)
        qs_flush()
        let original = try XCTUnwrap(app.geometry.records[0])
        let initial = qs_window_frame(root.window)
        root.open(width: 320, height: 180)
        document.open(width: 270, height: 155)
        qs_position_window(root.window, 0.5, 0.5, nil)
        for _ in 0..<3 { qs_flush(); await Task.yield() }
        let expected = qs_window_frame(root.window)
        let other = qs_window_frame(document.window)
        XCTAssertNotEqual(expected.x, initial.x)
        XCTAssertNotEqual(app.geometry.records[0], original)
        let first = try XCTUnwrap(app.geometry.records[1])
        let open = try XCTUnwrap(app.probe.open)
        open(id: "document", value: 2)
        qs_flush()
        XCTAssertNotEqual(try XCTUnwrap(app.geometry.records[2]), first)
        XCTAssertEqual(app.geometry.records[1], first)
        let writes = app.geometry.writes
        for _ in 0..<3 { root.update(); qs_flush(); await Task.yield() }
        XCTAssertEqual(app.geometry.writes, writes)
        windows.finish()

        let relaunched = AppWindows(app)
        defer { relaunched.finish() }
        let restored = try XCTUnwrap(relaunched.launchWindows())
        qs_flush()
        let frame = qs_window_frame(try XCTUnwrap(restored.first).window)
        XCTAssertEqual(frame.x, expected.x, accuracy: 4)
        XCTAssertEqual(frame.y, expected.y, accuracy: 4)
        XCTAssertEqual(frame.width, expected.width)
        XCTAssertEqual(frame.height, expected.height)
        XCTAssertEqual(qs_window_frame(try XCTUnwrap(restored.last).window).width, other.width)
        app.geometry.records[0] = original
        for _ in 0..<3 { await Task.yield(); qs_flush() }
        XCTAssertEqual(qs_window_frame(try XCTUnwrap(restored.first).window).width, initial.width)
    }

    @MainActor func testTruncatedWindowGeometryFallsBackToSceneDefaults() throws {
        let app = GeometryApp()
        let windows = AppWindows(app)
        let root = try XCTUnwrap(windows.launchWindows()?.first)
        qs_flush()
        let initial = qs_window_frame(root.window)
        root.open(width: 350, height: 200)
        qs_flush()
        let saved = try XCTUnwrap(app.geometry.records[0])
        windows.finish()

        app.geometry.records[0] = Data(saved.dropLast())
        let relaunched = AppWindows(app)
        defer { relaunched.finish() }
        let restored = try XCTUnwrap(relaunched.launchWindows()?.first)
        qs_flush()
        XCTAssertEqual(qs_window_frame(restored.window).width, initial.width)
        XCTAssertEqual(app.geometry.records[0]?.count, saved.count)
    }

    @MainActor func testWindowInteractionsRespectDescendantsAndRestoreDefaults() async throws {
        func settle() async {
            for _ in 0..<3 { qs_flush(); await Task.yield() }
        }
        let app = WindowControlApp()
        let windows = AppWindows(app)
        defer { windows.finish() }
        let hosts = try XCTUnwrap(windows.launchWindows())
        XCTAssertEqual(hosts.count, 2)
        let guarded = try XCTUnwrap(hosts.first)
        let dismiss = try XCTUnwrap(app.probe.dismiss)
        XCTAssertEqual(qs_window_allows_full_screen(guarded.window), 0)
        XCTAssertEqual(qs_window_allows_resize(guarded.window), 0)
        XCTAssertNotEqual(qs_window_allows_resize(hosts[1].window), 0)
        XCTAssertEqual(qs_window_allows_minimize(guarded.window), 0)
        XCTAssertNotEqual(qs_window_allows_minimize(hosts[1].window), 0)
        dismiss(id: "guarded")
        await settle()
        XCTAssertEqual(app.probe.closed, 0)
        dismiss(id: "other")
        await settle()
        XCTAssertEqual(app.probe.closed, 1)
        XCTAssertEqual(qs_click(guarded.window, "unlock"), 1)
        await settle()
        XCTAssertNotEqual(qs_window_allows_full_screen(guarded.window), 0)
        XCTAssertNotEqual(qs_window_allows_resize(guarded.window), 0)
        XCTAssertNotEqual(qs_window_allows_minimize(guarded.window), 0)
        dismiss(id: "guarded")
        await settle()
        XCTAssertEqual(app.probe.closed, 2)
    }

    @MainActor func testInitialWindowFramesAlignAnchorsWithinTheScreen() async throws {
        let windows = AppWindows(PositionedApp())
        defer { windows.finish() }
        let hosts = try XCTUnwrap(windows.launchWindows())
        qs_flush()
        let frames = hosts.map { qs_window_frame($0.window) }
        XCTAssertEqual(frames.count, 3)
        guard frames.count == 3 else { return }
        let x = frames[1].x - frames[0].x, y = frames[1].y - frames[0].y
        XCTAssertGreaterThan(x, 0)
        XCTAssertGreaterThan(y, 0)
        XCTAssertEqual(frames[2].x, frames[0].x + x * 0.25, accuracy: 1)
        XCTAssertEqual(frames[2].y, frames[0].y + y * 0.5, accuracy: 1)
    }

    @MainActor func testWindowLevelsApplyPerSceneAndUpdateLive() async throws {
        XCTAssertEqual(Set([WindowLevel.automatic, .normal, .desktop, .floating]).count, 4)
        let windows = AppWindows(StackingApp())
        defer { windows.finish() }
        let hosts = try XCTUnwrap(windows.launchWindows())
        XCTAssertEqual(hosts.map { qs_window_level($0.window) }, [QSFloatingWindow, QSNormalWindow])
        XCTAssertEqual(qs_click(hosts[0].window, "lower"), 1)
        qs_flush()
        XCTAssertEqual(hosts.map { qs_window_level($0.window) }, [QSDesktopWindow, QSNormalWindow])
    }

    @MainActor func testExplicitLaunchAndSuppressedWindows() async {
        var app = LaunchApp()
        app.detail = .presented
        app.extra = .presented
        let windows = AppWindows(app)
        defer { windows.finish() }
        XCTAssertEqual(windows.launchWindows()?.count, 2)
        XCTAssertNil(app.probe.open)
        XCTAssertEqual(app.probe.panels, 1)
        XCTAssertEqual(app.probe.groups, 1)

        var background = LaunchApp()
        background.first = .suppressed
        let suppressed = AppWindows(background)
        defer { suppressed.finish() }
        XCTAssertEqual(suppressed.launchWindows()?.count, 0)
        XCTAssertNil(background.probe.open)
    }

    @MainActor func testNativeWindowEnforcesContentSizeBounds() throws {
        func captureSize(_ host: SwiftUI.Host, width: Int, height: Int) throws -> CGSize {
            host.open(width: width, height: height)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            defer { try? FileManager.default.removeItem(at: url) }
            XCTAssertNotEqual(qs_capture(host.window, url.path), 0)
            let data = try Data(contentsOf: url)
            let scale = qs_window_scale(host.window)
            // The PNG IHDR stores its pixel dimensions as two big-endian integers.
            func dimension(_ offset: Int) -> CGFloat {
                CGFloat(data[offset..<(offset + 4)].reduce(0) { $0 << 8 | Int($1) }) / scale
            }
            return CGSize(width: dimension(16), height: dimension(20))
        }
        for restrictMaximum in [true, false] {
            var app = ResizableApp()
            app.sizing = restrictMaximum ? .contentSize : .contentMinSize
            let windows = AppWindows(app)
            defer { windows.finish() }
            let host = try XCTUnwrap(windows.launchWindows()?.first)
            XCTAssertEqual(qs_window_allows_full_screen(host.window) == 0, restrictMaximum)
            XCTAssertEqual(try captureSize(host, width: 40, height: 30), CGSize(width: 100, height: 60))
            XCTAssertEqual(try captureSize(host, width: 500, height: 400),
                           restrictMaximum ? CGSize(width: 250, height: 160) : CGSize(width: 500, height: 400))
        }
    }

    @MainActor func testProgrammaticResizeHonorsContentBoundsWithUserResizingDisabled() throws {
        var app = ResizableApp()
        app.resize = .disabled
        let windows = AppWindows(app)
        defer { windows.finish() }
        let host = try XCTUnwrap(windows.launchWindows()?.first)
        let initial = qs_window_frame(host.window)
        XCTAssertEqual(qs_window_allows_resize(host.window), 0)
        host.open(width: 235, height: 140)
        let larger = qs_window_frame(host.window)
        XCTAssertEqual(larger.width - initial.width, 35)
        XCTAssertEqual(larger.height - initial.height, 40)
        host.open(width: 300, height: 210)
        let bounded = qs_window_frame(host.window)
        XCTAssertEqual(bounded.width - initial.width, 50)
        XCTAssertEqual(bounded.height - initial.height, 60)
        XCTAssertEqual(qs_window_allows_resize(host.window), 0)
    }

    @MainActor func testPresentationValueBindingMatchingAndDefaults() async throws {
        let app = ProbeApp(), probe = app.probe
        let windows = AppWindows(app)
        defer { windows.finish() }
        _ = windows.launchWindows()
        let open = try XCTUnwrap(probe.open)
        open(value: 7)
        open(id: "number", value: 7)
        open(id: "number", value: "wrong type")
        XCTAssertEqual(probe.documents.count, 1)
        let first = try XCTUnwrap(probe.documents.first)
        XCTAssertEqual(first.wrappedValue, 7)
        first.wrappedValue = 8
        open(value: 8)
        open(value: 7)
        open(id: "number")
        XCTAssertEqual(probe.documents.map(\.wrappedValue), [8, 7, nil])

        open(id: "draft", value: 8)
        open(id: "draft")
        open(id: "draft", value: 101)
        XCTAssertEqual(probe.defaults, 1)
        XCTAssertEqual(probe.drafts.map(\.wrappedValue), [8, 101])
        open(id: "panel")
        let dismiss = try XCTUnwrap(probe.dismiss)
        dismiss(id: "number", value: 8)
        dismiss(value: 7)
        for _ in 0..<3 { qs_flush(); await Task.yield() }
        XCTAssertEqual(probe.closed, 2)
        open(id: "draft", value: 8)
        XCTAssertEqual(probe.drafts.count, 2)
    }

    @MainActor func testSingletonActivationGroupMultiplicityAndDismissal() async throws {
        let app = ProbeApp(), probe = app.probe
        let windows = AppWindows(app)
        defer { windows.finish() }
        XCTAssertNotNil(windows.launchWindows()?.first)
        let open = try XCTUnwrap(probe.open)
        XCTAssertTrue(probe.multiple)
        open(id: "panel")
        open(id: "panel")
        XCTAssertEqual(probe.panels, 1)
        open(id: "document")
        open(id: "document")
        XCTAssertEqual(probe.groups, 2)
        let dismiss = try XCTUnwrap(probe.dismiss)
        dismiss(id: "document")
        for _ in 0..<3 { qs_flush(); await Task.yield() }
        XCTAssertEqual(probe.closed, 2)
        dismiss()
        for _ in 0..<3 { qs_flush(); await Task.yield() }
        XCTAssertEqual(probe.closed, 3)
        open(id: "panel")
        XCTAssertEqual(probe.panels, 2)
    }
}
