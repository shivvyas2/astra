import SwiftUI

/// The fourteen divisional charts, each with its number, its name and what it
/// is read for. Picking one opens it on the chart screen, which then steps
/// through the rest in this order.
struct DivisionalListScreen: View {
    let chart: NatalChart
    let store: ChartSetStore
    let script: NameScript
    var onAddBirthTime: () -> Void = {}
    /// Pops back to the Charts tab.
    var onClose: () -> Void = {}

    @State private var opened: String?

    /// The charts listed, in order: every divisional chart not withheld.
    static func codes() -> [String] {
        ChartCatalogue.divisional.filter { !ChartCatalogue.withheld.contains(.varga($0)) }
    }

    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)
            ScrollView { page }
        }
        .clearsTabBar()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .navigationDestination(item: $opened) { code in
            ChartScreen(id: .varga(code), chart: chart, store: store, script: script,
                        onAddBirthTime: onAddBirthTime, onClose: onClose)
        }
    }

    /// Everything under the bar. Not private, so a snapshot can render it
    /// without the scroll view around it.
    var page: some View {
        VStack(alignment: .leading, spacing: 24) {
            ScreenHeader(
                eyebrow: L10n.string("Explore more"),
                title: L10n.string("Divisional charts"),
                blurb: L10n.string("Each one cuts every sign into parts and is read for one part of life."),
                titleSize: 32
            )
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Self.codes(), id: \.self) { code in
                    BrutDivider()
                    row(code)
                }
                BrutDivider()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .readableColumn(480)
    }

    private func row(_ code: String) -> some View {
        let entry = ChartCatalogue.entry(.varga(code))
        // Built here, so it is spoken as written and never looked up as a key.
        let spoken = "\(code), \(entry.title). \(entry.about)"
        return Button { opened = code } label: {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(code)
                    .font(.brutMono(13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minWidth: 36, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title)
                        .font(.scaled(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                    Text(entry.about)
                        .font(.brutBody(13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.right")
                    .font(.scaled(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
    }
}
