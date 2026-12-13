import AppKit
import Combine
import GitHubReleaseUpdaterUI
import UserNotifications

@MainActor
final class AppUpdateCoordinator: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private let ocrTask: OCRTask
    private let controller: UpdateController
    private let checkItem: NSMenuItem
    private var ocrObservation: AnyCancellable?
    @Published private var checkRequested = false
    private var versionBeforeCheck: String?

    init(ocrTask: OCRTask, preferences: UserDefaults) {
        self.ocrTask = ocrTask
        let controller = UpdateController(
            configuration: .init(repository: "pddd/GUI4OCRMyPDF", assetName: "GUI4OCRMyPDF-{tag}.zip"),
            defaults: preferences
        )
        self.controller = controller
        // The package returns its version, check, and automatic-check items in that order.
        checkItem = controller.makeMenuItems()[1]
        super.init()

        controller.onStateChange = { [weak self] state in
            self?.objectWillChange.send()
            switch state {
            case .idle, .available:
                // A manual check can transition from idle to confirming in the same turn.
                Task { @MainActor [weak self] in self?.settleCheck() }
            case .checking, .confirming, .downloading, .installing:
                break
            }
        }
        ocrObservation = ocrTask.$lockedSettings.removeDuplicates().sink { [weak self] locked in
            guard !locked else { return }
            Task { @MainActor [weak self] in self?.startRequestedCheck() }
        }
    }

    func start() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["GUI4OCR_UI_TEST_UPDATE_RELEASE"] == "1" {
            URLProtocol.registerClass(UpdateReleaseTestProtocol.self)
        }
        #endif
        UNUserNotificationCenter.current().delegate = self
        controller.start(handleNotificationClicks: false)
    }

    var automaticallyChecksForUpdates: Bool {
        get { controller.automaticallyChecksForUpdates }
        set {
            objectWillChange.send()
            controller.automaticallyChecksForUpdates = newValue
        }
    }

    var canRequestCheck: Bool {
        !checkRequested && !ocrTask.isUpdatingApp && checkItem.isEnabled
    }

    func checkTitle(localization: InterfaceLocalization) -> String {
        if checkRequested {
            return localization.string("Update Check Queued")
        }
        return switch controller.state {
        case .idle:
            localization.string("Check for Updates…")
        case .checking:
            localization.string("Checking for Updates…")
        case .available(let update), .confirming(let update):
            String(format: localization.string("Update to %@…"), update.version.description)
        case .downloading(let progress):
            String(format: localization.string("Downloading Update… %@"),
                   progress.formatted(.percent.precision(.fractionLength(0)).locale(localization.locale)))
        case .installing:
            localization.string("Installing Update…")
        }
    }

    func requestCheck() {
        guard !ocrTask.isUpdatingApp else { return }
        checkRequested = true
        startRequestedCheck()
    }

    private func startRequestedCheck() {
        guard checkRequested, checkItem.isEnabled, ocrTask.beginAppUpdate() else { return }
        checkRequested = false
        versionBeforeCheck = try? controller.updater.installedVersion().description
        controller.checkForUpdates()
    }

    private func settleCheck() {
        if ocrTask.isUpdatingApp, controller.state == .idle {
            let installedVersion = try? controller.updater.installedVersion().description
            // If the bundle was swapped, keep OCR paused until the new version launches.
            if installedVersion == versionBeforeCheck {
                objectWillChange.send()
                ocrTask.endAppUpdate()
            }
        }
        startRequestedCheck()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        // This is the available-update notification identifier in GitHubReleaseUpdaterUI 0.2.0.
        guard response.notification.request.identifier == "GitHubReleaseUpdater.available",
              response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await requestCheck()
    }
}

#if DEBUG
/// Exercises the package's real confirmation dialog without depending on a published newer version.
private final class UpdateReleaseTestProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "api.github.com" && request.url?.path == "/repos/pddd/GUI4OCRMyPDF/releases"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                             headerFields: ["Content-Type": "application/json"]) else { return }
        let release = """
        [{
            "tag_name": "v99.0.0", "draft": false, "prerelease": false,
            "assets": [{
                "name": "GUI4OCRMyPDF-v99.0.0.zip", "size": 4096,
                "browser_download_url": "https://github.com/pddd/GUI4OCRMyPDF/releases/download/v99.0.0/GUI4OCRMyPDF-v99.0.0.zip",
                "digest": "sha256:\(String(repeating: "0", count: 64))"
            }]
        }]
        """
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(release.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
