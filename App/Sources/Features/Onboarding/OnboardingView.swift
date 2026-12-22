import SwiftUI
import MetroDomain

/// A small, elegant first-launch walkthrough so new users aren't confused.
/// Presented full-screen; calls `onDone` when finished or skipped.
struct OnboardingView: View {
    @Environment(AppSettings.self) private var settings
    let onDone: () -> Void

    @State private var index = 0
    private var lang: AppLanguage { settings.language }

    init(onDone: @escaping () -> Void) {
        self.onDone = onDone
        // The default dots are white and vanish on the light background.
        UIPageControl.appearance().currentPageIndicatorTintColor = .label
        UIPageControl.appearance().pageIndicatorTintColor = .tertiaryLabel
    }

    private struct Page: Identifiable {
        let id = UUID()
        let symbol: String
        let tint: Color
        let title: LocalizedText
        let body: LocalizedText
    }

    private let pages: [Page] = [
        Page(symbol: "tram.fill", tint: Color(hex: "#E0001F"),
             title: Loc.onboardWelcomeTitle, body: Loc.onboardWelcomeBody),
        Page(symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", tint: Color(hex: "#2F4389"),
             title: Loc.onboardPlanTitle, body: Loc.onboardPlanBody),
        Page(symbol: "map.fill", tint: Color(hex: "#007E46"),
             title: Loc.onboardExploreTitle, body: Loc.onboardExploreBody),
        Page(symbol: "wifi.slash", tint: Color(hex: "#EF639F"),
             title: Loc.onboardOfflineTitle, body: Loc.onboardOfflineBody)
    ]

    private var isLast: Bool { index >= pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                // Settings sits behind the paywall, so this is the only place to leave Persian before paying.
                Button((lang == .farsi ? Loc.languageEnglish.en : Loc.languageFarsi.fa)) {
                    Haptics.selection()
                    settings.language = lang == .farsi ? .english : .farsi
                }
                .font(.app(.subheadline, weight: .semibold))
                .accessibilityIdentifier("onboarding.language")
                Spacer()
                Button(Loc.skip.string(for: lang)) { finish() }
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, DS.Spacing.l)
            .padding(.top, DS.Spacing.m)

            TabView(selection: $index) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { i, page in
                    pageView(page).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .animation(UIAccessibility.isReduceMotionEnabled ? nil : .easeInOut, value: index)

            Button {
                Haptics.tap()
                if isLast { finish() }
                else { withMotion { index += 1 } }
            } label: {
                Text((isLast ? Loc.getStarted : Loc.next).string(for: lang))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, DS.Spacing.l)
            .padding(.bottom, DS.Spacing.xl)
        }
        .background(Color(.systemBackground))
    }

    private func pageView(_ page: Page) -> some View {
        GeometryReader { area in
            // Large text sizes need more than one screen; shorter pages stay centered.
            ScrollView { pageContent(page).frame(maxWidth: .infinity, minHeight: area.size.height) }
                .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func pageContent(_ page: Page) -> some View {
        VStack(spacing: DS.Spacing.xl) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [page.tint, page.tint.opacity(0.6)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 132, height: 132)
                    .shadow(color: page.tint.opacity(0.4), radius: 18, y: 8)
                Image(systemName: page.symbol)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            VStack(spacing: DS.Spacing.m) {
                Text(page.title.string(for: lang))
                    .font(.app(.title, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                    .multilineTextAlignment(.center)
                Text(page.body.string(for: lang))
                    .font(.app(.body))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DS.Spacing.xl)
            }
        }
        .padding(.bottom, DS.Spacing.xxl)
    }

    private func finish() {
        Haptics.success()
        onDone()
    }
}
