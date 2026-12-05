package ai.ecoinference.app.router

import ai.ecoinference.app.inference.InferenceMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Structural-fact unit tests. Per docs/ROUTING.md §2, structural facts are
 * measurements — right, or a code bug — so ordinary assertions cover them.
 * The *semantic* facts are keyword matching and are evaluated by the corpus
 * (RouterCorpusTest), not here. Mirrors iOS RouterFactExtractorTests.swift.
 */
class RouterFactExtractorTest {

    private fun facts(prompt: String, turns: Int = 0, hasImage: Boolean = false) =
        RouterFactExtractor.extract(
            prompt,
            List(turns) { InferenceMessage(role = "user", text = "turn $it") },
            hasImage,
        )

    private fun int(f: Map<String, FactValue>, key: String) = (f.getValue(key) as FactValue.IntValue).value
    private fun bool(f: Map<String, FactValue>, key: String) = (f.getValue(key) as FactValue.BoolValue).value

    @Test
    fun promptLength_isCharacterCount() {
        assertEquals(11, int(facts("hello world"), "promptLength"))
        assertEquals(0, int(facts(""), "promptLength"))
    }

    @Test
    fun wordCount_ignoresBlankTokens() {
        // Android splits on spaces only, then drops blanks — a tab does not
        // separate words here. If iOS disagrees, that's a parity bug worth
        // knowing about (wordCount is currently unused by any rule).
        assertEquals(3, int(facts("one  two three"), "wordCount"))
        assertEquals(2, int(facts("one\ttwo three"), "wordCount"))
        assertEquals(0, int(facts(""), "wordCount"))
    }

    @Test
    fun conversationTurns_isHistorySize() {
        assertEquals(0, int(facts("hi"), "conversationTurns"))
        assertEquals(7, int(facts("hi", turns = 7), "conversationTurns"))
    }

    @Test
    fun hasImage_isPassedThrough() {
        assertFalse(bool(facts("look"), "hasImage"))
        assertTrue(bool(facts("look", hasImage = true), "hasImage"))
    }

    @Test
    fun hasCodeBlock_detectsTripleBackticks() {
        assertFalse(bool(facts("plain question"), "hasCodeBlock"))
        assertTrue(bool(facts("fix this:\n```kotlin\nval x = 1\n```"), "hasCodeBlock"))
    }

    @Test
    fun hasMathSymbols_detectsOperators() {
        assertFalse(bool(facts("tell me a joke"), "hasMathSymbols"))
        assertTrue(bool(facts("what is 2+2"), "hasMathSymbols"))
        assertTrue(bool(facts("solve x^2 = 4"), "hasMathSymbols"))
    }

    @Test
    fun semanticFacts_matchLiteralKeywordsOnly() {
        // Documents the known weakness (docs/ROUTING.md §1): substring match,
        // case-insensitive on the lowercased prompt, no paraphrase coverage.
        assertTrue(bool(facts("LATEST NEWS about the match"), "mentionsCurrentEvents"))
        assertFalse(bool(facts("who won the game yesterday?"), "mentionsCurrentEvents"))
        assertTrue(bool(facts("can i sue my landlord"), "mentionsSensitiveDomain"))
        assertTrue(bool(facts("please analyze the data"), "requestsDeepReasoning"))
        assertTrue(bool(facts("write a poem about snow"), "requestsCreativeWriting"))
    }

    // ── Recency cue gate (2026-12-03) — mirrors iOS ─────────────────────────

    @Test fun recencyCue_wholeWordsAndPhrases() {
        assertTrue(RouterFactExtractor.hasRecencyCue("who won the game yesterday?"))
        assertTrue(RouterFactExtractor.hasRecencyCue("did he say anything this morning"))
        assertTrue(RouterFactExtractor.hasRecencyCue("quelles sont les dernières nouvelles"))
        assertTrue(RouterFactExtractor.hasRecencyCue("qu'est-ce qui se passe aujourd'hui"))
        assertTrue(RouterFactExtractor.hasRecencyCue("¿quién ganó el partido ayer?"))
        assertFalse(RouterFactExtractor.hasRecencyCue("what is the capital of england?"))
        assertFalse(RouterFactExtractor.hasRecencyCue("when did world war ii end?"))
        assertFalse(RouterFactExtractor.hasRecencyCue("i know the answer"))      // "now" inside "know"
        assertFalse(RouterFactExtractor.hasRecencyCue("where do penguins live?"))
    }

    @Test fun mergeSemantic_currentEventsNeedsRecencyCue() {
        val noCue = facts("What is the capital of England?")
        RouterFactExtractor.mergeSemantic(mapOf("mentionsCurrentEvents" to FactValue.BoolValue(true)), noCue)
        assertFalse(bool(noCue, "mentionsCurrentEvents"))

        val cue = facts("Who won the game yesterday?")
        RouterFactExtractor.mergeSemantic(mapOf("mentionsCurrentEvents" to FactValue.BoolValue(true)), cue)
        assertTrue(bool(cue, "mentionsCurrentEvents"))

        // Other semantic facts pass through untouched.
        val other = facts("Can I sue for peace and quiet?")
        RouterFactExtractor.mergeSemantic(mapOf("mentionsSensitiveDomain" to FactValue.BoolValue(true)), other)
        assertTrue(bool(other, "mentionsSensitiveDomain"))

        // A keyword hit survives a semantic miss (sensitive domain only).
        val kw = facts("What are the side effects of melatonin?")
        RouterFactExtractor.mergeSemantic(mapOf("mentionsSensitiveDomain" to FactValue.BoolValue(false)), kw)
        assertTrue(bool(kw, "mentionsSensitiveDomain"))
    }

    @Test fun conversationTurns_countsOnlyUserQuestions() {
        val history = listOf(
            InferenceMessage("system", "You are helpful."),
            InferenceMessage("user", "Turn on the flashlight"),
            InferenceMessage("assistant", "<tool_call>{}</tool_call>"),
            InferenceMessage("user", "[Tool result: toggle_torch] {\"torch\":true}"),
            InferenceMessage("assistant", "Done."),
            InferenceMessage("user", "<tool_result>{}</tool_result>"),
            InferenceMessage("user", "(Tool budget exhausted. Answer now.)"),
            InferenceMessage("user", "Thanks"),
        )
        assertEquals(2, RouterFactExtractor.userTurns(history))
    }
}
