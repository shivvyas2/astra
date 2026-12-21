import Foundation

/// Calls the Astrya API on Vercel, which holds everything that cannot ship in a
/// client binary: the Anthropic key, the Swiss Ephemeris, and PDF generation.
enum SancharaAPI {

    enum APIError: LocalizedError {
        case unauthorized
        case badURL
        case server(String)
        /// The server turned down what was sent (400 or 422): sending it
        /// again would be turned down again.
        case refused(String)
        /// The server failed (5xx): nothing the person typed was refused.
        case unavailable

        var errorDescription: String? {
            switch self {
            case .unauthorized: L10n.string("Your session expired. Please sign in again.")
            case .badURL: L10n.string("That request could not be built.")
            case .server(let message), .refused(let message): message
            case .unavailable: L10n.string("Something went wrong.")
            }
        }
    }

    static func request(_ path: String, method: String) async throws -> URLRequest {
        var req = URLRequest(url: AppConfig.apiBaseURL.appendingPathComponent(path))
        req.httpMethod = method
        guard let token = await Supa.accessToken() else { throw APIError.unauthorized }
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return req
    }

    /// Saves birth details and computes the chart. Mirrors `POST /api/profile`.
    static func saveProfile(_ profile: BirthProfileInput) async throws {
        var req = try await request("api/profile", method: "POST")
        let boundary = "sanchara-\(UUID().uuidString)"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = profile.multipartBody(boundary: boundary)

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, let error = saveError(status: http.statusCode, body: data) { throw error }
    }

    /// What a save's status means. Only 400 and 422 say the details
    /// themselves were refused; anything else in the 4xx range (a 403, a
    /// 404, a 429 and the like) can pass, and is an ordinary server error.
    static func saveError(status: Int, body: Data) -> Error? {
        let message = String(data: body, encoding: .utf8) ?? L10n.string("Something went wrong.")
        switch status {
        case 200..<300: return nil
        case 401: return APIError.unauthorized
        case 500..<600: return APIError.unavailable
        case 400, 422: return APIError.refused(message)
        default: return APIError.server(message)
        }
    }

