public import Foundation
import ServiceManagement
import os

/// What the login-item service reports for this app.
public enum LoginItemStatus: Equatable, Sendable {
    case enabled, disabled
    /// Registered, but the user has to approve it in System Settings ▸ General ▸ Login Items.
    case requiresApproval
    /// Not available (e.g. running outside an app bundle).
    case unavailable
}

/// The slice of `SMAppService` Sunshot uses, so tests can stand in for the system.
public protocol LoginItemService {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
}

/// The real service: this app as a login item.
public struct SystemLoginItemService: LoginItemService {
    public init() {}

    public var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .notRegistered: .disabled
        case .requiresApproval: .requiresApproval
        case .notFound: .unavailable
        @unknown default: .unavailable
        }
    }

    public func register() throws { try SMAppService.mainApp.register() }
    public func unregister() throws { try SMAppService.mainApp.unregister() }
}

/// S19: Settings ▸ Open Sunshot at login. The system, not UserDefaults, is the source of truth: the user can also
/// remove the login item in System Settings, and the toggle must then show off.
public struct LaunchAtLogin {
    private static let log = Logger(subsystem: "app.sunshot", category: "launch-at-login")
    private let service: any LoginItemService

    public init(service: any LoginItemService = SystemLoginItemService()) {
        self.service = service
    }

    public var status: LoginItemStatus { service.status }

    /// Whether Sunshot will open at login (a pending approval counts: the user already asked for it).
    public var isEnabled: Bool { status == .enabled || status == .requiresApproval }

    /// Turns the login item on or off. Returns the state afterwards, which differs from `enabled` when the
    /// system refused.
    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        guard enabled != isEnabled else { return isEnabled }
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            Self.log.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
        }
        return isEnabled
    }
}

/// S19-AC8: a login launch starts in the background, in the menu bar only: no window and no Dock icon.
/// S19-AC9: so does any launch with Settings ▸ Show the studio when Sunshot opens turned off.
extension LaunchAtLogin {
    /// How long after the Mac starts a launch still counts as a login launch when the launch event doesn't say so.
    public static let bootGraceSeconds: TimeInterval = 120

    /// Whether this launch opens in the background. Only with the menu bar icon shown, so the studio stays one click
    /// away. A login launch is one the launch event marks as a login item, or one within `bootGraceSeconds` of the
    /// Mac starting while Sunshot is a login item (in case the event doesn't carry the mark). With
    /// `studioAtLaunch` off every launch opens in the background. A launch that opens a document never does.
    public static func opensInBackground(
        launchedAsLoginItem: Bool, loginItemEnabled: Bool, systemUptime: TimeInterval, menuBarIconShown: Bool,
        studioAtLaunch: Bool = true, opensDocument: Bool = false
    ) -> Bool {
        guard menuBarIconShown, !opensDocument else { return false }
        return !studioAtLaunch || launchedAsLoginItem || (loginItemEnabled && systemUptime < bootGraceSeconds)
    }

    /// Whether the launch Apple event (`NSAppleEventManager.shared().currentAppleEvent` while
    /// `applicationDidFinishLaunching` runs) marks this launch as a login item.
    public static func launchedAsLoginItem(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == AppleEventCode.coreSuite, event.eventID == AppleEventCode.openApplication
        else { return false }
        return event.paramDescriptor(forKeyword: AppleEventCode.propertyData)?.enumCodeValue
            == AppleEventCode.launchedAsLoginItem
    }
}

/// The four-character codes of the launch event (from CoreServices' AppleEvents.h, written out so Platform needs no
/// CoreServices import).
enum AppleEventCode {
    static let coreSuite: UInt32 = 0x6165_7674  // 'aevt', kCoreEventClass
    static let openApplication: UInt32 = 0x6F61_7070  // 'oapp', kAEOpenApplication
    static let propertyData: UInt32 = 0x7072_6474  // 'prdt', keyAEPropData
    static let launchedAsLoginItem: UInt32 = 0x6C67_6974  // 'lgit', keyAELaunchedAsLogInItem
}
