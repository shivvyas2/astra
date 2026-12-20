import SwiftUI

/// Every chart beyond the three on the switch, as one short list under the
/// chart. A row opens its chart's screen inside the tab's navigation stack;
/// a row that cannot open yet says why in its own place, and never looks
/// locked: nothing in this app is gated.
struct ExploreMoreSection: View {
    let chart: NatalChart
    let store: ChartSetStore
    let script: NameScript
    var onAddBirthTime: () -> Void

    @Environment(\.navigator) private var navigator
    @State private var opened: ChartCatalogue.ExploreRow?

    /// What a row says in place of its arrow.
    enum RowStatus: Equatable { case open, needsBirthTime, loading, needsConnection }

    /// The rows to list, in catalogue order, without a withheld chart, and
    /// without "Divisional charts" when every one of them is withheld.
    static func rows() -> [ChartCatalogue.ExploreRow] {
        ChartCatalogue.explore.filter { row in
            switch row {
            case .divisional: !DivisionalListScreen.codes().isEmpty
            case .chart(let id): !ChartCatalogue.withheld.contains(id)
            }
        }
    }

    /// A row's state. Without a set, a fetch on its way is quiet; only a
    /// fetch that failed asks for a connection.
    static func status(_ row: ChartCatalogue.ExploreRow, timeKnown: Bool, hasSet: Bool,
                       state: ChartSetStore.State) -> RowStatus {
        switch ChartCatalogue.availability(id(row), timeKnown: timeKnown, hasSet: hasSet) {
        case .open, .withheld: .open
        case .needsBirthTime: .needsBirthTime
        case .needsConnection: state == .offline ? .needsConnection : .loading
        }
    }

    /// The chart a row stands for. "Divisional charts" stands for its first
    /// listed chart: all fourteen need the same birth time and the same set.
    private static func id(_ row: ChartCatalogue.ExploreRow) -> ChartID {
        switch row {
        case .divisional: .varga(DivisionalListScreen.codes().first ?? "D2")
        case .chart(let id): id
        }
    }

    private var set: ChartSet? { store.set(for: chart) }

    var body: some View {
        let set = set
        let timeKnown = MainChart.timeKnown(chart: chart, set: set)
        VStack(alignment: .leading, spacing: 0) {
            Text("Explore more").eyebrow()
                .padding(.bottom, 8)
            ForEach(Self.rows(), id: \.self) { row in
                BrutDivider()
                self.row(row, status: Self.status(row, timeKnown: timeKnown, hasSet: set != nil, state: store.state))
            }
            BrutDivider()
        }
        .navigationDestination(item: $opened) { row in
            switch row {
            case .divisional:
                DivisionalListScreen(chart: chart, store: store, script: script)
            case .chart(let id):
                ChartScreen(id: id, chart: chart, store: store, script: script)
            }
        }
    }

    private func title(_ row: ChartCatalogue.ExploreRow) -> (title: String, traditional: String) {
        switch row {
        case .divisional:
            (L10n.string("Divisional charts"), L10n.string("D2 to D60"))
        case .chart(let id):
            (ChartCatalogue.entry(id).title, ChartCatalogue.entry(id).traditional)
        }
    }

    @ViewBuilder
    private func row(_ row: ChartCatalogue.ExploreRow, status: RowStatus) -> some View {
        let words = title(row)
        switch status {
        case .open:
            Button { open(row) } label: {
                line(words) {
                    Image(systemName: "arrow.right")
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(DipButtonStyle())
            .accessibilityLabel("\(words.title), \(words.traditional)")
        case .needsBirthTime:
            line(words) {
                VStack(alignment: .trailing, spacing: 0) {
                    reason(L10n.string("Needs your birth time"))
                    Button(L10n.string("Add birth time"), action: onAddBirthTime)
                        .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
                        .accessibilityHint(L10n.string("Opens your birth details with the time picker"))
                }
            }
        case .loading:
            line(words) {
                ProgressView()
                    .tint(Theme.muted)
                    .accessibilityLabel(L10n.string("Loading your chart"))
            }
        case .needsConnection:
            // Tapping tries again, as the tab does when it is shown.
            Button { Task { await store.load(for: chart) } } label: {
                line(words) { reason(L10n.string("Needs a connection the first time")) }
            }
            .buttonStyle(DipButtonStyle())
            .accessibilityHint(L10n.string("Tries to load it again"))
        }
    }

    private func open(_ row: ChartCatalogue.ExploreRow) {
        if row == .chart(.dasha) {
            navigator.open(.life)
        } else {
            opened = row
        }
    }

    /// The title and the traditional name, with `trailing` at the end.
    private func line<Trailing: View>(_ words: (title: String, traditional: String),
                                      @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(words.title)
                    .font(.scaled(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                Text(words.traditional)
                    .font(.brutMono(11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func reason(_ text: String) -> some View {
        Text(text)
            .font(.brutBody(13))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
    }
}
