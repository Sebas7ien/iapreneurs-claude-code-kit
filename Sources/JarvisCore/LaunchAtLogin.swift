/// Abstraction over the system login-item registration, so the toggle logic is testable.
public protocol LoginItemService: Sendable {
    var isEnabled: Bool { get }
    func register() throws
    func unregister() throws
}

/// Drives the "Launch at login" menu item. The shown state always comes from the service,
/// never from a local flag, so it stays right if the user changes it in System Settings.
public struct LaunchAtLogin: Sendable {
    private let service: any LoginItemService

    public init(service: any LoginItemService) { self.service = service }

    public var isEnabled: Bool { service.isEnabled }

    /// Flips the registration and returns the resulting real state.
    @discardableResult
    public func toggle() throws -> Bool {
        if service.isEnabled { try service.unregister() } else { try service.register() }
        return service.isEnabled
    }
}
