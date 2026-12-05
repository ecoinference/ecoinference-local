package ai.ecoinference.app.router

import ai.ecoinference.app.inference.InferenceMessage

/**
 * Turns a prompt + conversation context into the fact map the rule engine
 * evaluates against. Mirrors iOS RouterFactExtractor.swift — keep keyword
 * lists in sync between platforms.
 */
object RouterFactExtractor {

    fun extract(
        prompt: String,
        history: List<InferenceMessage> = emptyList(),
        hasImage: Boolean = false,
    ): MutableMap<String, FactValue> {
        val lower = prompt.lowercase()
        return mutableMapOf(
            "promptLength"            to FactValue.IntValue(prompt.length),
            "wordCount"               to FactValue.IntValue(prompt.split(" ").count { it.isNotBlank() }),
            "conversationTurns"       to FactValue.IntValue(userTurns(history)),
            "hasImage"                to FactValue.BoolValue(hasImage),
            "hasCodeBlock"            to FactValue.BoolValue(prompt.contains("```")),
            "hasMathSymbols"          to FactValue.BoolValue(containsMathSymbols(lower)),
            "mentionsCurrentEvents"   to FactValue.BoolValue(containsAny(lower, currentEventsKeywords)),
            "mentionsSensitiveDomain" to FactValue.BoolValue(containsAny(lower, sensitiveDomainKeywords)),
            "requestsDeepReasoning"   to FactValue.BoolValue(containsAny(lower, deepReasoningKeywords)),
            "requestsCreativeWriting" to FactValue.BoolValue(containsAny(lower, creativeWritingKeywords)),
            "hasRecencyCue"           to FactValue.BoolValue(hasRecencyCue(lower)),
        )
    }

    /** Questions the user actually asked — not replies, the system prompt or
     *  tool results (sent as role "user"). Counting every message tripped the
     *  long_conversation rule (> 20) after ~10 questions on the iPhone
     *  (2026-12-03). Mirrors iOS. */
    fun userTurns(history: List<InferenceMessage>): Int =
        history.count { m -> m.role == "user" && syntheticUserPrefixes.none { m.text.startsWith(it) } }

    /** App-written "user" messages: tool results (iOS and Android formats) and
     *  the tool-budget nudge. Keep in sync with iOS. */
    private val syntheticUserPrefixes = listOf("[Tool result:", "<tool_result>", "(Tool budget exhausted")

    /**
     * Merges Needle's semantic facts over the keyword facts (the embedder
     * replaces the keyword-derived semantic facts when available — docs/
     * ROUTING.md §4), with one guard: `mentionsCurrentEvents` stays true only
     * if the prompt also has a recency cue. Everyday factual questions can
     * score like news; without a time word they are answered on-device.
     * `mentionsSensitiveDomain` is keyword OR semantic: the semantic threshold
     * sits above how-to questions ("How do I update my iPhone?" 0.234), and
     * the keyword list catches explicit ones that score low ("side effects
     * of melatonin" 0.213).
     * The single merge used by RouterService and both device tests. Mirrors iOS.
     */
    fun mergeSemantic(semantic: Map<String, FactValue>, facts: MutableMap<String, FactValue>) {
        val keywordSensitive = facts["mentionsSensitiveDomain"] == FactValue.BoolValue(true)
        facts.putAll(semantic)
        if (keywordSensitive) facts["mentionsSensitiveDomain"] = FactValue.BoolValue(true)
        if (facts["mentionsCurrentEvents"] == FactValue.BoolValue(true) &&
            facts["hasRecencyCue"] != FactValue.BoolValue(true)) {
            facts["mentionsCurrentEvents"] = FactValue.BoolValue(false)
        }
    }

    /** Words are runs of letters/digits; everything else (punctuation,
     *  apostrophes) separates them — "aujourd'hui" → "aujourd hui". */
    fun hasRecencyCue(lower: String): Boolean {
        val words = mutableListOf<String>()
        val cur = StringBuilder()
        for (ch in lower) {
            if (ch.isLetterOrDigit()) cur.append(ch)
            else if (cur.isNotEmpty()) { words += cur.toString(); cur.clear() }
        }
        if (cur.isNotEmpty()) words += cur.toString()
        if (words.any { it in recencyWords }) return true
        val joined = " " + words.joinToString(" ") + " "
        return recencyPhrases.any { joined.contains(" $it ") }
    }

    // ── Keyword lists (tune here — keep in sync with iOS) ───────────────────

    private val currentEventsKeywords = listOf(
        "what's happening", "what happened today", "latest news", "current events",
        "this week's", "right now", "breaking news", "as of now", "what's new",
        "in the news", "recent news", "just announced", "happening now",
    )

    /** Time words that make a question about *now*. Needle's current-events
     *  score alone may not send a prompt to the cloud (2026-12-03: "What is the
     *  capital of England?" scored like news) — `mergeSemantic` requires one of
     *  these too. Whole words / phrases only ("now" must not match "know").
     *  Includes Spanish, French and German, which the corpus covers. Keep in sync with iOS. */
    private val recencyWords = setOf(
        "today", "tonight", "yesterday", "tomorrow", "latest", "recent", "recently",
        "currently", "current", "now", "upcoming", "breaking", "news", "headlines", "update",
        "updates", "newest", "ongoing", "hoy", "ayer", "mañana", "últimas", "último",
        "última", "recientemente", "noticias", "actualmente", "ahora", "hier", "demain",
        "dernières", "dernière", "dernier", "récemment", "nouvelles", "actualité",
        "actualités", "maintenant", "heute", "gestern", "morgen", "neueste", "neuesten",
        "aktuell", "aktuelle", "aktuellen", "nachrichten", "jetzt", "kürzlich",
    )

    private val recencyPhrases = listOf(
        "this week", "this morning", "this afternoon", "this evening", "this month",
        "this year", "this weekend", "last night", "last week", "last weekend", "so far",
        "aujourd hui", "esta semana", "cette semaine", "diese woche",
    )

    private val sensitiveDomainKeywords = listOf(
        "legal advice", "lawsuit", "diagnose", "diagnosis", "medication",
        "tax filing", "investment advice", "prescri", "side effects",
        "drug interaction", "is this legal", "am i liable", "can i sue",
        "medical advice", "should i take", "symptoms of", "financial advice",
        "am i at risk", "file a claim",
    )

    private val deepReasoningKeywords = listOf(
        "analyze", "analyse", "compare", "pros and cons", "step by step",
        "explain why", "trade-off", "tradeoff", "evaluate", "in depth",
        "debate", "argue", "critique", "which is better", "implications of",
        "break it down", "root cause", "first principles",
    )

    private val creativeWritingKeywords = listOf(
        "write a poem", "write a story", "write an essay", "compose a", "write a song",
        "write a blog", "write a letter", "write a cover letter", "write a speech",
        "draft a", "write an article", "write a script",
    )

    // ── Helpers ───────────────────────────────────────────────────────────

    private fun containsAny(text: String, keywords: List<String>) = keywords.any { text.contains(it) }

    private fun containsMathSymbols(text: String) = text.any { it in "+-*/=^√∫∑" }
}
