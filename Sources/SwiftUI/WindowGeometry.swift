import QtBridge

extension Scene {
    /// Stores a native Qt geometry record for this window, including the
    /// normal frame and maximized state. A missing or unusable record at
    /// launch leaves the scene's default size and position in effect.
    @_spi(Qt) @MainActor public func qtWindowGeometry(_ geometry: Binding<Data?>) -> some Scene {
        WindowPropertyScene(scene: self, key: \.geometry, value: { _ in geometry })
    }

    /// Binds each value-backed window to a separate geometry record. Values
    /// are matched the same way as an openWindow(id:value:) request.
    @_spi(Qt) @MainActor public func qtWindowGeometry<Value: Codable & Hashable>(
        for type: Value.Type, _ geometry: @escaping @MainActor (Value) -> Binding<Data?>
    ) -> some Scene {
        WindowPropertyScene(scene: self, key: \.geometry, value: { value in
            guard let key = value?.base as? Value else { return nil }
            return geometry(key)
        })
    }
}

@MainActor final class WindowGeometry {
    private var applied: Data?

    init(_ binding: Binding<Data?>?) { applied = binding?.wrappedValue }

    func restore(_ window: OpaquePointer) -> Bool {
        guard let applied else { return false }
        return applied.withUnsafeBytes { bytes in
            qs_restore_window_geometry(window, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count) != 0
        }
    }

    func update(_ binding: Binding<Data?>, in host: Host) {
        // Read during observation, then apply changes outside layout. Qt
        // schedules a render on moves, resizes and window state changes.
        let requested = binding.wrappedValue
        host.afterLayout { [weak host] in
            guard let window = host?.window else { return }
            if self.applied != requested {
                self.applied = requested
                _ = self.restore(window)
            }
            var count = 0
            guard let bytes = qs_take_window_geometry(window, &count) else { return }
            let geometry = Data(bytes: bytes, count: count)
            if geometry != requested {
                binding.wrappedValue = geometry
                // Even a read-only binding should never fight a user resize.
                self.applied = binding.wrappedValue
            }
        }
    }
}
