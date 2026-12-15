import SwiftUI

extension ProtectionRoute {
    @MainActor @ViewBuilder var destination: some View {
        switch self {
        case .review: ProtectionReviewView()
        case .device: DeviceSecurityView()
        case .calls: CallsView()
        case .privacy: PrivacyChecksView()
        case .network: NetworkCheckView()
        case .guided(.messages): MessageFilterView()
        case .guided(.web): DNSView()
        case .quickCheck: SafetyToolView()
        case .qr: SafetyToolView(tool: .qr)
        }
    }
}

struct ReviewItem: Identifiable {
    enum Group { case action, guided, reviewed, verified, checking }

    let id: ProtectionRoute
    let name: String
    let symbol: String
    let status: CheckStatus

    var group: Group {
        switch status {
        case .attention: return .action
        case .unverified: return .guided
        case .reviewed: return .reviewed
        case .verified: return .verified
        case .pending: return .checking
        }
    }
}

extension AppState {
    func guidedStatus(_ check: GuidedCheck) -> CheckStatus {
        reviewed.contains(check) ? .reviewed("Reviewed by you") : .unverified("Needs review")
    }

    var callReview: ReviewItem {
        ReviewItem(id: .calls, name: "Call Protection", symbol: "phone", status: callStatus)
    }

    var deviceReview: ReviewItem {
        ReviewItem(id: .device, name: "Device Security", symbol: "iphone", status: passcodeStatus)
    }

    var messageReview: ReviewItem {
        ReviewItem(id: .guided(.messages), name: "Message Filter", symbol: "message", status: guidedStatus(.messages))
    }

    var webReview: ReviewItem {
        ReviewItem(id: .guided(.web), name: "Web Protection", symbol: "globe", status: guidedStatus(.web))
    }

    var reviewItems: [ReviewItem] { [callReview, deviceReview, messageReview, webReview] }
}

struct GuidedReviewButton: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let check: GuidedCheck

    var body: some View {
        Section {
            Button(state.reviewed.contains(check) ? "Undo review" : "Mark as reviewed") {
                if state.reviewed.contains(check) { state.reviewed.remove(check) }
                else { state.reviewed.insert(check) }
                dismiss()
            }
            .modifier(KabutoPrimaryAction())
        } footer: {
            Text("Only for this visit. This doesn’t change or verify your iPhone settings.")
        }
    }
}

private struct ProtectionReviewView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        List {
            checks(.action, "Needs attention")
            checks(.guided, "Needs review")
            checks(.checking, "Checking")
            checks(.reviewed, "Reviewed by you")
            checks(.verified, "Verified by iOS")
        }
        .navigationTitle("Review Protection")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func checks(_ group: ReviewItem.Group, _ heading: String) -> some View {
        let items = state.reviewItems.filter { $0.group == group }
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
                    ReviewLink(item: item)
                }
            } header: { Text(heading) }
        }
    }
}

private struct ReviewLink: View {
    let item: ReviewItem
    var body: some View {
        NavigationLink(value: item.id) {
            FeatureLabel(name: item.name, symbol: item.symbol) {
                StatusLabel(status: item.status)
            }
        }
    }
}

struct ProtectionView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        List {
            Section("Calls and messages") {
                ReviewLink(item: state.callReview)
                ReviewLink(item: state.messageReview)
            }
            Section("Web and network") {
                ReviewLink(item: state.webReview)
                NavigationLink(value: ProtectionRoute.network) {
                    FeatureLabel(name: "Network Check", symbol: "wifi") {
                        Text("Connection and Wi-Fi settings")
                    }
                }
            }
            Section("Device and privacy") {
                ReviewLink(item: state.deviceReview)
                NavigationLink(value: ProtectionRoute.privacy) {
                    FeatureLabel(name: "Privacy Checks", symbol: "hand.raised") {
                        Text("Browser and app permissions")
                    }
                }
                .accessibilityIdentifier("privacyChecksLink")
            }
        }
        .navigationTitle("Protection")
    }
}

struct ToolsView: View {
    var body: some View {
        List {
            Section {
                tool(.link, "Link Checker", "link", "See the destination without opening it")
                tool(.message, "Message Checker", "message", "Look for common scam wording")
                tool(.qr, "QR Safety Scanner", "qrcode.viewfinder", "Use the camera or a photo")
            }
            Section("From other apps") {
                SettingsSteps(steps: ["Tap Share on a link or message.", "Choose Check with Kabuto."])
            }
        }
        .navigationTitle("Tools")
    }

    private func tool(_ tool: SafetyToolView.Tool, _ name: String, _ symbol: String, _ detail: String) -> some View {
        NavigationLink {
            SafetyToolView(tool: tool)
        } label: {
            FeatureLabel(name: name, symbol: symbol) { Text(detail) }
        }
    }
}

private struct FeatureLabel<Detail: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let name: String
    let symbol: String
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        HStack(spacing: 12) {
            if !textSize.isAccessibilitySize {
                Image(systemName: symbol).font(.title3).foregroundStyle(.blue)
                    .frame(width: 38, height: 38)
                    .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                detail().font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 4)
    }
}