    /// Downloads the kundli PDF. Mirrors `GET /api/kundli`.
    static func kundliPDF() async throws -> Data {
        let req = try await request("api/kundli", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return data
    }

    /// Permanently deletes the account. Required by App Store guideline 5.1.1(v).
    static func deleteAccount() async throws {
        let req = try await request("api/account", method: "DELETE")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
    }

    /// Birthplace search. Mirrors `GET /api/geocode`, which pairs the geocoder
    /// with `tz-lookup` so the timezone the ephemeris needs comes back with the
    /// coordinates. The route is public, so this call carries no token.
    static func geocode(_ query: String) async throws -> [GeoResult] {
        guard var components = URLComponents(
            url: AppConfig.apiBaseURL.appendingPathComponent("api/geocode"),
            resolvingAgainstBaseURL: false
        ) else { throw APIError.badURL }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components.url else { throw APIError.badURL }
        let (data, response) = try await URLSession.shared.data(from: url)
        try check(response, data)
        return try JSONDecoder().decode([GeoResult].self, from: data)
    }

    /// The dasha life map with the user's pinned moments. Mirrors `GET /api/timeline`.
    static func timeline() async throws -> TimelinePayload {
        let req = try await request("api/timeline", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(TimelinePayload.self, from: data)
    }

    /// Key dates: the timing engine's year ahead. Mirrors `GET /api/timing`.
    static func timing() async throws -> TimingPayload {
        let req = try await request("api/timing", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(TimingPayload.self, from: data)
    }

    /// Two dates for one decision. Mirrors `GET /api/timing/compare`.
    static func compareDates(_ a: String, _ b: String, topic: String?) async throws -> DateComparison {
        guard var components = URLComponents(
            url: AppConfig.apiBaseURL.appendingPathComponent("api/timing/compare"),
            resolvingAgainstBaseURL: false
        ) else { throw APIError.badURL }
        components.queryItems = [URLQueryItem(name: "a", value: a), URLQueryItem(name: "b", value: b)]
            + (topic.map { [URLQueryItem(name: "topic", value: $0)] } ?? [])
        guard let url = components.url else { throw APIError.badURL }
        var req = try await request("api/timing/compare", method: "GET")
        req.url = url
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(DateComparison.self, from: data)
    }

    /// Mood check-ins and their patterns. Mirrors `GET /api/mood`.
    static func mood() async throws -> MoodPayload {
        let req = try await request("api/mood", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(MoodPayload.self, from: data)
    }

    /// Records today's mood, 1 to 5. Mirrors `POST /api/mood`.
    static func saveMood(day: String, mood: Int) async throws {
        var req = try await request("api/mood", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["day": day, "mood": mood])
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
    }

    /// Asks the server to write the plain-language meaning of every period.
    /// Mirrors `POST /api/timeline/explain`, which answers with the same shape
    /// as the GET once the meanings are in place.
    static func explainTimeline() async throws -> TimelinePayload {
        var req = try await request("api/timeline/explain", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // One model call covers all twelve periods; give it room.
        req.timeoutInterval = 120
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(TimelinePayload.self, from: data)
    }

    /// Proposes moments from the user's own chat history. Mirrors
    /// `POST /api/timeline/scan`. Nothing is saved until the user confirms.
    static func scanLifeEvents() async throws -> [CandidateEvent] {
        var req = try await request("api/timeline/scan", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Reading a whole transcript takes longer than a chat turn.
        req.timeoutInterval = 120
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        struct Payload: Decodable { let candidates: [CandidateEvent] }
        return try JSONDecoder().decode(Payload.self, from: data).candidates
    }

    /// Pins moments onto the timeline. Mirrors `POST /api/life-events`, which
    /// takes a batch so confirming a page of candidates is one call.
    static func addLifeEvents(_ events: [NewLifeEvent]) async throws {
        var req = try await request("api/life-events", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["events": events])
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
    }

    /// Unpins a moment. Mirrors `DELETE /api/life-events`.
    static func deleteLifeEvent(id: String) async throws {
        var req = try await request("api/life-events", method: "DELETE")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["id": id])
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
    }

    /// Registers this device for dosha alerts. Mirrors `POST /api/devices`.
    /// `timezone` is the phone's current zone, so the morning and night
    /// readings follow the clock the person lives on, not their birthplace.
    static func registerDevice(
        token: String,
        environment: String,
        timezone: String = TimeZone.current.identifier
    ) async throws {
        var req = try await request("api/devices", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["token": token, "environment": environment, "timezone": timezone])
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
    }

    /// Stops alerts to this device — used on sign-out.
    static func unregisterDevice(token: String) async throws {
        var req = try await request("api/devices", method: "DELETE")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["token": token])
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
    }

    // MARK: - Chat

    /// One piece of a streaming reading.
    enum ChatEvent {
        /// The conversation this turn belongs to, from the `x-conversation-id`
        /// header. Arrives before any text, and is the id to send back on the
        /// next turn so the server keeps appending to the same conversation.
        case conversationId(String)
        case text(String)
        /// Someone's birth details to confirm, after the text.
        case card(MatchCard)
        /// The reply broke off; the question is saved and can be asked again.
        case failed
    }

    /// Streams a reading from `POST /api/chat`.
    ///
    /// The route answers with plain UTF-8 text chunks rather than SSE. They are
    /// read as the network delivers them — a few dozen bytes to a few hundred
    /// at a time — through a `URLSession` delegate, rather than one byte at a
    /// time through `URLSession.bytes`, which cost an `await` per byte and
    /// re-decoded the buffer on each. A chunk boundary can still split a
    /// multi-byte character, so the decoder holds back an incomplete tail
    /// until the rest arrives.
    ///
    /// `memory: "on-device"` tells the server this phone will work out the
    /// turn's memory itself (`OnDeviceMemory`) and post it to
    /// `/api/memory/ingest`, so the server skips its paid Haiku pass.
    static func chatStream(
        conversationId: String?,
        mode: ChatMode,
        message: String,
        deep: Bool,
        memory: String? = nil,
        personId: String? = nil
    ) -> AsyncThrowingStream<ChatEvent, Error> {
        AsyncThrowingStream { continuation in
            let work = Task {
                do {
                    var req = try await request("api/chat", method: "POST")
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    req.httpBody = try JSONEncoder().encode(
                        ChatRequest(
                            conversationId: conversationId,
                            tradition: mode.rawValue,
                            message: message,
                            deep: deep,
                            memory: memory,
                            personId: personId,
                            cards: true
                        )
                    )
                    // Readings can think for a while before the first byte.
                    req.timeoutInterval = 120

                    let (http, chunks) = try await ChunkedResponse.open(req)
                    guard (200..<300).contains(http.statusCode) else {
                        if http.statusCode == 401 { throw APIError.unauthorized }
                        var body = Data()
                        for try await chunk in chunks { body.append(chunk) }
                        let message = String(data: body, encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        throw APIError.server(message?.isEmpty == false ? message! : L10n.string("Something went wrong."))
                    }

                    if let id = http.value(forHTTPHeaderField: "x-conversation-id") {
                        continuation.yield(.conversationId(id))
                    }

                    var decoder = IncrementalUTF8()
                    var splitter = CardSplitter()
                    for try await chunk in chunks {
                        if let decoded = decoder.decode(chunk), let text = splitter.text(from: decoded), !text.isEmpty {
                            continuation.yield(.text(text))
                        }
                    }
                    if let decoded = decoder.flush(), let tail = splitter.text(from: decoded), !tail.isEmpty {
                        continuation.yield(.text(tail))
                    }
                    if splitter.failed {
                        continuation.yield(.failed)
                    } else if let card = splitter.card() {
                        continuation.yield(.card(card))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private struct ChatRequest: Encodable {
        let conversationId: String?
        let tradition: String
        let message: String
        let deep: Bool
        /// Omitted from the JSON when nil.
        let memory: String?
        /// The saved person this becomes a match reading about. Omitted when nil.
        let personId: String?
        /// This app draws the confirm card (`MatchCardView`).
        let cards: Bool
    }

    static func check(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        switch http.statusCode {
        case 200..<300: return
        case 401: throw APIError.unauthorized
        default:
            let message = String(data: data, encoding: .utf8) ?? L10n.string("Something went wrong.")
            throw APIError.server(message)
        }
    }
}

// MARK: - Chunked responses

/// A response whose body arrives as a stream of `Data` chunks.
///
/// `open` returns once the headers are in, so the status and the
/// conversation id can be read before the first byte of the body. Each
/// delegate callback becomes one element of the stream; cancelling the
/// consuming task cancels the request.
enum ChunkedResponse {
    static func open(_ request: URLRequest) async throws -> (HTTPURLResponse, AsyncThrowingStream<Data, Error>) {
        let delegate = Delegate()
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        delegate.session = session
        let task = session.dataTask(with: request)
        delegate.task = task

        let chunks = AsyncThrowingStream<Data, Error> { continuation in
            delegate.continuation = continuation
            continuation.onTermination = { _ in
                task.cancel()
                session.finishTasksAndInvalidate()
            }
        }

        let response: HTTPURLResponse = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (headers: CheckedContinuation<HTTPURLResponse, Error>) in
                delegate.headers = headers
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }

        return (response, chunks)
    }

    /// Bridges the delegate callbacks to the two continuations. All state is
    /// guarded by a lock because the callbacks arrive on the session's queue.
    private final class Delegate: NSObject, URLSessionDataDelegate {
        var session: URLSession?
        var task: URLSessionDataTask?

        private let lock = NSLock()
        private var _headers: CheckedContinuation<HTTPURLResponse, Error>?
        private var _continuation: AsyncThrowingStream<Data, Error>.Continuation?
        private var finished = false

        var headers: CheckedContinuation<HTTPURLResponse, Error>? {
            get { lock.withLock { _headers } }
            set { lock.withLock { _headers = newValue } }
        }

        var continuation: AsyncThrowingStream<Data, Error>.Continuation? {
            get { lock.withLock { _continuation } }
            set { lock.withLock { _continuation = newValue } }
        }

        func urlSession(
            _ session: URLSession,
            dataTask: URLSessionDataTask,
            didReceive response: URLResponse,
            completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
        ) {
            let pending = lock.withLock { () -> CheckedContinuation<HTTPURLResponse, Error>? in
                defer { _headers = nil }
                return _headers
            }
            if let http = response as? HTTPURLResponse {
                pending?.resume(returning: http)
                completionHandler(.allow)
            } else {
                pending?.resume(throwing: SancharaAPI.APIError.server(L10n.string("The stars are unreachable right now.")))
                completionHandler(.cancel)
            }
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            continuation?.yield(data)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            let (pending, stream) = lock.withLock { () -> (CheckedContinuation<HTTPURLResponse, Error>?, AsyncThrowingStream<Data, Error>.Continuation?) in
                guard !finished else { return (nil, nil) }
                finished = true
                defer { _headers = nil; _continuation = nil }
                return (_headers, _continuation)
            }
            if let error {
                // A failure before the headers arrived fails the open; after,
                // it fails the stream.
                if let pending {
                    pending.resume(throwing: error)
                } else {
                    stream?.finish(throwing: (error as NSError).code == NSURLErrorCancelled ? CancellationError() : error)
                }
            } else {
                pending?.resume(throwing: SancharaAPI.APIError.server(L10n.string("The reading ended before it began.")))
                stream?.finish()
            }
            session.finishTasksAndInvalidate()
        }
    }
}

/// Decodes UTF-8 that arrives in arbitrary pieces, holding back an incomplete
/// multi-byte sequence at the end of a piece until the next one completes it.
struct IncrementalUTF8 {
    private var buffer = Data()

    /// The text that is complete so far, or nil if nothing decodes yet.
    mutating func decode(_ data: Data) -> String? {
        buffer.append(data)
        // A UTF-8 scalar is at most four bytes, so at most three can be
        // dangling. Try the whole buffer, then progressively shorter prefixes.
        for cut in 0...min(3, buffer.count) {
            let end = buffer.count - cut
            if end == 0 { return nil }
            if let text = String(data: buffer.prefix(end), encoding: .utf8) {
                buffer.removeFirst(end)
                return text
            }
        }
        return nil
    }

    /// Whatever is left, decoded leniently (an invalid tail becomes U+FFFD
    /// rather than being lost).
    mutating func flush() -> String? {
        defer { buffer.removeAll() }
        guard !buffer.isEmpty else { return nil }
        return String(decoding: buffer, as: UTF8.self)
    }
}

/// A birthplace from `/api/geocode`, already carrying the resolved timezone.
struct GeoResult: Decodable, Identifiable, Hashable {
    let name: String
    let lat: Double
    let lng: Double
    let timezone: String
    let country: String

    var id: String { "\(name)|\(lat)|\(lng)" }
}

struct BirthProfileInput {
    var firstName = ""
    var lastName = ""
    /// `yyyy-MM-dd`, matching the `birth_date` column.
    var birthDate = ""
    /// `HH:mm`, matching the `birth_time` column.
    var birthTime = ""
    var placeName = ""
    var lat: Double = 0
    var lng: Double = 0
    var timezone = ""
    /// False when they do not know their birth time; the server then casts
    /// the chart for noon (or `birthTimeApprox`) and flags it.
    var birthTimeKnown = true
    /// "morning", "afternoon", "evening" or "night", with an unknown time.
    var birthTimeApprox: String?
    /// Optional profile photo, already downscaled to JPEG. The route uploads it
    /// to the `avatars` bucket and only overwrites the stored URL when one is
    /// sent, so leaving this nil keeps the existing photo.
    var photoJPEG: Data?

    func multipartBody(boundary: String) -> Data {
        var body = Data()
        func append(_ text: String) { body.append(Data(text.utf8)) }

        let fields: [(String, String)] = [
            ("first_name", firstName),
            ("last_name", lastName),
            ("birth_date", birthDate),
            ("birth_time", birthTime),
            ("place_name", placeName),
            ("lat", String(lat)),
            ("lng", String(lng)),
            ("timezone", timezone),
            ("birth_time_known", birthTimeKnown ? "true" : "false"),
            ("birth_time_approx", birthTimeKnown ? "" : (birthTimeApprox ?? "")),
        ]
        for (name, value) in fields {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            append("\(value)\r\n")
        }
        if let photoJPEG, !photoJPEG.isEmpty {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"photo\"; filename=\"avatar.jpg\"\r\n")
            append("Content-Type: image/jpeg\r\n\r\n")
            body.append(photoJPEG)
            append("\r\n")
        }
        append("--\(boundary)--\r\n")
        return body
    }
}

extension BirthProfileInput {
    /// The details already on file, sent back with a new photo. Carries the
    /// time-known flag so saving a photo never recasts a chart cast without
    /// a birth time as if the time were known.
    init(keeping details: BirthProfileDetails, photoJPEG: Data?) {
        self.init(
            firstName: details.firstName,
            lastName: details.lastName,
            birthDate: details.birthDate,
            birthTime: details.birthTimeShort,
            placeName: details.placeName,
            lat: details.lat,
            lng: details.lng,
            timezone: details.timezone,
            birthTimeKnown: details.isTimeKnown,
            photoJPEG: photoJPEG
        )
    }
}
