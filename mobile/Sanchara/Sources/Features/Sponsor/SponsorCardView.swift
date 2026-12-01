import SwiftUI

/// The sponsor that keeps Astrya free, as the server describes it: a product
/// card where they deliver, a thank-you line elsewhere, and now and then one
/// question in its place. The words arrive already in the reader's language,
/// so the card can change without an update. Mirrors components/SponsorCard.tsx.
struct SponsorPayload: Decodable, Equatable {
    struct Card: Decodable, Equatable {
        let kind: String
        let url: String?
        let clicked: Bool?
        let product: Product?
    }

    struct Product: Decodable, Equatable {
        let id: String
        let image: String
        let swatch: String
    }

    struct Words: Decodable, Equatable {
        let label: String
        let title: String
        let hide: String
        let hidden: String
        let why: String
        let whyText: String
        var more: String?
        var day: String?
        var product: String?
        var offer: String?
        var price: String?
        var note: String?
        var shop: String?
        var useful: String?
        var fine: String?
        var annoying: String?
        var thanks: String?
        var quiet: String?
    }

    let card: Card?
    let text: Words?
}

enum SponsorAPI {
    static func load(_ placement: String) async -> SponsorPayload? {
        guard var req = try? await SancharaAPI.request("api/sponsor", method: "GET") else { return nil }
        req.url = req.url.flatMap { URL(string: $0.absoluteString + "?placement=\(placement)") }
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              (try? SancharaAPI.check(response, data)) != nil else { return nil }
        return try? JSONDecoder().decode(SponsorPayload.self, from: data)
    }

    static func send(_ path: String, _ body: [String: Any], placement: String) async {
        guard var req = try? await SancharaAPI.request(path, method: "POST") else { return }
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body.merging(["placement": placement]) { a, _ in a })
        _ = try? await URLSession.shared.data(for: req)
    }
}

struct SponsorCardView: View {
    /// Which screen it is on, for the counts: today_ios, ask_ios, kundli_ios.
    var placement = "today_ios"
    @State private var payload: SponsorPayload?
    @State private var done: String?
    @State private var showWhy = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        // A real container, not Group: on an empty Group the .task below is
        // attached to nothing and never runs, so the card never loads.
        VStack(alignment: .leading, spacing: 0) {
            if let done {
                Text(done)
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
            } else if let card = payload?.card, let text = payload?.text {
                switch card.kind {
                case "product": product(card, text)
                case "ask": ask(text)
                case "credit": credit(card, text)
                default: EmptyView()
                }
            }
        }
        .task { payload = await SponsorAPI.load(placement) }
    }

    private func tag(_ text: SponsorPayload.Words) -> some View {
        Text(text.label.uppercased())
            .font(.scaled(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
            .accessibilityLabel(text.label)
    }

    /// The picture down one side, then who, what, one line worth knowing and one
    /// button. Hide and Why wait behind the dots. The whole box is rounded: the
    /// picture is cut to the card's corners.
    private func product(_ card: SponsorPayload.Card, _ text: SponsorPayload.Words) -> some View {
        HStack(alignment: .top, spacing: 0) {
            AsyncImage(url: card.product.flatMap { URL(string: $0.image) }) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Color.clear
            }
            .padding(8)
            .frame(width: 92)
            .frame(maxHeight: .infinity)
            .background(Color(red: 0.965, green: 0.945, blue: 0.91))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    tag(text)
                    Text(text.title).font(.brutBody(11)).foregroundStyle(Theme.muted).lineLimit(1)
                    Spacer(minLength: 0)
                    Menu {
                        Button(text.hide) {
                            done = text.hidden
                            Task { await SponsorAPI.send("api/sponsor/feedback", ["hide": true], placement: placement) }
                        }
                        Button(text.why) { showWhy = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 44, height: 28)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(text.more ?? text.why)
                }
                // Side by side when it fits; stacked for long words or large type.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 10) {
                        lines(text)
                        Spacer(minLength: 0)
                        shop(card, text)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        lines(text)
                        shop(card, text, oneLine: false)
                    }
                }
                .padding(.trailing, 12)
                if showWhy { Text(text.whyText).font(.brutBody(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true).padding(.trailing, 12) }
            }
            .padding(.leading, 12)
            .padding(.vertical, 10)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .brutCard()
        // The card keeps one shape: smaller text settings shrink it, larger ones
        // stop at the standard size, where the button still sits on one line.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func lines(_ text: SponsorPayload.Words) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let day = text.day { Text(day).font(.brutBody(15)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true) }
            if let price = text.price {
                // The price, with the offer after it in brackets as a quieter note.
                (Text(price).foregroundStyle(Theme.fg) + Text(text.note.map { " (\($0))" } ?? "").foregroundStyle(Theme.muted))
                    .font(.brutBody(13))
                    .fixedSize(horizontal: false, vertical: true)
            } else if let line = text.product {
                Text(line).font(.brutBody(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            // Only an older server still sends this third line.
            if let offer = text.offer { Text(offer).font(.brutBody(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    @ViewBuilder
    private func shop(_ card: SponsorPayload.Card, _ text: SponsorPayload.Words, oneLine: Bool = true) -> some View {
        if let shop = text.shop, let url = card.url.flatMap(URL.init(string:)) {
            Button {
                Task { await SponsorAPI.send("api/sponsor/click", ["product": card.product?.id ?? ""], placement: placement) }
                openURL(url)
            } label: {
                // Room above and below when long words wrap onto a second line.
                Text(shop).multilineTextAlignment(.leading).padding(.vertical, oneLine ? 0 : 8)
            }
            .buttonStyle(BrutButtonStyle(kind: .primary, fullWidth: false))
            .fixedSize(horizontal: oneLine, vertical: true)
            .frame(minHeight: 44)
            .accessibilityHint(text.label)
        }
    }

    private func ask(_ text: SponsorPayload.Words) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            tag(text)
            Text(text.title).font(.brutBody(15)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach([("useful", text.useful), ("fine", text.fine), ("annoying", text.annoying)], id: \.0) { rating, label in
                    if let label {
                        BrutChip(text: label, active: false) {
                            done = rating == "annoying" ? text.quiet : text.thanks
                            Task { await SponsorAPI.send("api/sponsor/feedback", ["rating": rating], placement: placement) }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutCard()
    }

    private func credit(_ card: SponsorPayload.Card, _ text: SponsorPayload.Words) -> some View {
        HStack(spacing: 8) {
            tag(text)
            Button(text.title) {
                Task { await SponsorAPI.send("api/sponsor/click", ["product": "site"], placement: placement) }
                if let url = card.url.flatMap(URL.init(string:)) { openURL(url) }
            }
            .font(.brutBody(13))
            .foregroundStyle(Theme.muted)
            .underline()
        }
        .frame(minHeight: 44)
    }
}
