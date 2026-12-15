import SwiftUI
import CallKit
import LocalAuthentication
import UserNotifications

struct ActivityItem: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let summary: String
}

@MainActor final class AppState: ObservableObject {
    @Published private(set) var activities: [ActivityItem] = []
    @Published private(set) var activityUnavailable = false
    @Published private(set) var calls: [CallEntry] = []
    @Published private(set) var previousCallList: [CallEntry]?
    @Published private(set) var callsUnavailable = false
    @Published private var directoryState = CallDirectoryState.checking
    @Published private(set) var callReload: CallDirectoryState.Reload =
        UserDefaults.standard.bool(forKey: "callReloadPending") ? .retryNeeded : .idle
    var callStatus: CheckStatus {
        directoryState.status(reload: callReload, readable: !callsUnavailable, hasRules: !calls.isEmpty)
    }
    @Published private(set) var passcodeStatus = CheckStatus.pending("Checking…")
    @Published var reviewed: Set<GuidedCheck> = []
    @Published private(set) var customDNS = ""
    private var statusRequest = UUID()
    @Published var notice = ""
    @Published private(set) var dontSave: Bool
    @Published private(set) var cadence: Int
    @Published private(set) var schedulingReview = false
    private let activityURL: URL
    static let extensionID = (Bundle.main.bundleIdentifier ?? "com.example.privacyguard") + ".CallDirectory"

    init() {
        dontSave = UserDefaults.standard.object(forKey: "dontSave") as? Bool ?? true
        cadence = UserDefaults.standard.object(forKey: "cadence") as? Int ?? 0
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var excluded = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try? excluded.setResourceValues(values)
        activityURL = directory.appendingPathComponent("activity.json")
        if let saved = UserDefaults.standard.string(forKey: "dnsCustom") {
            let trimmed = saved.trimmingCharacters(in: .whitespacesAndNewlines)
            if DNSProfile.validatedURL(trimmed) != nil { customDNS = trimmed }
            else { UserDefaults.standard.removeObject(forKey: "dnsCustom") }
        }
        reloadLocalData()
    }

    func editCustomDNS(_ text: String) {
        guard text != customDNS else { return }
        customDNS = text
        reviewed.remove(.web)
        let endpoint = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if DNSProfile.validatedURL(endpoint) != nil {
            UserDefaults.standard.set(endpoint, forKey: "dnsCustom")
        } else {
            UserDefaults.standard.removeObject(forKey: "dnsCustom")
        }
    }

    func reloadLocalData() {
        do {
            if dontSave {
                try removeActivityFile()
                activities = []
            } else {
                activities = try JSONDecoder().decode([ActivityItem].self, from: Data(contentsOf: activityURL))
            }
            activityUnavailable = false
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            activities = []
            activityUnavailable = false
        } catch {
            activityUnavailable = true
        }
        do {
            let loaded = try CallStore.read()
            if loaded != calls { previousCallList = nil }
            calls = loaded
            callsUnavailable = false
        } catch {
            callsUnavailable = true
        }
    }

    private func removeActivityFile() throws {
        do { try FileManager.default.removeItem(at: activityURL) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { return }
    }

    func setDontSave(_ disabled: Bool) {
        guard disabled != dontSave else { return }
        if disabled {
            dontSave = true
            UserDefaults.standard.set(true, forKey: "dontSave")
            activities = []
        }
        do {
            try removeActivityFile()
            activityUnavailable = false
            if !disabled {
                dontSave = false
                UserDefaults.standard.set(false, forKey: "dontSave")
            }
        } catch {
            activityUnavailable = true
            notice = "Activity saving is off. Couldn’t remove the previous history. Unlock your device and retry in Settings → Activity history."
        }
    }

    func record(_ summary: String) {
        guard !dontSave else { return }
        guard !activityUnavailable else {
            notice = "History is unavailable. This check was not saved."
            return
        }
        let updated = [ActivityItem(summary: summary)] + Array(activities.prefix(99))
        do {
            try JSONEncoder().encode(updated).write(to: activityURL, options: [.atomic, .completeFileProtection])
            activities = updated
        } catch { notice = "Could not update local activity: \(error.localizedDescription)" }
    }

    func clear() {
        do {
            try removeActivityFile()
            activities = []
            activityUnavailable = false
        } catch { notice = "Could not delete local activity: \(error.localizedDescription)" }
    }
    func refreshProtection() {
        var error: NSError?
        if LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            passcodeStatus = .verified("Passcode set · verified")
        } else {
            passcodeStatus = (error as? LAError)?.code == .passcodeNotSet
                ? .attention("No passcode set") : .unverified("Passcode not verified")
        }
        refreshCalls()
    }

    func refreshCalls() {
        let request = UUID()
        statusRequest = request
        if directoryState == .enabled { directoryState = .checking }
        CXCallDirectoryManager.sharedInstance.getEnabledStatusForExtension(withIdentifier: Self.extensionID) { status, error in
            Task { @MainActor in
                guard request == self.statusRequest else { return }
                guard error == nil else { self.directoryState = .unknown; return }
                switch status {
                case .enabled: self.directoryState = .enabled
                case .disabled: self.directoryState = .disabled
                default: self.directoryState = .unknown
                }
            }
        }
    }
    func undoCallChange() {
        guard let previousCallList else { return }
        if saveCalls(previousCallList) { self.previousCallList = nil }
    }

    @discardableResult func saveCalls(_ entries: [CallEntry]) -> Bool {
        guard !callsUnavailable, callReload != .updating else { return false }
        do {
            let ordered = entries.sorted { $0.number < $1.number }
            guard ordered != calls else {
                if callReload == .retryNeeded { reloadCallRules() }
                return true
            }
            try CallStore.write(ordered)
            previousCallList = calls
            calls = ordered
            reloadCallRules()
            return true
        } catch { notice = "Call list not saved: \(error.localizedDescription)"; return false }
    }

    func reloadCallRules() {
        guard !callsUnavailable, callReload != .updating else { return }
        callReload = .updating
        UserDefaults.standard.set(true, forKey: "callReloadPending")
        CXCallDirectoryManager.sharedInstance.reloadExtension(withIdentifier: Self.extensionID) { error in
            Task { @MainActor in
                self.refreshCalls()
                self.callReload = error == nil ? .idle : .retryNeeded
                UserDefaults.standard.set(error != nil, forKey: "callReloadPending")
                if error != nil {
                    self.notice = "Your changes were saved on this device. Check that Call Protection is on, then retry loading the rules."
                }
            }
        }
    }
    func scheduleReview(every days: Int, announce: Bool = true) async {
        guard !schedulingReview, [0, 1, 7, 30].contains(days) else { return }
        schedulingReview = true
        defer { schedulingReview = false }
        let center = UNUserNotificationCenter.current()
        do {
            if days == 0 {
                center.removePendingNotificationRequests(withIdentifiers: [ReviewNotificationDelegate.reminderID])
                if announce { notice = "Review reminders off" }
            } else {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else { notice = "Allow notifications in Settings to receive reminders."; return }
                let content = UNMutableNotificationContent()
                content.title = "Protection Review"
                content.body = "Review your passcode, call and message filters, and web protection."
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(days) * 86400, repeats: true)
                try await center.add(.init(identifier: ReviewNotificationDelegate.reminderID, content: content, trigger: trigger))
                notice = days == 1 ? "Daily review scheduled" : "Review scheduled every \(days) days"
            }
            cadence = days
            UserDefaults.standard.set(days, forKey: "cadence")
        } catch { notice = "Reminder failed: \(error.localizedDescription)" }
    }
}
