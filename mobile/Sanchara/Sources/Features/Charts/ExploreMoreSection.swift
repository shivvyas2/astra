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
    /// Pushes a row's screen. The tab keeps what is pushed, so it survives
    /// this section moving column when the iPad's layout changes.
    var onOpen: (ChartCatalogue.ExploreRow) -> Void = { _ in }

    @Environment(\.navigator) private var navigator
    /// The reason column: 150 points at the default text size.
    @ScaledMetric(relativeTo: .footnote) private var reasonColumn: CGFloat = 150
    @State private var rowWidth: CGFloat = 0
    private var reasonWidth: CGFloat { rowWidth > 0 ? min(reasonColumn, rowWidth / 2) : reasonColumn }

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

    /// A row's state. `state` is `ChartSetStore.state(for:)`: nothing tried
    /// yet or a fetch running is quiet; only a fetch that failed asks for a
    /// connection. `ChartScreen.content` uses the same rule.
    static func status(_ row: ChartCatalogue.ExploreRow, timeKnown: Bool, hasSet: Bool,
                       state: ChartSetStore.State) -> RowStatus {
        switch ChartCatalogue.availability(id(row), timeKnown: timeKnown, hasSet: hasSet) {
        case .open, .withheld: .open
        case .needsBirthTime: .needsBirthTime
        case .needsConnection: state == .offline ? .needsConnection : .loading
        }
    }

    /// The line under a row's title: the classical name, unless it is the
    /// chart's name already (Bhava Chalit). Compared by key, so the answer is
    /// the same in every language.
    static func subtitle(_ row: ChartCatalogue.ExploreRow) -> String? {
        switch row {
        case .divisional: L10n.string("D2 to D60")
        case .chart(let id): ChartScreen.eyebrow(id)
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

    var body: some View {
        let set = store.set(for: chart)
        let state = store.state(for: chart)
        let timeKnown = MainChart.timeKnown(chart: chart, set: set)
        let rows = Self.rows().map { ($0, Self.status($0, timeKnown: timeKnown, hasSet: set != nil, state: state)) }
        VStack(alignment: .leading, spacing: 0) {
            Text("Explore more").eyebrow()
                .padding(.bottom, 8)
            if rows.contains(where: { $0.1 == .needsBirthTime }) {
                // One way to the fix, however many rows need it.
                Button(L10n.string("Add birth time"), action: onAddBirthTime)
                    .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
                    .accessibilityHint(L10n.string("Opens your birth details with the time picker"))
                    .padding(.bottom, 4)
            }
            ForEach(rows, id: \.0) { row, status in
                BrutDivider()
                self.row(row, status: status)
            }
            BrutDivider()
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { rowWidth = $0 }
        // Nothing tried yet for this chart: try. Keyed by the chart alone,
        // which a load cannot change, and the load runs outside this view's
        // task, so nothing here ever cancels a fetch other views wait on.
        .task(id: KundliReveal.key(for: chart)) {
            if ChartLoad.shouldStart(needsSet: MainChart.needsSet(chart: chart),
                                     timeKnown: MainChart.timeKnown(chart: chart, set: store.set(for: chart)),
                                     state: store.state(for: chart)) {
                Task { await store.load(for: chart) }
            }
        }
    }

    @ViewBuilder
    private func row(_ row: ChartCatalogue.ExploreRow, status: RowStatus) -> some View {
        let title = row == .divisional ? L10n.string("Divisional charts") : ChartCatalogue.entry(Self.id(row)).title
        let subtitle = Self.subtitle(row)
        let name = [title, subtitle].compactMap { $0 }.joined(separator: ", ")
        switch status {
        case .open:
            Button { open(row) } label: {
                line(title, subtitle) {
                    Image(systemName: "arrow.right")
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(DipButtonStyle())
            .accessibilityLabel(name)
        case .needsBirthTime:
            line(title, subtitle) { reason(L10n.string("Needs your birth time")) }
                .accessibilityElement(children: .combine)
        case .loading:
            line(title, subtitle) {
                ProgressView()
                    .tint(Theme.muted)
                    .accessibilityLabel(L10n.string("Loading your chart"))
            }
            .accessibilityElement(children: .combine)
        case .needsConnection:
            // Tapping tries again, as the tab does when it is shown.
            Button { Task { await store.load(for: chart) } } label: {
                line(title, subtitle) { reason(L10n.string("Needs a connection the first time")) }
            }
            .buttonStyle(DipButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint(L10n.string("Try again"))
        }
    }

    private func open(_ row: ChartCatalogue.ExploreRow) {
        if row == .chart(.dasha) {
            navigator.open(.life)
        } else {
            onOpen(row)
        }
    }

    /// The title and the classical name, with `trailing` at the end.
    private func line<Trailing: View>(_ title: String, _ subtitle: String?,
                                      @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.scaled(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.brutMono(11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// The reason a row cannot open, in a column of one width, so every
    /// reason sits and wraps the same way down the list. The width grows
    /// with the text size, up to half the row.
    private func reason(_ text: String) -> some View {
        Text(text)
            .font(.brutBody(13))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: reasonWidth, alignment: .trailing)
    }
}
