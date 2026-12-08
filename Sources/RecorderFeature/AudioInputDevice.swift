import Foundation

/// A microphone the person can record from.
public nonisolated struct AudioInputDevice: Identifiable, Hashable, Sendable {
    /// The system's stable identifier for the device. It is what the app remembers, so it must not change when the
    /// device is unplugged and plugged in again.
    public let id: String
    /// The name the system shows for the device, such as `MacBook Pro Microphone`.
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}
