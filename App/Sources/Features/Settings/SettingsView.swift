import SwiftUI
import MetroDomain

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @State private var showOnboarding = false

    var body: some View {
        @Bindable var settings = settings
        let lang = settings.language
        return NavigationStack {
            List {
                Section {
                    Button { subscription.showPaywall = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "sparkles").font(.title2).foregroundStyle(subscription.isPro ? AnyShapeStyle(.tint) : AnyShapeStyle(.white)).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ProCopy.text("Metro Pro", "مترو پرو", lang)).font(.app(.headline))
                                Text(subscription.isPro
                                     ? ProCopy.text("Your subscription is active", "اشتراک شما فعال است", lang)
                                     : ProCopy.text("Live trip on your Lock Screen, route comparison and more", "سفر زنده روی صفحه قفل، مقایسه مسیرها و امکانات بیشتر", lang))
                                    .font(.app(.caption)).opacity(subscription.isPro ? 0.6 : 0.85)
                            }
                            Spacer()
                            if subscription.isPro {
                                Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                            } else {
                                Text(ProCopy.text("Upgrade", "ارتقا", lang)).font(.app(.subheadline, weight: .bold))
                                    .foregroundStyle(Color(hex: "#123B38")).padding(.horizontal, 12).padding(.vertical, 6).background(.white, in: Capsule())
                            }
                        }.padding(.vertical, 8).foregroundStyle(subscription.isPro ? Color.primary : .white)
                    }.buttonStyle(.plain)
                    .listRowBackground(subscription.isPro ? nil : LinearGradient(colors: [Color(hex: "#0E302D"), Color(hex: "#247566"), Color(hex: "#3BA58C")], startPoint: .leading, endPoint: .trailing))
                    #if DEBUG
                    Toggle("Debug: force Pro", isOn: Binding(get: { subscription.debugForcePro }, set: { subscription.debugForcePro = $0 })).accessibilityIdentifier("debug.forcePro")
                    #endif
                }

                Section {
                    NavigationLink { NetworkLibraryView() } label: {
                        Label(ProCopy.text("Cities & network updates", "شهرها و به‌روزرسانی شبکه", lang), systemImage: "square.stack.3d.up")
                    }
                    NavigationLink { MyPlacesView() } label: {
                        Label(ProCopy.text("My places", "مکان‌های من", lang), systemImage: "house.and.flag")
                    }
                    NavigationLink { TimingSettingsView() } label: {
                        Label(ProCopy.text("Travel time assumptions", "فرض‌های زمان سفر", lang), systemImage: "clock.badge.questionmark")
                    }
                    NavigationLink { DepartureRemindersView() } label: {
                        Label(ProCopy.text("Departure reminders", "یادآوری حرکت", lang), systemImage: "bell.badge")
                    }
                    NavigationLink { TripHistoryView().tripPresentation() } label: {
                        Label(ProCopy.text("My journeys", "سفرهای من", lang), systemImage: "clock.arrow.circlepath")
                    }
                    NavigationLink {
                        FavoritesView()
                    } label: {
                        Label(Loc.favorites.string(for: lang), systemImage: "star")
                    }
                }

                // Each option is its own selectable row (no non-tappable title row).
                Section(header: SectionHeaderLabel(Loc.language.string(for: lang))) {
                    selectRow(Loc.languageEnglish, isOn: settings.language == .english) {
                        settings.language = .english
                    }
                    selectRow(Loc.languageFarsi, isOn: settings.language == .farsi) {
                        settings.language = .farsi
                    }
                }

                Section(header: SectionHeaderLabel(Loc.appearance.string(for: lang))) {
                    selectRow(Loc.themeSystem, isOn: settings.theme == .system) { settings.theme = .system }
                    selectRow(Loc.themeLight, isOn: settings.theme == .light) { settings.theme = .light }
                    selectRow(Loc.themeDark, isOn: settings.theme == .dark) { settings.theme = .dark }
                }

                Section(header: SectionHeaderLabel(Loc.nameDisplay.string(for: lang))) {
                    selectRow(Loc.nameAuto, isOn: settings.nameDisplay == .auto) { settings.nameDisplay = .auto }
                    selectRow(Loc.nameEnglish, isOn: settings.nameDisplay == .english) { settings.nameDisplay = .english }
                    selectRow(Loc.nameFarsi, isOn: settings.nameDisplay == .farsi) { settings.nameDisplay = .farsi }
                }

                Section(header: SectionHeaderLabel(Loc.about.string(for: lang))) {
                    Button {
                        Haptics.tap()
                        showOnboarding = true
                    } label: {
                        Label(Loc.howToUse.string(for: lang), systemImage: "questionmark.circle")
                    }
                    .foregroundStyle(.primary)
                    Text(Loc.dataDisclaimer.string(for: lang))
                        .font(.app(.footnote)).foregroundStyle(.secondary)
                }

            }
            // The list on screen during a live language switch keeps mirrored cells unless it is rebuilt.
            .id(lang)
            .navigationTitle(Loc.tabSettings.string(for: lang))
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingView { showOnboarding = false }
            }
        }
    }

    /// A fully tappable option row with a trailing checkmark when selected.
    private func selectRow(_ text: LocalizedText, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack {
                Text(text.string(for: settings.language))
                    .foregroundStyle(.primary)
                Spacer()
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.app(.body, weight: .semibold))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
