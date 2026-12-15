enum GuidedCheck: Hashable {
    case messages, web
}

enum ProtectionRoute: Hashable {
    case review, device, calls, privacy, network, guided(GuidedCheck), quickCheck, qr

    static func openingReview(from path: [Self]) -> [Self] {
        if let review = path.firstIndex(of: .review) {
            return Array(path[...review])
        }
        return path + [.review]
    }
}

enum CheckStatus: Equatable {
    case verified(String), attention(String), unverified(String), pending(String), reviewed(String)

    var text: String {
        switch self {
        case .verified(let value), .attention(let value), .unverified(let value), .pending(let value), .reviewed(let value): return value
        }
    }
}

enum CallDirectoryState: CaseIterable {
    case checking, unknown, disabled, enabled

    enum Reload: CaseIterable { case idle, updating, retryNeeded }

    func status(reload: Reload, readable: Bool, hasRules: Bool) -> CheckStatus {
        if self == .disabled { return .attention("Call Protection is off") }
        guard readable else { return .unverified("Call list unavailable") }
        switch reload {
        case .retryNeeded: return .unverified("Retry loading your call rules")
        case .updating: return .pending("Updating call rules…")
        case .idle: break
        }
        if self == .checking { return .pending("Checking…") }
        guard self == .enabled else { return .unverified("Call Protection not verified") }
        return hasRules ? .verified("Enabled · verified") : .unverified("Enabled · no numbers added")
    }
}
