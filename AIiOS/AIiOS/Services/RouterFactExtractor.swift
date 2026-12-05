import Foundation

/// Turns a prompt + conversation context into the fact dictionary the rule
/// engine evaluates against. Keyword lists are intentionally simple — this is
/// the part most likely to be tuned over time as we see real routing misses.
enum RouterFactExtractor {

    static func extract(prompt: String, history: [InferenceMessage], hasImage: Bool) -> [String: FactValue] {
        let lower = prompt.lowercased()
        return [
            "promptLength":            .int(prompt.count),
            "wordCount":               .int(prompt.split(separator: " ").count),
            "conversationTurns":       .int(userTurns(history)),
            "hasImage":                .bool(hasImage),
            "hasCodeBlock":            .bool(prompt.contains("```")),
            "hasMathSymbols":          .bool(containsMathSymbols(lower)),
            "mentionsCurrentEvents":   .bool(containsAny(lower, currentEventsKeywords)),
            "mentionsSensitiveDomain": .bool(containsAny(lower, sensitiveDomainKeywords)),
            "requestsDeepReasoning":   .bool(containsAny(lower, deepReasoningKeywords)),
            "requestsCreativeWriting": .bool(containsAny(lower, creativeWritingKeywords)),
            "hasRecencyCue":           .bool(hasRecencyCue(lower)),
        ]
    }

    /// Questions the user actually asked. `history` also carries the system
    /// prompt, replies and tool results (sent to the engine as role "user"), and
    /// counting all of them tripped the long_conversation rule (> 20) after
    /// about 10 questions on the iPhone (2026-12-03). Mirrors Android.
    static func userTurns(_ history: [InferenceMessage]) -> Int {
        history.filter { m in
            m.role == "user" && !syntheticUserPrefixes.contains { m.text.hasPrefix($0) }
        }.count
    }

    /// Engine-facing "user" messages the app writes itself: tool results (iOS
    /// and Android formats) and the tool-budget nudge. Keep in sync with Android.
    private static let syntheticUserPrefixes = ["[Tool result:", "<tool_result>", "(Tool budget exhausted"]

    /// Merges Needle's semantic facts over the keyword facts (the embedder
    /// replaces the keyword-derived semantic facts when available — docs/
    /// ROUTING.md §4), with one guard: `mentionsCurrentEvents` stays true only
    /// if the prompt also has a recency cue. Everyday factual questions can
    /// score like news; without a time word they are answered on-device.
    /// `mentionsSensitiveDomain` is keyword OR semantic: the semantic threshold
    /// sits above how-to questions ("How do I update my iPhone?" 0.234), and
    /// the keyword list catches explicit ones that score low ("side effects
    /// of melatonin" 0.213).
    /// The single merge used by RouterService and both device tests.
    static func mergeSemantic(_ semantic: [String: FactValue], into facts: inout [String: FactValue]) {
        let keywordSensitive = facts["mentionsSensitiveDomain"] == .bool(true)
        for (fact, value) in semantic { facts[fact] = value }
        if keywordSensitive { facts["mentionsSensitiveDomain"] = .bool(true) }
        if facts["mentionsCurrentEvents"] == .bool(true), facts["hasRecencyCue"] != .bool(true) {
            facts["mentionsCurrentEvents"] = .bool(false)
        }
    }

    /// Words are runs of letters/digits; everything else (punctuation,
    /// apostrophes) separates them — "aujourd'hui" → "aujourd hui".
    static func hasRecencyCue(_ lower: String) -> Bool {
        var words: [String] = []
        var cur = ""
        for ch in lower {
            if ch.isLetter || ch.isNumber { cur.append(ch) }
            else if !cur.isEmpty { words.append(cur); cur = "" }
        }
        if !cur.isEmpty { words.append(cur) }
        if words.contains(where: recencyWords.contains) { return true }
        let joined = " " + words.joined(separator: " ") + " "
        return recencyPhrases.contains { joined.contains(" \($0) ") }
    }

    // MARK: - Keyword lists (tune here)

    private static let currentEventsKeywords = [
        "what's happening", "what happened today", "latest news", "current events",
        "this week's", "right now", "breaking news", "as of now", "what's new",
        "in the news", "recent news", "just announced", "happening now",
    ]

    /// Time words that make a question about *now*. Needle's current-events
    /// score alone may not send a prompt to the cloud (2026-12-03: "What is the
    /// capital of England?" scored like news) — `mergeSemantic` requires one of
    /// these too. Whole words / phrases only ("now" must not match "know").
    /// Includes Spanish, French and German, which the corpus covers.
    private static let recencyWords: Set<String> = [
        "today", "tonight", "yesterday", "tomorrow", "latest", "recent", "recently",
        "currently", "current", "now", "upcoming", "breaking", "news", "headlines", "update",
        "updates", "newest", "ongoing", "hoy", "ayer", "mañana", "últimas", "último",
        "última", "recientemente", "noticias", "actualmente", "ahora", "hier", "demain",
        "dernières", "dernière", "dernier", "récemment", "nouvelles", "actualité",
        "actualités", "maintenant", "heute", "gestern", "morgen", "neueste", "neuesten",
        "aktuell", "aktuelle", "aktuellen", "nachrichten", "jetzt", "kürzlich"
    ]

    private static let recencyPhrases = [
        "this week", "this morning", "this afternoon", "this evening", "this month",
        "this year", "this weekend", "last night", "last week", "last weekend", "so far",
        "aujourd hui", "esta semana", "cette semaine", "diese woche"
    ]

    private static let sensitiveDomainKeywords = [
        "legal advice", "lawsuit", "diagnose", "diagnosis", "medication",
        "tax filing", "investment advice", "prescri", "side effects",
        "drug interaction", "is this legal", "am i liable", "can i sue",
        "medical advice", "should i take", "symptoms of", "financial advice",
        "am i at risk", "file a claim",
    ]

    private static let deepReasoningKeywords = [
        "analyze", "analyse", "compare", "pros and cons", "step by step",
        "explain why", "trade-off", "tradeoff", "evaluate", "in depth",
        "debate", "argue", "critique", "which is better", "implications of",
        "break it down", "root cause", "first principles",
    ]

    private static let creativeWritingKeywords = [
        "write a poem", "write a story", "write an essay", "compose a", "write a song",
        "write a blog", "write a letter", "write a cover letter", "write a speech",
        "draft a", "write an article", "write a script",
    ]

    // MARK: - Helpers

    private static func containsAny(_ text: String, _ keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }

    private static func containsMathSymbols(_ text: String) -> Bool {
        let symbols = CharacterSet(charactersIn: "+-*/=^√∫∑")
        return text.rangeOfCharacter(from: symbols) != nil
    }
}
