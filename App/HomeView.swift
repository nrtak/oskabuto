import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    private var highLegibility: Bool { textSize.isAccessibilitySize || contrast == .increased }
    private var midnight: Color { Color(red: 0.06, green: 0.18, blue: 0.33) }

    var body: some View {
        GeometryReader { space in
            let compact = space.size.height < 600 || textSize.isAccessibilitySize
            if #available(iOS 26, *), highLegibility {
                homeContent(compact: compact).scrollEdgeEffectHidden(true, for: .bottom)
            } else {
                homeContent(compact: compact)
            }
        }
        .background {
            LinearGradient(colors: [
                Color.blue.opacity(highLegibility ? 0 : (scheme == .dark ? 0.22 : 0.10)),
                .clear
            ], startPoint: .top, endPoint: .center)
            .background(Color(uiColor: .systemGroupedBackground))
            .ignoresSafeArea()
        }
        .navigationTitle("Home")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func homeContent(compact: Bool) -> some View {
        let summary = ReviewSummary(items: state.reviewItems)
        return ScrollView {
            VStack(spacing: compact ? 14 : 22) {
                VStack(spacing: compact ? 6 : 10) {
                    Text("Kabuto Mobile Security")
                        .font(.headline).accessibilityAddTraits(.isHeader)
                    emblem(summary, diameter: compact ? 86 : 126)
                    VStack(spacing: 6) {
                        Text(summary.title).font(.title2.bold())
                            .accessibilityIdentifier("reviewTitle")
                        Text(summary.detail)
                            .font(.subheadline)
                            .foregroundStyle(highLegibility ? Color.primary : Color.secondary)
                            .accessibilityIdentifier("reviewDetail")
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                NavigationLink(value: ProtectionRoute.review) {
                    HStack(spacing: 9) {
                        Text("Review Protection").font(.headline)
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 30)
                }
                .modifier(KabutoPrimaryAction())
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(midnight)

                VStack(alignment: .leading, spacing: 9) {
                    Text("Quick checks")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(highLegibility ? Color.primary : Color.secondary)
                        .padding(.horizontal, 5).accessibilityAddTraits(.isHeader)
                    actionLayout {
                        shortcut(.quickCheck, "Check a link or message", symbol: "link")
                        shortcut(.qr, "Scan a QR code", symbol: "qrcode.viewfinder")
                    }
                }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 20)
            .padding(.top, compact ? 8 : 18)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
    }

    private func emblem(_ summary: ReviewSummary, diameter: CGFloat) -> some View {
        Image("AppMark")
            .resizable().scaledToFit()
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .padding(8)
            .background(Color(uiColor: .secondarySystemGroupedBackground).opacity(reduceTransparency ? 1 : 0.72), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.65), lineWidth: 1))
            .shadow(color: midnight.opacity(0.20), radius: 12, y: 5)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: summary.badge)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(summary.badgeInk)
                    .frame(width: 32, height: 32)
                    .background(summary.badgeFill, in: Circle())
                    .overlay(Circle().stroke(Color(uiColor: .systemGroupedBackground), lineWidth: 3))
                    .padding(5)
            }
            .frame(height: diameter * 1.55)
            .background {
                ZStack {
                    ForEach(0..<3, id: \.self) { index in
                        let size = diameter * (1.44 + CGFloat(index) * 0.38)
                        Circle().stroke(Color.blue.opacity(0.21 - Double(index) * 0.055), lineWidth: 1)
                            .frame(width: size, height: size)
                    }
                }
                .mask(LinearGradient(colors: [.clear, .black, .black, .clear],
                                     startPoint: .top, endPoint: .bottom))
            }
            .accessibilityHidden(true)
    }

    private var actionLayout: AnyLayout {
        textSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private func shortcut(_ route: ProtectionRoute, _ title: String, symbol: String) -> some View {
        NavigationLink(value: route) {
            Group {
                if textSize >= .xxLarge {
                    Label(title, systemImage: symbol).font(.headline)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: symbol).font(.title2.weight(.semibold))
                                .foregroundStyle(highLegibility ? Color.primary : Color.blue)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                        }.accessibilityHidden(true)
                        Text(title).font(.headline)
                    }
                }
            }
            .foregroundStyle(Color(uiColor: .label))
            .fixedSize(horizontal: false, vertical: true)
            .padding(15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(ActionSurface(solid: reduceTransparency || highLegibility))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct ReviewSummary {
    let title: String
    let detail: String
    let badge: String
    let badgeFill: Color
    let badgeInk: Color

    init(items: [ReviewItem]) {
        let remaining = items.filter { $0.group == .action || $0.group == .guided }
        let issue = remaining.contains { $0.group == .action }
        if !issue, let pending = items.first(where: { $0.group == .checking }) {
            title = "Checking protection…"
            detail = pending.name + " · " + pending.status.text
            badge = "clock"
            badgeFill = .blue
            badgeInk = .white
        } else if remaining.isEmpty {
            title = "Review complete"
            detail = "Message Filter and Web Protection reviewed by you"
            badge = "checkmark"
            badgeFill = .blue
            badgeInk = .white
        } else {
            title = remaining.count == 1 ? "1 setting to review" : "\(remaining.count) settings to review"
            detail = remaining.map { item in
                if item.group == .action { return item.status.text }
                return item.id == .device ? "Device passcode" : item.name
            }.formatted(.list(type: .and))
            badge = issue ? "xmark" : "exclamationmark"
            badgeFill = issue ? Color(red: 0.78, green: 0.14, blue: 0.19) : Color(red: 1, green: 0.72, blue: 0.26)
            badgeInk = issue ? .white : .black
        }
    }
}

private struct ActionSurface: ViewModifier {
    let solid: Bool

    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        if #available(iOS 26, *), !solid {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
        }
    }
}
