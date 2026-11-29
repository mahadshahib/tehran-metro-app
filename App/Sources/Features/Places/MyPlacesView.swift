import SwiftUI
import MetroDomain

struct MyPlacesView: View {
    @Environment(PlacesStore.self) private var places
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @State private var picking = false
    @State private var pending: StationID?
    @State private var showName = false
    @State private var name = ""
    @State private var kind: CommutePlace.Kind = .custom
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    var body: some View {
        List {
            Section {
                Text(t("Save the metro stations closest to your regular destinations. They become shortcuts in the journey planner.", "ایستگاه‌های نزدیک مقصدهای همیشگی را ذخیره کنید تا در مسیریاب میان‌بر داشته باشید."))
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            Section {
                if places.places.isEmpty {
                    ContentUnavailableView(t("Make Metro yours", "مترو را شخصی کنید"), systemImage: "house.and.flag", description: Text(t("Add Home, Work, or any place you visit often.", "خانه، محل کار یا هر مقصد همیشگی را اضافه کنید.")))
                }
                ForEach(places.places) { place in
                    if let station = model.station(place.stationID) {
                        NavigationLink { JourneyPlannerView(presetDestination: station.id) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: places.symbol(place)).font(.title3).foregroundStyle(.tint).frame(width: 30)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(places.title(place, language: lang)).font(.app(.headline))
                                    Text(settings.stationName(station)).font(.app(.subheadline)).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 6)
                        }
                        .contextMenu {
                            Button(t("Set as Home", "انتخاب به‌عنوان خانه"), systemImage: "house") { places.set(station.id, as: .home) }
                            Button(t("Set as Work", "انتخاب به‌عنوان محل کار"), systemImage: "briefcase") { places.set(station.id, as: .work) }
                        }
                    }
                }.onDelete { offsets in places.remove(Set(offsets.map { places.places[$0].id })) }
            }
        }.navigationTitle(t("My places", "مکان‌های من"))
            .toolbar { Button { picking = true } label: { Image(systemName: "plus") }.accessibilityLabel(t("Add place", "افزودن مکان")) }
            .sheet(isPresented: $picking, onDismiss: { if pending != nil { showName = true } }) {
                StationPickerView(title: t("Choose a station", "انتخاب ایستگاه")) { station in
                    pending = station; name = model.station(station).map { settings.stationName($0) } ?? ""; kind = .custom
                }
            }
            .sheet(isPresented: $showName, onDismiss: { pending = nil }) { placeEditor }
    }
    private var placeEditor: some View {
        NavigationStack {
            Form {
                Picker(t("Place", "نوع مکان"), selection: $kind) {
                    Text(t("Home", "خانه")).tag(CommutePlace.Kind.home)
                    Text(t("Work", "محل کار")).tag(CommutePlace.Kind.work)
                    Text(t("Custom", "دلخواه")).tag(CommutePlace.Kind.custom)
                }
                if kind == .custom { TextField(t("Name", "نام مکان"), text: $name) }
                if let station = pending.flatMap({ model.station($0) }) { StationRow(station: station) }
                if kind != .custom {
                    Text(t("This replaces the station currently saved for this place.", "ایستگاه قبلی ذخیره‌شده برای این مکان جایگزین می‌شود.")).font(.app(.footnote)).foregroundStyle(.secondary)
                }
            }.navigationTitle(t("Save place", "ذخیره مکان")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(Loc.cancel.string(for: lang)) { showName = false } }
                    ToolbarItem(placement: .confirmationAction) { Button(t("Save", "ذخیره")) {
                        if let pending { places.set(pending, as: kind, name: name); Haptics.success() }
                        showName = false
                    }.disabled(kind == .custom && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
                }
        }.presentationDetents([.medium, .large])
    }
}
