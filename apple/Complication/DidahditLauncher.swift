import SwiftUI
import WidgetKit

@main
struct DidahditLauncher: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DidahditLauncher", provider: LauncherProvider()) { _ in
            LauncherView()
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Didahdit")
        .description("Open Didahdit Morse practice.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct LauncherProvider: TimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
    }

    func placeholder(in context: Context) -> Entry { Entry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct LauncherView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                Text("·−· Didahdit")
            case .accessoryRectangular:
                HStack(spacing: 6) {
                    mark.frame(width: 28)
                    Text("Didahdit").font(.headline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryCorner:
                mark
                    .padding(4)
                    .widgetLabel("Didahdit")
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    mark.padding(7)
                }
            }
        }
        .accessibilityLabel("Open Didahdit")
    }

    private var mark: some View {
        // The middle row of the Didahdit icon, legible in tinted watch faces.
        GeometryReader { geometry in
            let unit = min(geometry.size.width / 7, geometry.size.height / 2)
            HStack(spacing: unit) {
                Circle().frame(width: unit, height: unit)
                Capsule().frame(width: unit * 3, height: unit)
                Circle().frame(width: unit, height: unit)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
