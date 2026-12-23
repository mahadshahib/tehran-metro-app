import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct MetroWidgets: WidgetBundle {
    var body: some Widget { TripLiveActivityWidget() }
}

struct TripLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            LockScreenTripView(context: context)
                .environment(\.layoutDirection, context.attributes.rightToLeft ? .rightToLeft : .leftToRight)
                .activityBackgroundTint(Color(red: 0.05, green: 0.19, blue: 0.18))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(TripActivityAttributes.tripURL)
        } dynamicIsland: { context in
            let tint = Color(hex: context.state.colorHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.arrived ? "checkmark.circle.fill" : "tram.fill").font(.title2).foregroundStyle(tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.remaining).font(.yekan(12, .medium, .caption))
                        if let arrival = context.state.arrival, !context.isStale { Text(arrival).font(.yekan(11, .regular, .caption2)) }
                    }.foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.current).font(.yekan(17, .bold, .headline)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    TripActivityDetails(context: context, compact: true)
                        .environment(\.layoutDirection, context.attributes.rightToLeft ? .rightToLeft : .leftToRight)
                }
            } compactLeading: {
                Image(systemName: "tram.fill").foregroundStyle(tint)
            } compactTrailing: {
                Text(context.state.remaining).font(.yekan(11, .medium, .caption2)).lineLimit(1).frame(maxWidth: 70)
            } minimal: {
                Image(systemName: context.state.arrived ? "checkmark" : "tram.fill").foregroundStyle(tint)
            }
            .keylineTint(tint)
            .widgetURL(TripActivityAttributes.tripURL)
        }
    }
}

private struct LockScreenTripView: View {
    let context: ActivityViewContext<TripActivityAttributes>
    var body: some View {
        // iOS clips a Live Activity at 160 points; this spacing keeps the busiest state inside it.
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "tram.fill").foregroundStyle(Color(hex: context.state.colorHex))
                Text(context.attributes.title).font(.yekan(12, .medium, .caption)).lineLimit(1)
                Spacer()
                Text(context.state.remaining).font(.yekan(12, .medium, .caption))
            }.foregroundStyle(.white.opacity(0.85))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(context.attributes.currentLabel)
                    Spacer()
                    if let arrival = context.state.arrival, !context.isStale { Text(arrival) }
                }.font(.yekan(11, .regular, .caption2)).foregroundStyle(.white.opacity(0.7))
                Text(context.state.current).font(.yekan(22, .bold, .title2)).foregroundStyle(.white).lineLimit(1)
            }
            TripActivityDetails(context: context, compact: false)
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }
}

private struct TripActivityDetails: View {
    let context: ActivityViewContext<TripActivityAttributes>
    let compact: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: context.state.progress).tint(Color(hex: context.state.colorHex))
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    if let hint = context.state.hint {
                        Label(hint, systemImage: context.state.hintIcon ?? "arrow.triangle.swap")
                            .font(.yekan(12, .medium, .caption)).foregroundStyle(context.state.arrived ? .green : .orange)
                    }
                    if let next = context.state.next {
                        Text(context.attributes.nextLabel + " " + next).font(.yekan(15, .regular, .subheadline)).foregroundStyle(compact ? .primary : Color.white).lineLimit(1)
                    }
                }
                Spacer()
                if !context.state.arrived {
                    Button(intent: AdvanceTripIntent()) {
                        Label(context.state.buttonLabel ?? context.attributes.buttonLabel, systemImage: "checkmark").font(.yekan(12, .bold, .caption))
                    }.buttonStyle(.borderedProminent).tint(Color(hex: context.state.colorHex))
                        .foregroundStyle(Color.isLight(hex: context.state.colorHex) ? .black : .white)
                }
            }
        }
    }
}

private extension Font {
    /// Yekan Bakh is bundled in the extension and listed in its UIAppFonts.
    static func yekan(_ size: CGFloat, _ weight: Font.Weight, _ style: Font.TextStyle) -> Font {
        .custom(weight == .bold ? "YekanBakh-Bold" : weight == .medium ? "YekanBakh-Medium" : "YekanBakh-Regular", size: size, relativeTo: style)
    }
}

private extension Color {
    /// A line's color, lightened until it stands out: the Live Activity and Dynamic Island are always dark (as `Color(lineHex:)` in the app).
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x247566
        var rgb = [16, 8, 0].map { Double((value >> UInt64($0)) & 0xFF) / 255 }
        func luminance() -> Double { zip(rgb, [0.2126, 0.7152, 0.0722]).reduce(0) { $0 + pow($1.0, 2.2) * $1.1 } }
        while luminance() < 0.16 { rgb = rgb.map { $0 + (1 - $0) * 0.05 } }
        self.init(red: rgb[0], green: rgb[1], blue: rgb[2])
    }
    /// Yellow, light blue and pink lines need dark text on them.
    static func isLight(hex: String) -> Bool {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x247566
        return 0.299 * Double((value >> 16) & 0xFF) + 0.587 * Double((value >> 8) & 0xFF) + 0.114 * Double(value & 0xFF) > 140
    }
}
