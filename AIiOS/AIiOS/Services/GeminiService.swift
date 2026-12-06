import Foundation

/// Calls Google's Gemini API — the cloud tier of the LLM router.
/// Takes the same `InferenceMessage` shape as `InferenceService` so call
/// sites (and eventually `RouterService`) can swap local/cloud without
/// reshaping the conversation.
final class GeminiService {

    static let shared = GeminiService()
    private init() {}

    /// "latest" alias so we don't need to track Google's dot-version bumps.
    static let defaultModel = "gemini-flash-latest"

    /// Lighter model tried when the default is overloaded (HTTP 503 "The model is
    /// overloaded", seen from the iPhone on 2026-12-06). Mirrors Android FALLBACK_MODEL.
    static let fallbackModel = "gemini-flash-lite-latest"

    /// Busy or overloaded answers that are worth one more try: 429, 500, 503.
    static func isRetryable(_ status: Int) -> Bool { [429, 500, 503].contains(status) }

    /// The calls to make, in order, and the wait before each: the model, the same
    /// model again after 1.5 s, then the lighter model. Mirrors Android attemptPlan.
    static func attemptPlan(for model: String) -> [(model: String, delay: TimeInterval)] {
        var plan: [(model: String, delay: TimeInterval)] = [(model, 0), (model, 1.5)]
        if model != fallbackModel { plan.append((fallbackModel, 0)) }
        return plan
    }

    private let session = URLSession.shared

    /// Stall timeout for router-chosen cloud turns. URLRequest's timeout is an
    /// idle timeout (resets on every byte), so this only fires when the
    /// connection goes silent — Gemini normally starts answering within a few
    /// seconds. Short because the caller falls back to the on-device model.
    static let routedTimeoutSeconds: TimeInterval = 15

    /// A few words for the "answered on-device instead" note.
    static func shortReason(_ error: Error) -> String {
        if let e = error as? GeminiServiceError {
            switch e {
            case .missingApiKey:         return "no Gemini API key set"
            case .httpError(let c, _):   return "HTTP \(c)"
            case .emptyResponse:         return "empty response"
            case .decodingError:         return "unreadable response"
            }
        }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorTimedOut:                return "timed out"
            case NSURLErrorNotConnectedToInternet:  return "offline"
            default:                                return "network error"
            }
        }
        return "error"
    }

    enum GeminiServiceError: LocalizedError {
        case missingApiKey
        case httpError(Int, String)
        case emptyResponse
        case decodingError(String)

        var errorDescription: String? {
            switch self {
            case .missingApiKey:
                return "No Gemini API key set. Add one in Settings → Cloud AI."
            case .httpError(let code, let body):
                return "Gemini API error \(code): \(body)"
            case .emptyResponse:
                return "Gemini returned an empty response."
            case .decodingError(let msg):
                return "Failed to decode Gemini response: \(msg)"
            }
        }
    }

    /// Non-streaming chat completion against Gemini. When Google answers busy
    /// (429, 500, 503) the call is retried once, then sent to the lighter model;
    /// with `lighterOnTimeout`, a timeout also moves on to the lighter model.
    /// Any other error is thrown at once.
    func chat(
        messages:     [InferenceMessage],
        systemPrompt: String? = nil,
        model:        String = GeminiService.defaultModel,
        maxTokens:    Int    = 2048,
        temperature:  Float  = 0.8,
        timeoutSeconds: TimeInterval = 60,
        lighterOnTimeout: Bool = false
    ) async throws -> String {
        var lastError: Error = GeminiServiceError.emptyResponse
        var skipToLighter = false
        for attempt in Self.attemptPlan(for: model) {
            if skipToLighter && attempt.model == model { continue }
            if attempt.delay > 0 {
                try await Task.sleep(nanoseconds: UInt64(attempt.delay * 1_000_000_000))
            }
            let started = Date()
            do {
                let text = try await chatOnce(messages: messages, systemPrompt: systemPrompt,
                                              model: attempt.model, maxTokens: maxTokens,
                                              temperature: temperature, timeoutSeconds: timeoutSeconds)
                dlog("Gemini: \(attempt.model) answered in \(String(format: "%.1f", Date().timeIntervalSince(started))) s, \(text.count) chars"
                     + (attempt.model != model ? " (after \(model) was busy)" : ""))
                return text
            } catch GeminiServiceError.httpError(let code, let body) where Self.isRetryable(code) {
                dlog("Gemini: \(attempt.model) HTTP \(code) — \(body.prefix(160).replacingOccurrences(of: "\n", with: " "))")
                lastError = GeminiServiceError.httpError(code, body)
            } catch let e as URLError where e.code == .timedOut && lighterOnTimeout && attempt.model != Self.fallbackModel {
                // A slow, busy model sends nothing until its whole answer is ready
                // (iPhone, 2026-12-06): go straight to the lighter one.
                dlog("Gemini: \(attempt.model) timed out after \(Int(timeoutSeconds)) s — trying \(Self.fallbackModel)")
                lastError = e
                skipToLighter = true
            } catch {
                dlog("Gemini: \(attempt.model) failed — \(error.localizedDescription.prefix(200))")
                throw error
            }
        }
        throw lastError
    }

    private func chatOnce(
        messages:     [InferenceMessage],
        systemPrompt: String?,
        model:        String,
        maxTokens:    Int,
        temperature:  Float,
        timeoutSeconds: TimeInterval
    ) async throws -> String {
        let apiKey = SettingsService.shared.geminiApiKey
        guard !apiKey.isEmpty else { throw GeminiServiceError.missingApiKey }

        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Header (not query string) keeps the key out of URLs/logs.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let body = GeminiRequest(
            contents: messages.map(GeminiContent.init),
            systemInstruction: systemPrompt.map { GeminiSystemInstruction(parts: [GeminiPart(text: $0)]) },
            generationConfig: GeminiGenerationConfig(temperature: temperature, maxOutputTokens: maxTokens)
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw GeminiServiceError.httpError(0, "no HTTP response")
        }
        guard http.statusCode == 200 else {
            let bodyStr = String(data: data, encoding: .utf8) ?? ""
            throw GeminiServiceError.httpError(http.statusCode, bodyStr)
        }

        let decoded: GeminiResponse
        do {
            decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        } catch {
            throw GeminiServiceError.decodingError(error.localizedDescription)
        }

        guard let text = decoded.candidates?.first?.content?.parts?.first?.text else {
            throw GeminiServiceError.emptyResponse
        }
        return text
    }
}

