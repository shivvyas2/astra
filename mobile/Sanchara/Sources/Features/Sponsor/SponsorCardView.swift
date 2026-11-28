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
        var day: String?
        var product: String?
        var offer: String?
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

    private func product(_ card: SponsorPayload.Card, _ text: SponsorPayload.Words) -> some View {
        HStack(alignment: .top, spacing: 0) {
            AsyncImage(url: card.product.flatMap { URL(string: $0.image) }) { image in
                image.resizable().scaledToFit().shadow(color: .black.opacity(0.25), radius: 8, y: 8)
            } placeholder: {
                Color.clear
            }
            .padding(10)
            .frame(width: 112)
            .frame(maxHeight: .infinity)
            .background(Color(red: 0.965, green: 0.945, blue: 0.91))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    tag(text)
                    Text(text.title).font(.brutBody(11)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                if let day = text.day { Text(day).font(.brutBody(15)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true) }
                if let line = text.product { Text(line).font(.brutBody(13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                if let offer = text.offer { Text(offer).font(.brutBody(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                if let shop = text.shop, let url = card.url.flatMap(URL.init(string:)) {
                    Button(shop) {
                        Task { await SponsorAPI.send("api/sponsor/click", ["product": card.product?.id ?? ""], placement: placement) }
                        openURL(url)
                    }
                    .buttonStyle(BrutButtonStyle(kind: .primary))
                    .frame(minHeight: 44)
                    .accessibilityHint(text.label)
                }
                HStack(spacing: 16) {
                    Button(text.hide) {
                        done = text.hidden
                        Task { await SponsorAPI.send("api/sponsor/feedback", ["hide": true], placement: placement) }
                    }
                    Button(text.why) { showWhy.toggle() }
                }
                .font(.brutBody(12))
                .foregroundStyle(Theme.muted)
                .frame(minHeight: 44)
                if showWhy { Text(text.whyText).font(.brutBody(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(14)
        }
        .brutCard()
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
