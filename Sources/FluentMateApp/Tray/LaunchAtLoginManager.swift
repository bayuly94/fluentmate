import Foundation
import ServiceManagement

public enum LaunchAtLoginManager {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    public static var statusDescriptionID: String? {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Aktif — FluentMate akan berjalan otomatis saat Mac menyala."
        case .requiresApproval:
            return "Menunggu izin di System Settings → General → Login Items."
        case .notFound:
            return "Pindahkan FluentMate.app ke /Applications agar Start on Startup aktif."
        case .notRegistered:
            return nil
        @unknown default:
            return nil
        }
    }

    public static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
