import SwiftUI
import MetroDomain
import MetroCommerce

struct ProView: View {
    @Environment(SubscriptionStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var phone = ""
    @FocusState private var phoneFocused: Bool
    /// The whole app sits behind this screen, so there is nothing to go back to.
    var locked = false
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    if store.isPro { activeCard } else { purchaseCard }
                    Text(t("Everything in Pro", "همه امکانات پرو")).font(.app(.title3, weight: .bold)).padding(.top, 4)
                    VStack(alignment: .leading, spacing: 18) {
                        feature("map.fill", .indigo, t("Offline map and route planning", "نقشه آفلاین و مسیریابی"), t("The metro map, station search, nearby stations and journey planning, all without internet.", "نقشه مترو، جست‌وجوی ایستگاه، نزدیک‌ترین ایستگاه و مسیریابی، همه بدون اینترنت."))
                        feature("lock.iphone", .teal, t("Live trip on your Lock Screen", "سفر زنده روی صفحه قفل"), t("See your current and next station on the Lock Screen and Dynamic Island, and mark each stop without opening the app.", "ایستگاه فعلی و بعدی را روی صفحه قفل و Dynamic Island ببینید و بدون بازکردن برنامه، ایستگاه‌ها را علامت بزنید."))
                        feature("figure.walk.motion", .green, t("A companion for every stop", "همراه شما در هر ایستگاه"), t("Resume your trip after closing the app, follow every stop, and optionally hear spoken prompts.", "پس از بستن برنامه سفر را ادامه دهید، ایستگاه‌ها را دنبال کنید و در صورت تمایل راهنمای صوتی بشنوید."))
                        feature("arrow.triangle.branch", .blue, t("Compare your options", "بهترین مسیر را انتخاب کنید"), t("Compare stops, transfers and estimated travel time side by side.", "تعداد ایستگاه، تعویض خط و زمان تقریبی مسیرها را مقایسه کنید."))
                        feature("line.3.horizontal.decrease.circle", .purple, t("Choose the lines you ride", "خطوط مسیر را خودتان انتخاب کنید"), t("Exclude a line and find another way using the offline network.", "یک خط را کنار بگذارید و با شبکه آفلاین مسیر جایگزین پیدا کنید."))
                        feature("point.3.connected.trianglepath.dotted", .orange, t("Stop along the way", "توقف بین راه"), t("Add an intermediate station and a stopover duration. Get separate boarding directions for each ride.", "ایستگاه میانی و مدت توقف اضافه کنید و برای هر بخش، راهنمای سوارشدن جدا بگیرید."))
                        feature("clock.badge.checkmark", .pink, t("Plan when to leave", "به‌موقع راه بیفتید"), t("Choose an arrival time and buffer, then save a local departure reminder.", "زمان رسیدن و حاشیه اطمینان را تعیین کنید و یادآوری محلی حرکت بگیرید."))
                    }.metroCard()
                    Text(t("Travel times are estimates; train schedules are not available.", "زمان سفر تخمینی است؛ جدول حرکت قطارها در دسترس نیست."))
                        .font(.app(.footnote)).foregroundStyle(.secondary)
                }.padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(t("Metro Pro", "مترو پرو"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if !locked { ToolbarItem(placement: .confirmationAction) { Button(t("Done", "تمام")) { dismiss() } } }
                // The number pad has no return key and covers the Continue button.
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(t("Continue", "ادامه")) { submitPhone() }.font(.app(.headline)).disabled(store.busy)
                        .accessibilityIdentifier("subscription.keyboardContinue")
                } }
            .onAppear { store.paywallAppeared() }
            .onDisappear { store.paywallDisappeared() }
            .task { await store.load(language: lang) }
        }
    }

    private func submitPhone() {
        phoneFocused = false
        Task { await store.usePhone(phone, language: lang) }
    }
    private var hero: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("METRO PRO", "مترو پرو")).font(.app(.caption, weight: .bold)).tracking(lang == .farsi ? 0 : 3).opacity(0.85)
                Text(t("Your everyday commute,\na little easier.", "رفت‌وآمد هر روز،\nکمی آسوده‌تر."))
                    .font(.app(.title, weight: .bold)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                Image(systemName: "tram.fill").font(.system(size: 34, weight: .semibold))
                    .padding(16).background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 22))
                    .accessibilityHidden(true)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)   // larger, and its words break in the middle
        .foregroundStyle(.white).padding(22)
        .background(LinearGradient(colors: [Color(hex: "#0E302D"), Color(hex: "#247566"), Color(hex: "#3BA58C")], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28))
    }
    private func feature(_ icon: String, _ tint: Color, _ title: String, _ subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 38, height: 38).background(tint.gradient, in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.app(.headline))
                Text(subtitle).font(.app(.subheadline)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    /// Shown next to the button that caused it; below the card it was off screen.
    @ViewBuilder private var statusMessage: some View {
        if let message = store.message {
            Label(message, systemImage: store.isPro ? "checkmark.circle.fill" : "exclamationmark.circle")
                .font(.app(.subheadline)).foregroundStyle(store.isPro ? .success : .warning)
                .accessibilityIdentifier("subscription.message")
        }
    }
    private var activeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(t("Pro is active", "اشتراک پرو فعال است"), systemImage: "checkmark.seal.fill").font(.app(.headline)).foregroundStyle(.success)
            if let expiry = store.entitlement?.expiresAt {
                Text(t("Valid until ", "معتبر تا ") + expiry.formatted(Date.FormatStyle(locale: lang.swiftUILocale, calendar: lang.calendar).year().month().day()))
            }
            Text(t("Manage renewal in SibApp. Use the same number to restore on another device.", "تمدید اشتراک را در سیب‌اپ مدیریت کنید. برای بازیابی در دستگاه دیگر همین شماره را وارد کنید."))
                .font(.app(.footnote)).foregroundStyle(.secondary)
            statusMessage
            accountActions
        }.metroCard()
    }
    private var purchaseCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            productChoices
            if !store.isConfigured {
                Label(t("Subscriptions are being prepared. Please check back soon.", "خرید اشتراک در حال آماده‌سازی است. به‌زودی دوباره سر بزنید."), systemImage: "clock")
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
            } else if !store.isSignedIn {
                Text(t("Your SibApp mobile number", "شماره موبایل حساب سیب‌اپ")).font(.app(.subheadline, weight: .semibold))
                TextField("0912 345 6789", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber).focused($phoneFocused)
                    .font(.app(.title3)).padding(14)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(.separator)))
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("subscription.phone")
                primary(t("Continue", "ادامه")) { submitPhone() }
                statusMessage
                Text(t("Already subscribed? The same number restores Pro on any device.", "قبلاً خریده‌اید؟ با همین شماره، پرو روی هر دستگاهی بازیابی می‌شود."))
                    .font(.app(.footnote)).foregroundStyle(.secondary)
            } else {
                primary(t("Subscribe in SibApp", "خرید اشتراک در سیب‌اپ")) {
                    if let url = store.purchaseURL() {
                        openURL(url) { success in if !success { store.couldNotOpen(language: lang) } }
                    }
                }
                statusMessage
                Divider()
                Text(t("Paid but still locked? Check that this is your SibApp number, then tap Restore purchases.", "پرداخت کرده‌اید ولی فعال نشده؟ مطمئن شوید این شماره حساب سیب‌اپ شماست و بعد «بازیابی خریدها» را بزنید."))
                    .font(.app(.footnote)).foregroundStyle(.secondary)
                accountActions
            }
            Label(t("Secure payment in SibApp. Renewal is managed there.", "پرداخت امن در سیب‌اپ. تمدید هم همان‌جا مدیریت می‌شود."), systemImage: "lock.shield")
                .font(.app(.caption)).foregroundStyle(.secondary)
        }.metroCard()
    }
    private func price(_ toman: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Numerals.locale(for: lang)
        return (f.string(from: NSNumber(value: toman)) ?? String(toman)) + t(" toman", " تومان")
    }
    private var productChoices: some View {
        @Bindable var store = store
        // Side by side, the unbreakable price and badge push the whole screen off its edges at large text sizes.
        let stacked = typeSize.isAccessibilitySize
        let row = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        let heading = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return VStack(spacing: 10) {
            ForEach(store.products) { product in
                let selected = store.selectedProductID == product.id
                let info = store.prices[product.id]
                Button { store.selectedProductID = product.id; Haptics.selection() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(selected ? Color.accentColor : .secondary)
                        row {
                            VStack(alignment: .leading, spacing: 3) {
                                heading {
                                    Text(product.annual ? t("Yearly", "سالانه") : t("Monthly", "ماهانه")).font(.app(.headline)).fixedSize(horizontal: !stacked, vertical: true)
                                    if product.annual, let saving = store.annualSaving {
                                        Text(t("Save ", "") + Numerals.string(saving, language: lang) + t("%", "٪ صرفه‌جویی"))
                                            .font(.app(.caption2, weight: .bold)).foregroundStyle(.white).lineLimit(stacked ? nil : 1).fixedSize(horizontal: !stacked, vertical: true)
                                            .padding(.horizontal, 7).padding(.vertical, 3).background(Color(hex: "#A84B00"), in: RoundedRectangle(cornerRadius: 12))
                                    }
                                }
                                if product.annual, let info, info.lengthDays > 0 {
                                    Text(price(info.priceToman * 30 / info.lengthDays) + t(" / month", " در ماه"))
                                        .font(.app(.caption)).foregroundStyle(.secondary)
                                }
                            }
                            if !stacked { Spacer() }
                            Text(info.map { price($0.priceToman) } ?? t("Price in SibApp", "قیمت در سیب‌اپ"))
                                .font(.app(.subheadline, weight: .bold)).fixedSize(horizontal: !stacked, vertical: true)
                        }
                        if stacked { Spacer(minLength: 0) }
                    }.padding(14).foregroundStyle(.primary)
                        .background(selected ? Color.accentColor.opacity(0.10) : Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
                }.buttonStyle(.plain).disabled(store.busy)
                    .accessibilityIdentifier(product.annual ? "subscription.annual" : "subscription.monthly")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var accountActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let phone = store.phone { Text(phone).font(.app(.headline)).environment(\.layoutDirection, .leftToRight) }
            Button { Task { await store.restore(language: lang) } } label: { Label(t("Restore purchases", "بازیابی خریدها"), systemImage: "arrow.clockwise") }.disabled(store.busy)
            Button(t("Change phone number", "تغییر شماره موبایل"), role: .destructive) { store.signOut() }.disabled(store.busy)
        }.font(.app(.subheadline))
    }
    private func primary(_ title: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            HStack { Spacer(); if store.busy { ProgressView().tint(.white) }; Text(title).font(.app(.headline)); Spacer() }.padding(.vertical, 8)
        }.buttonStyle(.borderedProminent).disabled(store.busy).accessibilityIdentifier("subscription.continue")
    }
}
