import ServiceManagement
import SwiftUI

class LaunchAtLogin: ObservableObject {
    static let shared = LaunchAtLogin()

    var isEnabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                appLog.error("Cannot change launch at login: \(error.localizedDescription, privacy: .public)")
            }
            // Refresh the toggle even when the system rejected the change
            objectWillChange.send()
        }
    }
}
