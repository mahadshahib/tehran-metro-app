import SwiftUI
import UniformTypeIdentifiers
import MetroDomain
import MetroData

struct NetworkLibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(TransitLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @State private var importing = false
    @State private var downloading = false
    @State private var sourceURL = "https://raw.githubusercontent.com/mahadshahib/tehran-metro-app/main/data/stations.json"
    @State private var preview: Preview?
    @State private var error = false
    @State private var offline = false
    @State private var removal: TransitPack.Metadata?
    @State private var citySelection: OpenTransitCity = .mashhad
    @State private var modeSelection: TransitPack.Metadata.Mode = .metro
    @State private var exported: ExportFile?
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    /// Imported packs are versioned by their OpenStreetMap timestamp; show that as a local date.
    private func versionText(_ version: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: version) else { return version }
        return date.formatted(Date.FormatStyle(date: .long, time: .shortened, locale: lang.swiftUILocale, calendar: lang.calendar))
    }
    private func city(_ metadata: TransitPack.Metadata) -> String { lang == .farsi ? metadata.cityFA : metadata.cityEN }
    private func downloadFailed(_ error: Error) {
        offline = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains((error as? URLError)?.code)
        self.error = true
    }

    var body: some View {
        List {
            Section(header: SectionHeaderLabel(t("Active network", "شبکه فعال"))) {
                Label(model.activeNetwork.map(city) ?? t("Tehran", "تهران"), systemImage: model.activeNetwork?.mode == .brt ? "bus.fill" : "tram.fill").font(.app(.headline))
                Text(Loc.stopsLabel(model.network.stations.count, language: lang) + " · " + Numerals.string(model.network.lines.count, language: lang) + t(" lines", " خط"))
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
                if let metadata = model.activeNetwork {
                    Text(t("Dataset version: ", "نسخه داده: ") + versionText(metadata.version)).font(.app(.caption))
                    Text(metadata.license).font(.app(.caption)).foregroundStyle(.secondary)
                } else {
                    Text(t("Bundled dataset · not live service status", "داده همراه برنامه · بدون وضعیت زنده خطوط")).font(.app(.caption)).foregroundStyle(.secondary)
                }
            }
            Section(header: SectionHeaderLabel(t("Offline networks", "شبکه‌های آفلاین"))) {
                Button { do { try model.useBundled() } catch { self.error = true } } label: {
                    HStack { Label(t("Tehran Metro · bundled", "مترو تهران · همراه برنامه"), systemImage: "tram.fill"); Spacer(); if model.activeNetwork == nil { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) } }
                }.accessibilityAddTraits(model.activeNetwork == nil ? .isSelected : [])
                ForEach(library.installed, id: \.id) { metadata in
                    Button {
                        do { try model.use(library.load(metadata.id)) } catch { self.error = true }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Label(city(metadata) + " · " + (metadata.mode == .brt ? "BRT" : t("Metro", "مترو")), systemImage: metadata.mode == .brt ? "bus.fill" : "tram.fill")
                                Text(versionText(metadata.version)).font(.app(.caption)).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if model.activeNetwork?.id == metadata.id { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                        }
                    }.accessibilityAddTraits(model.activeNetwork?.id == metadata.id ? .isSelected : []).contextMenu {
                        Button(t("Export offline data pack", "خروجی بسته آفلاین"), systemImage: "square.and.arrow.up") {
                            do { exported = ExportFile(url: try library.export(metadata.id)) } catch { self.error = true }
                        }
                        if library.hasBackup(metadata.id) {
                            Button(t("Restore previous version", "بازگردانی نسخه قبلی"), systemImage: "arrow.uturn.backward") {
                                do { let pack = try library.rollback(metadata.id); if model.activeNetwork?.id == metadata.id { try model.use(pack) } } catch { self.error = true }
                            }
                        }
                        Button(t("Remove downloaded network", "حذف شبکه دانلودشده"), systemImage: "trash", role: .destructive) { removal = metadata }
                    }
                }
                ForEach(TransitLibrary.bundled.filter { pack in !library.installed.contains { $0.id == pack.metadata.id } }, id: \.metadata.id) { pack in
                    Button {
                        do { try library.install(pack); try model.use(pack) } catch { self.error = true }
                    } label: {
                        Label(city(pack.metadata) + " · " + (pack.metadata.mode == .brt ? "BRT" : t("Metro", "مترو")), systemImage: pack.metadata.mode == .brt ? "bus.fill" : "tram.fill")
                    }.accessibilityIdentifier("network.bundled.\(pack.metadata.id)")
                }
                Button { importing = true } label: { Label(t("Import city / BRT pack", "افزودن بسته شهر یا BRT"), systemImage: "square.and.arrow.down") }
            }
            Section(header: SectionHeaderLabel(t("Download an OpenStreetMap city", "دریافت شهر از OpenStreetMap"))) {
                Picker(t("City", "شهر"), selection: $citySelection) {
                    ForEach(OpenTransitCity.allCases) { city in Text(lang == .farsi ? city.nameFA : city.nameEN).tag(city) }
                }
                Picker(t("Transport", "نوع حمل‌ونقل"), selection: $modeSelection) {
                    Text(t("Metro", "مترو")).tag(TransitPack.Metadata.Mode.metro)
                    Text("BRT").tag(TransitPack.Metadata.Mode.brt)
                }
                Button {
                    downloading = true
                    Task {
                        defer { downloading = false }
                        do {
                            let result = try await TransitLibrary.downloadCity(citySelection, mode: modeSelection)
                            preview = Preview(pack: result.pack, notice: Numerals.string(result.includedRoutes, language: lang)
                                              + t(" ordered route variants loaded; omitted variants: ", " مسیر مرتب دریافت شد؛ مسیرهای کنارگذاشته‌شده: ")
                                              + Numerals.string(result.skippedRoutes, language: lang))
                        } catch { downloadFailed(error) }
                    }
                } label: { Label(t("Fetch and review city", "دریافت و بررسی شهر"), systemImage: "globe.asia.australia.fill") }.disabled(downloading)
                Text(t("Downloads community data directly from the public Overpass service, without a Metro server. Coverage varies. Only complete PTv2 route stop sequences are used; directions and shared stop areas must be explicitly mapped. This may produce a partial network or no result. No live service status is implied.", "داده مردمی مستقیماً از سرویس عمومی Overpass دریافت می‌شود و سرور اختصاصی لازم ندارد. پوشش متغیر است؛ فقط ترتیب کامل ایستگاه‌ها در مسیرهای PTv2 استفاده می‌شود. جهت حرکت و ایستگاه مشترک باید در منبع مشخص باشند. ممکن است شبکه ناقص باشد یا نتیجه‌ای پیدا نشود. این داده‌ها وضعیت زنده سرویس نیستند."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
                Link("© OpenStreetMap contributors · ODbL", destination: URL(string: "https://www.openstreetmap.org/copyright")!).font(.app(.caption))
            }
            Section(header: SectionHeaderLabel(t("Check a dataset URL", "بررسی آدرس به‌روزرسانی"))) {
                TextField("https://…/network.json", text: $sourceURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.app(.footnote)).environment(\.layoutDirection, .leftToRight)
                Button {
                    downloading = true
                    Task {
                        defer { downloading = false }
                        do { preview = Preview(pack: try await TransitLibrary.download(sourceURL)) } catch { downloadFailed(error) }
                    }
                } label: {
                    HStack { if downloading { ProgressView() }; Label(t("Download and review", "دانلود و بررسی تغییرات"), systemImage: "arrow.down.circle") }
                }.disabled(downloading)
                Text(t("Downloads JSON from an HTTPS source, then validates it before installation. The default URL checks this project's public dataset; availability depends on the repository being published. No Metro server is used.", "داده JSON از منبع HTTPS دریافت و پیش از نصب اعتبارسنجی می‌شود. آدرس پیش‌فرض، داده عمومی همین پروژه را بررسی می‌کند و نیازمند انتشار مخزن است. سرور اختصاصی مترو استفاده نمی‌شود."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
            }
            Section {
                Text(t("Other cities come from OpenStreetMap and are not operator-verified. Only lines with complete stop order in both directions are included. Tehran and Shiraz BRT are not mapped in open data yet.", "شهرهای دیگر از OpenStreetMap آمده‌اند و توسط بهره‌بردار تأیید نشده‌اند. فقط خطوطی که ترتیب کامل ایستگاه‌ها در هر دو جهت را دارند اضافه شده‌اند. BRT تهران و شیراز هنوز در داده‌های باز ثبت نشده است."))
                    .font(.app(.footnote)).foregroundStyle(.secondary)
                Link("© OpenStreetMap contributors · ODbL", destination: URL(string: "https://www.openstreetmap.org/copyright")!).font(.app(.caption))
            }
        }.navigationTitle(t("Cities & network updates", "شهرها و به‌روزرسانی شبکه"))
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
                    let data = try handle.read(upToCount: TransitPack.maximumBytes + 1) ?? Data()
                    guard data.count <= TransitPack.maximumBytes else { throw TransitLibrary.LibraryError.oversizedDownload }
                    preview = Preview(pack: try TransitLibrary.decodeImport(data))
                } catch { self.error = true }
            }
            .sheet(item: $preview) { item in previewSheet(item.pack, notice: item.notice) }
            .sheet(item: $exported) { item in ActivitySheet(items: [item.url]) }
            .alert(t("Could not load this network", "بارگذاری شبکه انجام نشد"), isPresented: $error) {
                Button(t("OK", "باشه"), role: .cancel) { offline = false }
            } message: { Text(offline ? t("You are offline. Connect to the internet and try again. Your saved cities keep working.", "اینترنت وصل نیست. پس از اتصال دوباره تلاش کنید. شهرهای ذخیره‌شده همچنان کار می‌کنند.") : t("Check the connection or choose a valid JSON pack up to 10 MB. OpenStreetMap may not contain complete ordered routes for this city. Coordinates, stations, lines, connections, source and license must be valid. Your current network has been kept.", "اتصال اینترنت را بررسی کنید یا بسته JSON معتبر تا ۱۰ مگابایت انتخاب کنید. ممکن است مسیرهای مرتب کامل برای این شهر در OpenStreetMap موجود نباشد. مختصات، ایستگاه‌ها، خطوط، ارتباطات، منبع و مجوز باید معتبر باشند. شبکه فعلی شما حفظ شده است.")) }
            .confirmationDialog(t("Remove this downloaded network?", "شبکه دانلودشده حذف شود؟"), isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }), titleVisibility: .visible) {
                Button(t("Remove", "حذف"), role: .destructive) {
                    guard let removal else { return }
                    do {
                        let wasActive = model.activeNetwork?.id == removal.id
                        try library.remove(removal.id)
                        if wasActive { try model.useBundled() }
                    } catch { self.error = true }
                    self.removal = nil
                }
            }
    }
    private func previewSheet(_ pack: TransitPack, notice: String?) -> some View {
        NavigationStack {
            List {
                Section {
                    Text(city(pack.metadata) + " · " + pack.metadata.mode.rawValue.uppercased()).font(.app(.title2, weight: .bold))
                    Text(Numerals.string(pack.stations.count, language: lang) + t(" stations", " ایستگاه") + " · " + Numerals.string(pack.lines.count, language: lang) + t(" lines", " خط"))
                    Text(versionText(pack.metadata.version)).font(.app(.subheadline))
                    if let notice { Text(notice).font(.app(.caption)).foregroundStyle(.secondary) }
                    Text(pack.metadata.license).font(.app(.caption))
                    if pack.stationsWithoutRideConnections > 0 {
                        Label(Numerals.string(pack.stationsWithoutRideConnections, language: lang) + t(" active stations have no usable ride connection in this dataset. Routes to them may be unavailable.", " ایستگاه فعال در این داده‌ها اتصال قابل استفاده برای سفر ندارند و ممکن است مسیریابی نشوند."), systemImage: "exclamationmark.triangle")
                            .font(.app(.caption)).foregroundStyle(.warning)
                    }
                    if let source = URL(string: pack.metadata.sourceURL) { Link(t("Declared source", "منبع اعلام‌شده"), destination: source) }
                }
                if pack.metadata.id == model.activeNetworkID, let new = try? pack.scopedNetwork() {
                    let changes = NetworkChangeSummary(old: model.network, new: new)
                    Section(header: SectionHeaderLabel(t("Changes to active network", "تغییرات شبکه فعلی"))) {
                        Text(t("Added: ", "اضافه‌شده: ") + Numerals.string(changes.added, language: lang))
                        Text(t("Removed: ", "حذف‌شده: ") + Numerals.string(changes.removed, language: lang))
                        Text(t("Updated: ", "تغییریافته: ") + Numerals.string(changes.changed, language: lang))
                    }
                }
                Section {
                    Text(t("Review the source before installing. Installing switches the active network and keeps this pack offline. Existing bookmarks and trip history are retained; each city's station IDs stay separate.", "پیش از نصب، منبع را بررسی کنید. پس از نصب، شبکه فعال عوض می‌شود و بسته آفلاین می‌ماند. علاقه‌مندی‌ها و سابقه سفر حفظ می‌شوند و شناسه ایستگاه‌های شهرها جدا می‌ماند."))
                        .font(.app(.footnote)).foregroundStyle(.secondary)
                    Button(t("Install and use network", "نصب و استفاده از شبکه")) {
                        do { try library.install(pack); preview = nil; try model.use(pack) } catch { self.error = true }
                    }.font(.app(.headline))
                }
            }.navigationTitle(t("Review network", "بررسی شبکه")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(Loc.cancel.string(for: lang)) { preview = nil } }
        }
    }
    private struct Preview: Identifiable { let pack: TransitPack; var notice: String? = nil; var id: String { pack.metadata.id } }
    private struct ExportFile: Identifiable { let url: URL; var id: String { url.path } }
}
