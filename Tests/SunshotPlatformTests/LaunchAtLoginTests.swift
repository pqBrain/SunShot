import Foundation
import SunshotCore
import Testing

@testable import SunshotPlatform

private final class FakeLoginItem: LoginItemService, @unchecked Sendable {  // SAFETY: tests run it from one task
    var status: LoginItemStatus
    var fails = false
    init(_ status: LoginItemStatus) { self.status = status }
    struct Refused: Error {}
    func register() throws {
        if fails { throw Refused() }
        status = .enabled
    }
    func unregister() throws {
        if fails { throw Refused() }
        status = .disabled
    }
}

@Suite("Launch at login")
struct LaunchAtLoginTests {
    @Test("[S19-AC7] turning it on registers the login item and turning it off removes it")
    func toggles() {
        let service = FakeLoginItem(.disabled)
        let login = LaunchAtLogin(service: service)
        #expect(!login.isEnabled)
        #expect(login.setEnabled(true))
        #expect(service.status == .enabled)
        #expect(!login.setEnabled(false))
        #expect(service.status == .disabled)
    }

    @Test("[S19-AC7] a login item the system refuses leaves the toggle off; one awaiting approval shows on")
    func refusedAndPending() {
        let service = FakeLoginItem(.disabled)
        service.fails = true
        #expect(!LaunchAtLogin(service: service).setEnabled(true))
        #expect(LaunchAtLogin(service: FakeLoginItem(.requiresApproval)).isEnabled)
        #expect(!LaunchAtLogin(service: FakeLoginItem(.unavailable)).isEnabled)
    }

    @Test("[S19-AC8] a launch marked as a login item opens in the background; an ordinary launch does not")
    func loginEvent() {
        let launch = NSAppleEventDescriptor(
            eventClass: AppleEventCode.coreSuite, eventID: AppleEventCode.openApplication, targetDescriptor: nil,
            returnID: -1, transactionID: 0)  // kAutoGenerateReturnID, kAnyTransactionID
        #expect(!LaunchAtLogin.launchedAsLoginItem(launch))
        launch.setParam(
            NSAppleEventDescriptor(enumCode: AppleEventCode.launchedAsLoginItem),
            forKeyword: AppleEventCode.propertyData)
        #expect(LaunchAtLogin.launchedAsLoginItem(launch))
        #expect(!LaunchAtLogin.launchedAsLoginItem(nil))
    }

    @Test(
        "[S19-AC8] background only with the menu bar icon; right after start-up a login item counts as a login launch")
    func backgroundRules() {
        let late = LaunchAtLogin.bootGraceSeconds + 1
        #expect(
            LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: true, loginItemEnabled: true, systemUptime: late, menuBarIconShown: true))
        #expect(
            !LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: true, loginItemEnabled: true, systemUptime: late, menuBarIconShown: false))
        #expect(
            LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: false, loginItemEnabled: true, systemUptime: 30, menuBarIconShown: true))
        #expect(
            !LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: false, loginItemEnabled: false, systemUptime: 30, menuBarIconShown: true))
        #expect(
            !LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: false, loginItemEnabled: true, systemUptime: late, menuBarIconShown: true))
    }

    @Test("[S19-AC9] with the studio off at launch every launch opens in the background, unless it opens a document")
    func studioAtLaunchRules() {
        let late = LaunchAtLogin.bootGraceSeconds + 1
        #expect(
            LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: false, loginItemEnabled: false, systemUptime: late, menuBarIconShown: true,
                studioAtLaunch: false))
        #expect(
            !LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: false, loginItemEnabled: false, systemUptime: late, menuBarIconShown: true,
                studioAtLaunch: true))
        #expect(
            !LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: false, loginItemEnabled: false, systemUptime: late, menuBarIconShown: false,
                studioAtLaunch: false))
        #expect(
            !LaunchAtLogin.opensInBackground(
                launchedAsLoginItem: true, loginItemEnabled: true, systemUptime: 30, menuBarIconShown: true,
                studioAtLaunch: false, opensDocument: true))
    }

    @Test("[S19-AC9] the studio shows at launch by default; the choice is saved, and older settings read as on")
    func studioAtLaunchSetting() throws {
        let suite = "S19-AC9-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        #expect(AppSettings().opensStudioAtLaunch)
        #expect(store.load().opensStudioAtLaunch)
        store.save(AppSettings(opensStudioAtLaunch: false))
        #expect(!store.load().opensStudioAtLaunch)
        store.save(AppSettings())
        #expect(store.load().opensStudioAtLaunch)
    }
}
