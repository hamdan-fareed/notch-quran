import Foundation
import ServiceManagement

@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published var isEnabled: Bool = false
    @Published var statusNote: String? = nil

    init() {
        refresh()
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        isEnabled = (status == .enabled)
        if status == .requiresApproval {
            statusNote = "Approval required in System Settings → Login Items."
        } else {
            statusNote = nil
        }
    }

    func setEnabled(_ enabled: Bool) {
        statusNote = nil
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            refresh()
        } catch {
            refresh()
            statusNote = "Launch at Login requires running from Notch Quran.app (\(error.localizedDescription))."
        }
    }
}