// MARK: - Request models

private struct GeminiRequest: Encodable {
    let contents:           [GeminiContent]
    let systemInstruction:  GeminiSystemInstruction?
    let generationConfig:   GeminiGenerationConfig
}

private struct GeminiSystemInstruction: Encodable {
    let parts: [GeminiPart]
}

private struct GeminiGenerationConfig: Encodable {
    let temperature:     Float
    let maxOutputTokens: Int
}

private struct GeminiContent: Encodable {
    let role:  String
    let parts: [GeminiPart]

    init(_ message: InferenceMessage) {
        // Gemini uses "model" for assistant turns, "user" for everything else.
        role = message.role == "assistant" ? "model" : "user"

        var parts: [GeminiPart] = []
        if !message.text.isEmpty {
            parts.append(GeminiPart(text: message.text))
        }
        if let imageData = message.imageData {
            parts.append(GeminiPart(inlineData: GeminiInlineData(
                mimeType: "image/jpeg",
                data: imageData.base64EncodedString()
            )))
        }
        self.parts = parts
    }
}

/// Exactly one of `text` / `inlineData` is set per part — custom encode(to:)
/// keeps the unused one out of the JSON body entirely (rather than `null`).
private struct GeminiPart: Encodable {
    var text:       String?
    var inlineData: GeminiInlineData?

    init(text: String)               { self.text = text }
    init(inlineData: GeminiInlineData) { self.inlineData = inlineData }

    enum CodingKeys: String, CodingKey { case text, inlineData }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(text, forKey: .text)
        try c.encodeIfPresent(inlineData, forKey: .inlineData)
    }
}

private struct GeminiInlineData: Encodable {
    let mimeType: String
    let data:     String
}

// MARK: - Response models

private struct GeminiResponse: Decodable {
    let candidates: [GeminiCandidate]?
}

private struct GeminiCandidate: Decodable {
    let content:      GeminiResponseContent?
    let finishReason: String?
}

private struct GeminiResponseContent: Decodable {
    let parts: [GeminiResponsePart]?
    let role:  String?
}

private struct GeminiResponsePart: Decodable {
    let text: String?
}
